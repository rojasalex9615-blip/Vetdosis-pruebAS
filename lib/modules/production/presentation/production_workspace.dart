import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_icons.dart';
import '../../../vet_ui/vet_theme.dart';
import '../../../vet_ui/vet_neu_choice_strip.dart';

enum ProductionArea {
  records('Registros'),
  calculators('Calculadoras'),
  references('Referencias');

  const ProductionArea(this.label);
  final String label;
}

class ProductionEntry {
  const ProductionEntry({
    required this.id,
    required this.title,
    required this.area,
    required this.open,
    this.subtitle = '',
    this.icon,
  });
  final String id, title, subtitle;
  final ProductionArea area;
  final VoidCallback open;
  final IconData? icon;
}

String productionSearchKey(String s) {
  const a = 'áéíóúüñ', b = 'aeiouun';
  s = s.toLowerCase();
  for (var i = 0; i < a.length; i++) {
    s = s.replaceAll(a[i], b[i]);
  }
  return s;
}

class ProductionWorkspace extends StatefulWidget {
  const ProductionWorkspace({
    super.key,
    required this.scope,
    required this.entries,
    this.userId,
    this.clinicId,
    this.notices = const [],
  });
  final String scope;
  final String? userId, clinicId;
  final List<ProductionEntry> entries;
  final List<String> notices;
  @override
  State<ProductionWorkspace> createState() => _ProductionWorkspaceState();
}

class _ProductionWorkspaceState extends State<ProductionWorkspace> {
  ProductionArea area = ProductionArea.calculators;
  final search = TextEditingController();
  Set<String> favorites = {};
  bool onlyFavorites = false, busy = false, favoriteReady = false;
  int request = 0;
  String error = '';
  String? get preferenceKey =>
      widget.userId?.isNotEmpty != true || widget.clinicId?.isNotEmpty != true
      ? null
      : 'production-favorites.v1.${jsonEncode([widget.userId, widget.clinicId])}';
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant ProductionWorkspace old) {
    super.didUpdateWidget(old);
    if (old.userId != widget.userId || old.clinicId != widget.clinicId) {
      favorites = {};
      favoriteReady = false;
      busy = false;
      error = '';
      onlyFavorites = false;
      load();
    }
    if (old.scope != widget.scope) {
      search.clear();
      onlyFavorites = false;
    }
  }

  Future<void> load() async {
    final generation = ++request, key = preferenceKey;
    if (key == null) return;
    try {
      final values =
          (await SharedPreferences.getInstance()).getStringList(key) ?? [];
      if (mounted && generation == request) {
        setState(() {
          favorites = values.toSet();
          favoriteReady = true;
        });
      }
    } catch (_) {
      if (mounted && generation == request) {
        setState(() => error = 'No se pudieron leer los favoritos locales.');
      }
    }
  }

  Future<void> toggle(String id) async {
    final key = preferenceKey;
    if (key == null || busy || !favoriteReady) return;
    final generation = request;
    final next = {...favorites};
    if (!next.add(id)) next.remove(id);
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final saved = await (await SharedPreferences.getInstance()).setStringList(
        key,
        next.toList()..sort(),
      );
      if (!saved) throw StateError('save');
      if (mounted && generation == request) setState(() => favorites = next);
    } catch (_) {
      if (mounted && generation == request) {
        setState(() => error = 'No se pudo guardar el favorito.');
      }
    } finally {
      if (mounted && generation == request) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    request++;
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = productionSearchKey(search.text.trim());
    final entries = widget.entries
        .where(
          (e) =>
              e.area == area &&
              (!onlyFavorites || favorites.contains(e.id)) &&
              productionSearchKey('${e.title} ${e.subtitle}').contains(query),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        VetNeuChoiceStrip<ProductionArea>(
          options: const [
            (ProductionArea.records, 'Registros', VetIcons.clipboardList, VetColors.mint),
            (ProductionArea.calculators, 'Calculadoras', VetIcons.calculator, VetColors.violet),
            (ProductionArea.references, 'Referencias', VetIcons.book, VetColors.brandSky),
          ],
          selected: area,
          onChanged: (value) => setState(() {
            area = value;
            search.clear();
            onlyFavorites = false;
          }),
        ),
        TextField(
          key: const ValueKey('production-search'),
          controller: search,
          decoration: InputDecoration(
            labelText: 'Buscar en ${area.label.toLowerCase()}',
            prefixIcon: const Icon(VetIcons.search),
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (preferenceKey == null)
          const Text(
            'Conecta tu cuenta y área de trabajo para guardar favoritos.',
          ),
        if (area == ProductionArea.calculators)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Solo favoritos'),
            subtitle: const Text(
              'Favoritos locales de tu cuenta y área de trabajo.',
            ),
            value: onlyFavorites,
            onChanged: preferenceKey == null
                ? null
                : (v) => setState(() => onlyFavorites = v ?? false),
          ),
        if (error.isNotEmpty)
          VetNotice(text: error, kind: VetBadgeKind.warning),
        if (entries.isEmpty)
          const VetEmptyGradient(child: VetEmptyState(
            text: 'No hay herramientas para este filtro o tu permiso actual. Elige una actividad o cambia la búsqueda.',
            icon: VetIcons.search,
          )),
        if (area == ProductionArea.calculators)
          LayoutBuilder(builder: (context, constraints) {
            final two = constraints.maxWidth >= 285 &&
                MediaQuery.textScalerOf(context).scale(14) <= 18;
            final width = (constraints.maxWidth - (two ? 12 : 0)) / (two ? 2 : 1);
            return Wrap(
              key: const ValueKey('production-calculator-grid'),
              spacing: 12, runSpacing: 14,
              children: [
                for (final e in entries)
                  SizedBox(width: width, child: _calculatorTile(e)),
              ],
            );
          })
        else
        for (final e in entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: VetCard(
              padding: const EdgeInsets.fromLTRB(12, 4, 6, 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: VetIconBox(
                        size: 38,
                        icon:
                            e.icon ??
                            switch (e.area) {
                              ProductionArea.records => VetIcons.clipboardList,
                              ProductionArea.references => VetIcons.book,
                              ProductionArea.calculators => VetIcons.calculator,
                            },
                        accent: _calculatorAccent(e, widget.entries),
                      ),
                      title: Text(
                        e.title,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      subtitle: e.subtitle.isEmpty ? null : Text(e.subtitle),
                      onTap: e.open,
                      trailing: VetBareIcon(
                        icon: VetIcons.chevronRight,
                        accent: _calculatorAccent(e, widget.entries),
                        glow: true, size: 24,
                      ),
                    ),
                  ),
                  if (e.area == ProductionArea.calculators &&
                      preferenceKey != null)
                    IconButton(
                      key: ValueKey('favorite-${e.id}'),
                      iconSize: 18,
                      constraints: const BoxConstraints.tightFor(
                        width: 48,
                        height: 48,
                      ),
                      tooltip: favorites.contains(e.id)
                          ? 'Quitar favorito'
                          : 'Guardar favorito local',
                      onPressed: preferenceKey == null || busy || !favoriteReady
                          ? null
                          : () => toggle(e.id),
                      icon: Icon(
                        favorites.contains(e.id)
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: favorites.contains(e.id)
                            ? Theme.of(context).colorScheme.primary
                            : null,
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (area == ProductionArea.references) ...[
          for (final n in widget.notices)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: VetNotice(text: n),
            ),
        ],
      ],
    );
  }
  Widget _calculatorTile(ProductionEntry e) {
    final accent = _calculatorAccent(e, widget.entries);
    return VetCard(
      radius: 20,
      padding: const EdgeInsets.all(10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          VetIconBox(key: ValueKey('production-calculator-plate-${e.id}'), icon: e.icon ?? VetIcons.calculator, accent: accent, size: 44, softGlyphGlow: true),
          const Spacer(),
          if (preferenceKey != null)
            IconButton(
              key: ValueKey('favorite-${e.id}'),
              iconSize: 18,
              constraints: const BoxConstraints.tightFor(width: 48, height: 48),
              tooltip: favorites.contains(e.id) ? 'Quitar favorito' : 'Guardar favorito local',
              onPressed: busy || !favoriteReady ? null : () => toggle(e.id),
              icon: Icon(favorites.contains(e.id) ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                color: favorites.contains(e.id) ? Theme.of(context).colorScheme.primary : null),
            ),
        ]),
        InkWell(
          onTap: e.open,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e.title, style: Theme.of(context).textTheme.titleSmall),
              if (e.subtitle.isNotEmpty) Text(e.subtitle, style: Theme.of(context).textTheme.bodySmall),
              Align(alignment: Alignment.centerRight,
                child: VetBareIcon(icon: VetIcons.chevronRight, accent: accent, size: 24, glow: true)),
            ]),
          ),
        ),
      ]),
    );
  }

}

Color _calculatorAccent(ProductionEntry entry, List<ProductionEntry> all) {
  if (entry.area != ProductionArea.calculators) return VetColors.brandSky;
  const colors = [
    VetColors.brandSky,
    VetColors.violet,
    VetColors.mint,
    VetColors.lavender,
    VetColors.pink,
    VetColors.brandAqua,
  ];
  final index = all.where((e) => e.area == ProductionArea.calculators)
      .toList().indexWhere((e) => e.id == entry.id);
  return colors[index < 0 ? 0 : index % colors.length];
}
