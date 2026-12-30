import '../../../core/widgets/neu_pos.dart';
import '../../../core/widgets/app_heading_scope.dart';
import 'manufacturer_catalog_screen.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_theme.dart';
import 'package:flutter/material.dart';
import '../../catalog_sync/data/catalog_sync_factory.dart';
import '../../catalog_sync/data/catalog_sync_repository.dart';
import '../data/catalog_repository.dart';
import '../data/personal_dose_repository.dart';
import '../domain/catalog.dart';
import '../domain/manufacturer_pauta.dart';
import '../domain/pauta_farmacologica.dart';
import '../domain/pauta_review_gate.dart';
import '../domain/tabla_dosis.dart';
import '../domain/vademecum_catalog.dart';
import 'tabla_dosis_screen.dart';
import 'dose_screen.dart';
import 'farmacologico_dose_screen.dart';
import 'farmacologico_views.dart';
import 'personal_dose_screen.dart';
import 'senasica_reference_screen.dart';
import 'vademecum_views.dart';
import '../../../vet_ui/vet_icons.dart';

class VademecumScreen extends StatefulWidget {
  const VademecumScreen({
    super.key,
    required this.catalog,
    this.initialQuery = '',
    this.commercial = false,
    this.personal,
    this.clinicId,
    this.userId,
    this.admin = false,
    this.canCalculate = false,
    this.canCalculateManufacturer = false,
    this.offline = false,
    this.pautas,
    this.farmacologico,
    this.catalogSync,
    this.enableCatalogSync = false,
    this.canReadValidatedCatalog = true,
    this.channel = const String.fromEnvironment('APP_CHANNEL'),
  });
  final CatalogRepository catalog;
  final String initialQuery;
  final bool commercial;
  final PersonalDoseRepository? personal;
  final String? clinicId, userId;
  final bool admin, canCalculate, offline;

  /// Pautas ya cargadas. En la app se leen del activo; las pruebas inyectan
  /// un catálogo pequeño para no depender del archivo completo.
  final ManufacturerPautaCatalog? pautas;

  /// Vademécum farmacológico ya cargado. Las pruebas inyectan uno pequeño para
  /// no depender del archivo completo.
  final FarmacologicoCatalog? farmacologico;

  /// Repositorio de la instantánea autorizada. Las pruebas lo inyectan; en la
  /// app se crea con [enableCatalogSync] y el ámbito usuario/clínica/canal.
  final CatalogSyncRepository? catalogSync;
  final bool enableCatalogSync;
  final bool canReadValidatedCatalog;
  final String channel;

  /// Calculadora aritmética de la dosis del empaque. La abre también el revisor
  /// para comprobar la pauta; la dosis clínica por paciente sigue en
  /// [canCalculate].
  final bool canCalculateManufacturer;
  @override
  State<VademecumScreen> createState() => _VademecumScreenState();
}

class _VademecumScreenState extends State<VademecumScreen> {
  DoseCatalog? catalog;
  ManufacturerPautaCatalog? pautas;
  FarmacologicoCatalog? farmacologico;
  VademecumCatalog? vademecum;
  List<PersonalDoseEntry> personal = [];
  String query = '', scope = 'todos', mode = 'farmaco';
  String reviewFilter = 'todas';
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    query = widget.initialQuery;
    if (widget.commercial) mode = 'comercial';
    load();
  }

  Future<void> load() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final general = await widget.catalog.load();
      final entries =
          widget.personal == null || widget.clinicId == null || widget.offline
          ? <PersonalDoseEntry>[]
          : await widget.personal!.list(widget.clinicId!);
      // Las pautas integradas del fabricante no deben tumbar el vademecum si
      // el activo falta o viene corrupto: se muestran como sección aparte.
      ManufacturerPautaCatalog? pautaCatalog = widget.pautas;
      if (pautaCatalog == null) {
        try {
          pautaCatalog = await ManufacturerPautaCatalog.load();
        } catch (_) {
          pautaCatalog = null;
        }
      }
      // El vademécum farmacológico es la fuente principal del índice por
      // principio activo; si el activo falta, se avisa en su pestaña y el
      // vademécum comercial sigue funcionando.
      FarmacologicoCatalog? farmacoCatalog = widget.farmacologico;
      if (farmacoCatalog == null) {
        try {
          farmacoCatalog = await FarmacologicoCatalog.load();
        } catch (_) {
          farmacoCatalog = null;
        }
      }
      // La instantánea autorizada solo aporta pautas validadas; el activo
      // local sigue siendo la referencia pendiente. Si falla, se conserva el
      // catálogo inyectado y se avisa en la vista.
      final pendingCatalog = pautaCatalog;
      VademecumCatalog? merged;
      if (pendingCatalog != null &&
          widget.clinicId != null &&
          (widget.catalogSync != null || widget.enableCatalogSync)) {
        try {
          final sync =
              widget.catalogSync ??
              await createCatalogSyncRepository(
                userId: widget.userId ?? 'anon',
                clinicId: widget.clinicId!,
                channel: widget.channel,
                offline: widget.offline,
              );
          merged =
              await VademecumCatalogLoader(
                sync: sync,
                pendingLoader: () async => pendingCatalog,
              ).load(
                clinicId: widget.clinicId!,
                authorized: widget.canReadValidatedCatalog,
                allowRemote: !widget.offline,
              );
        } catch (_) {
          merged = null;
        }
      }
      final effectivePautas = merged != null
          ? ManufacturerPautaCatalog(merged.entries, pautaCatalog?.note ?? '')
          : pautaCatalog;
      if (mounted) {
        setState(() {
          catalog = general;
          personal = entries;
          pautas = effectivePautas;
          farmacologico = farmacoCatalog;
          vademecum = merged;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'No se pudo cargar el vademécum. Revisa la conexión y los permisos.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void openDoseCalculator(BuildContext context) {
    final dosis = farmacologico;
    if (dosis == null) return;
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Dosis por principio activo')),
          body: FarmacologicoDoseScreen(
            catalog: dosis,
            marcas: pautas?.pautas ?? const [],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final entries = <(DrugDose, String)>[
      for (final d in catalog?.drugs ?? <DrugDose>[]) (d, 'Base de la app'),
      for (final e in personal)
        if (e.state == 'approved' || e.userId == widget.userId)
          (e.drug, e.state == 'approved' ? 'Clínica' : 'Personal'),
    ];
    final visible = entries
        .where(
          (e) =>
              (scope == 'todos' || e.$2 == scope) &&
              ('${e.$1.name} ${e.$1.species} ${e.$1.presentations.map((p) => p.brand).join(' ')}')
                  .toLowerCase()
                  .contains(query.toLowerCase()),
        )
        .toList();
    final canCalculateDrug = widget.canCalculate;
    final pautaList = pautasVisibles(
      pautas?.pautas ?? const <ManufacturerPauta>[],
      canal: widget.channel,
    );
    final visibleValidated = pautaList.where((p) => p.isValidated).length;
    final visiblePending = pautaList.length - visibleValidated;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppPageHeading(title: 'Vademécum', screens: {'Vademécum'}),
        NeuStatRow(
          children: [
            for (final item in const [
              (
                'farmaco',
                'Por principio activo',
                VetIcons.pills,
                VetColors.turquoise,
                LinearGradient(colors: [VetColors.mint, VetColors.cyan]),
              ),
              (
                'comercial',
                'Por nombre comercial',
                VetIcons.medicineBottle,
                VetColors.lilac,
                LinearGradient(colors: [VetColors.lilac, VetColors.brandLilac]),
              ),
            ])
              NeuStatTile(
                selectionGradient: item.$5,
                label: item.$2,
                icon: item.$3,
                color: item.$4,
                selected: mode == item.$1,
                onTap: () => setState(() => mode = item.$1),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          mode == 'farmaco'
              ? 'Consulta las pautas por sustancia y especie.'
              : 'Consulta la composición de cada marca y las indicaciones del fabricante.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 8),
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        const SizedBox(height: 12),
        if (mostrarPautasSinRevisar(widget.channel) && farmacologico != null)
          OutlinedButton.icon(
            icon: const Icon(Icons.table_chart_outlined),
            label: const Text('Tabla acumulativa'),
            onPressed: () {
              final principios = farmacologico;
              if (principios == null ||
                  !mostrarPautasSinRevisar(widget.channel)) {
                return;
              }
              final tabla = TablaDosis.desde(
                principios: principios,
                marcas: pautaList,
              );
              Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: const Text('Vademécum')),
                    body: TablaDosisScreen(tabla: tabla),
                  ),
                ),
              );
            },
          ),
        if (showSenasicaReference(widget.channel))
          OutlinedButton.icon(
            icon: const Icon(VetIcons.book),
            label: Text(
              mode == 'farmaco'
                  ? 'Principios activos del padrón SENASICA'
                  : 'Marcas del padrón SENASICA',
            ),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) =>
                    SenasicaReferenceScreen(byIngredient: mode == 'farmaco'),
              ),
            ),
          ),
        const SizedBox(height: 12),
        if (mode == 'farmaco') ...[
          if (widget.personal != null &&
              widget.clinicId != null &&
              !widget.offline)
            OutlinedButton.icon(
              onPressed: () async {
                await Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PersonalDoseScreen(
                      repository: widget.personal!,
                      clinicId: widget.clinicId!,
                      admin: widget.admin,
                      general: catalog?.drugs ?? [],
                    ),
                  ),
                );
                if (mounted) await load();
              },
              icon: const Icon(VetIcons.add),
              label: const Text(
                'Agregar ficha personal o solicitar compartirla',
              ),
            ),
          // Las fichas verificadas son otra fuente: solo se enseñan cuando
          // existen, con su buscador y su filtro de origen. El índice de
          // pautas del fabricante va aparte y no se mezcla con ellas.
          if (entries.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Fichas de clínica, personales y de la app',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            TextFormField(
              initialValue: query,
              decoration: const InputDecoration(
                labelText: 'Buscar en las fichas verificadas',
                prefixIcon: Icon(VetIcons.search),
              ),
              onChanged: (value) => setState(() => query = value),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  for (final option in const [
                    ('todos', 'Todas'),
                    ('Base de la app', 'Base de la app'),
                    ('Clínica', 'Compartidas con la clínica'),
                    ('Personal', 'Solo mías'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(option.$2),
                        selected: scope == option.$1,
                        onSelected: (_) => setState(() => scope = option.$1),
                      ),
                    ),
                ],
              ),
            ),
            for (final entry in visible) _fichaCard(context, entry),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 8),
          ] else if (!busy)
            const Text(
              'Las fichas verificadas y personales se muestran aquí cuando están disponibles. El catálogo bibliográfico por principio activo se consulta abajo.',
            ),
          const SizedBox(height: 12),
          Text(
            'Referencias por principio activo',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (busy)
            const Text('Cargando el vademécum de dosis…')
          else if (farmacologico == null)
            const Text(
              'No se pudo cargar el vademécum de dosis. Revisa el activo '
              'farmacologico.v1.json.',
            )
          else
            VademecumFarmacologicoView(
              query: widget.initialQuery,
              catalog: farmacologico!,
              canCalculate: canCalculateDrug,
              marcas: pautaList,
              onOpenDrugCalculator: canCalculateDrug
                  ? () => openDoseCalculator(context)
                  : null,
            ),
        ] else ...[
          Text(
            'Catálogo de fabricantes',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (vademecum != null) ...[
            Text(
              '$visibleValidated validada(s) · '
              '$visiblePending referencia(s) pendiente(s)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (!vademecum!.authorized)
              const Text(
                'Sin acceso al catálogo validado; solo se muestran '
                'referencias pendientes autorizadas.',
              )
            else if (vademecum!.remoteError)
              const Text(
                'No se pudo actualizar el catálogo validado; se muestra la '
                'última copia guardada sin confirmar la actualización.',
              )
            else if (vademecum!.validatedEmpty)
              const Text(
                'No hay pautas validadas publicadas todavía. Las referencias '
                'pendientes se muestran abajo con su etiqueta.',
              ),
            if (vademecum!.supersededPending > 0)
              Text(
                '${vademecum!.supersededPending} referencia(s) local(es) '
                'reemplazada(s) por una versión validada de la misma variante.',
              ),
            if (pautaList.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final option in const [
                    ('todas', 'Todas'),
                    ('validadas', 'Validadas'),
                    ('pendientes', 'Pendientes'),
                  ])
                    ChoiceChip(
                      label: Text(option.$2),
                      selected: reviewFilter == option.$1,
                      onSelected: (_) =>
                          setState(() => reviewFilter = option.$1),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
          ],
          OutlinedButton.icon(
            icon: const Icon(VetIcons.book),
            label: const Text('Catálogo comercial y dosis del fabricante'),
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => ManufacturerCatalogScreen(
                  canCalculate:
                      widget.canCalculateManufacturer || widget.canCalculate,
                  pautas: pautas,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (pautas == null)
            const Text('No se pudieron cargar las pautas del fabricante.')
          else
            VademecumCommercialView(
              query: widget.initialQuery,
              pautas: pautaList,
              canCalculate:
                  widget.canCalculateManufacturer || widget.canCalculate,
              reviewFilter: switch (reviewFilter) {
                'validadas' => CatalogReviewStatus.validated,
                'pendientes' => CatalogReviewStatus.pending,
                _ => null,
              },
            ),
        ],
      ],
    );
  }

  Widget _fichaCard(BuildContext context, (DrugDose, String) entry) {
    final tone = switch (entry.$2) {
      'Clínica' => VetColors.lilac,
      'Personal' => VetColors.mint,
      _ => VetColors.brandSky,
    };
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: VetCard(
        accent: useDarkNeuGlass(context) ? tone : null,
        glassPanel: true,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                VetIconBox(
                  icon: VetIcons.medicineBottle,
                  size: 40,
                  accent: tone,
                  softGlyphGlow: true,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    entry.$1.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('${entry.$1.species} · ${entry.$2}'),
                VetStatusBadge(
                  label: entry.$1.evidence.verified
                      ? 'Verificada'
                      : 'Sin verificar',
                  kind: entry.$1.evidence.verified
                      ? VetBadgeKind.success
                      : VetBadgeKind.unverified,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Dosis registrada: '
              '${entry.$1.prescribedDose?.display() ?? 'sin valor único'} '
              'mg/kg · ${entry.$1.route ?? 'vía pendiente'}',
            ),
            Text('Fuente: ${entry.$1.evidence.source ?? 'Pendiente'}'),
            for (final p in entry.$1.presentations)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  children: [
                    Text(p.brand),
                    Text(
                      p.concentration == null
                          ? 'Concentración pendiente'
                          : '${p.concentration!.display()} mg/mL',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ],
                ),
              ),
            if (widget.canCalculate)
              FilledButton.icon(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => Scaffold(
                      appBar: AppBar(title: Text(entry.$1.name)),
                      body: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: DoseScreen(
                          repository: widget.catalog,
                          personalRepository: widget.personal,
                          clinicId: widget.clinicId,
                          userId: widget.userId,
                          admin: widget.admin,
                          offline: widget.offline,
                          initialDrug: entry.$1,
                        ),
                      ),
                    ),
                  ),
                ),
                icon: const Icon(VetIcons.calculator),
                label: const Text('Calcular dosis'),
              ),
          ],
        ),
      ),
    );
  }
}
