import '../../../vet_ui/vet_format.dart';
import '../../core/domain/section_catalog.dart';
import '../../doses/domain/manufacturer_pauta.dart';
import '../../inventory/domain/inventory_repository.dart';
import '../../operations/domain/operations_repository.dart';
import '../../patients/domain/patient_repository.dart';
import '../domain/universal_search.dart';

/// Arma los resultados de un apartado con los datos que esa cuenta ya lee.
///
/// Vive fuera del armazón para que el armazón solo cablee: aquí no se decide
/// ningún permiso, se usan los repositorios que la sesión ya tiene y el
/// `allowed` de la cáscara. Los medicamentos se marcan como catálogo
/// documental sin validar.
Future<List<SearchHit>> clinicSearchHits(
  SearchScope scope, {
  required String clinic,
  required PatientRepository? patients,
  required OperationsRepository? operations,
  required InventoryRepository? inventory,
  required bool Function(String page) allowed,
}) async {
  switch (scope) {
    case SearchScope.patients:
      final owners = await patients!.owners(clinic);
      final byId = {for (final owner in owners) owner.id: owner};
      final list = await patients.patients(clinic);
      return [
        for (final patient in list)
          SearchHit(
            scope: SearchScope.patients,
            title: patient.name,
            subtitle: [
              patient.species,
              if (patient.breed.trim().isNotEmpty) patient.breed,
              if (byId[patient.ownerId] case final owner?)
                'Tutor: ${owner.name}',
            ].where((text) => text.trim().isNotEmpty).join(' · '),
            route: 'Pacientes',
            patientId: patient.id,
            keywords: [
              patient.species,
              patient.breed,
              patient.sex,
              if (byId[patient.ownerId] case final owner?) ...[
                owner.name,
                owner.phone,
                owner.email,
              ],
            ],
          ),
      ];
    case SearchScope.owners:
      final owners = await patients!.owners(clinic);
      return [
        for (final owner in owners)
          if (owner.name.trim().isNotEmpty)
            SearchHit(
              scope: SearchScope.owners,
              title: owner.name,
              subtitle: 'Tutor · abre la lista de pacientes',
              route: 'Pacientes',
              keywords: [owner.phone, owner.email, owner.address],
            ),
      ];
    case SearchScope.appointments:
      final data = await operations!.dashboard(clinic);
      final rows = data['appointments'] as List? ?? const [];
      return [
        for (final row in rows.whereType<Map>())
          if ('${row['patient_name'] ?? ''}'.trim().isNotEmpty)
            SearchHit(
              scope: SearchScope.appointments,
              title: '${row['patient_name']}',
              subtitle: [
                VetFormat.dateTimeFromIso(row['starts_at']),
                '${row['kind'] ?? ''}'.trim(),
              ].where((text) => text.trim().isNotEmpty).join(' · '),
              route: 'Agenda',
              keywords: [
                '${row['owner_name'] ?? ''}',
                '${row['status'] ?? ''}',
                'cita',
              ],
            ),
      ];
    case SearchScope.inventory:
      final data = await inventory!.read('inv_dashboard', {'p_clinic': clinic});
      final rows = data is Map ? (data['products'] as List? ?? const []) : const [];
      return [
        for (final row in rows.whereType<Map>())
          if (row['active'] != false &&
              '${row['nombre'] ?? ''}'.trim().isNotEmpty)
            SearchHit(
              scope: SearchScope.inventory,
              title: '${row['nombre']}',
              subtitle: [
                if ('${row['available_stock'] ?? ''}'.trim().isNotEmpty)
                  'Disponible: ${row['available_stock']} '
                      '${row['stock_unit'] ?? ''}'.trim(),
                if ('${row['codigo_barras'] ?? ''}'.trim().isNotEmpty)
                  'Código ${row['codigo_barras']}',
              ].where((text) => text.trim().isNotEmpty).join(' · '),
              route: 'Inventario',
              keywords: [
                '${row['codigo_barras'] ?? ''}',
                '${row['category'] ?? ''}',
                'producto',
              ],
            ),
      ];
    case SearchScope.catalog:
      final catalog = await ManufacturerPautaCatalog.load();
      // Un producto repite una pauta por especie y por indicación: el buscador
      // muestra el producto una vez y suma lo que se pueda teclear.
      final titles = <String, String>{};
      final subtitles = <String, String>{};
      final keywords = <String, Set<String>>{};
      for (final pauta in catalog.pautas) {
        titles.putIfAbsent(pauta.productUrl, () => pauta.productName);
        subtitles.putIfAbsent(
          pauta.productUrl,
          () => [
            pauta.manufacturer,
            if (pauta.ingredients.trim().isNotEmpty) pauta.ingredients,
            'sin validar',
          ].where((text) => text.trim().isNotEmpty).join(' · '),
        );
        (keywords[pauta.productUrl] ??= {}).addAll([
          pauta.ingredients,
          pauta.indication,
          pauta.species,
          pauta.presentation,
          'medicamento',
          'sin validar',
        ]);
      }
      return [
        for (final entry in titles.entries)
          SearchHit(
            scope: SearchScope.catalog,
            title: entry.value,
            subtitle: subtitles[entry.key],
            route: 'Vademécum',
            keywords: [
              ...keywords[entry.key]!.where((text) => text.trim().isNotEmpty),
            ],
          ),
      ];
    case SearchScope.destinations:
      return [
        for (final group in sectionGroups)
          for (final page in group.pages)
            if (allowed(page))
              SearchHit(
                scope: SearchScope.destinations,
                title: page,
                subtitle: group.title,
                route: page,
                keywords: [group.title, ...?searchDestinationAliases[page]],
              ),
      ];
  }
}
