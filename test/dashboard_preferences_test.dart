import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/modules/dashboard/domain/dashboard_preferences.dart';

void main() {
  const modules = ['inventory', 'patients', 'agenda', 'hospital'];

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('preferences round-trip order, visibility and favorites', () async {
    final store = LocalDashboardPreferencesStore();
    final value = DashboardPreferences.defaults(modules)
        .withOrder(['agenda', 'inventory', 'patients', 'hospital'])
        .withVisibility('patients', false)
        .withFavorite('agenda', true);

    await store.save(scope: 'user-a:clinic-a:mvz:small', value: value);
    final restored = await store.read(
      scope: 'user-a:clinic-a:mvz:small',
      moduleIds: modules,
    );

    expect(restored.order, ['agenda', 'inventory', 'patients', 'hospital']);
    expect(restored.hidden, {'patients'});
    expect(restored.favorites, {'agenda'});
    expect(restored.visibleOrder(modules), ['agenda', 'inventory', 'hospital']);
  });

  test('user, clinic, role and area scopes are isolated', () async {
    final store = LocalDashboardPreferencesStore();
    final value = DashboardPreferences.defaults(modules)
        .withVisibility('inventory', false)
        .withFavorite('agenda', true);

    await store.save(scope: 'user-a:clinic-a:mvz:small', value: value);

    final otherUser = await store.read(
      scope: 'user-b:clinic-a:mvz:small',
      moduleIds: modules,
    );
    final otherClinic = await store.read(
      scope: 'user-a:clinic-b:mvz:small',
      moduleIds: modules,
    );
    final otherRole = await store.read(
      scope: 'user-a:clinic-a:auxiliar:small',
      moduleIds: modules,
    );
    final otherArea = await store.read(
      scope: 'user-a:clinic-a:mvz:production',
      moduleIds: modules,
    );

    for (final isolated in [otherUser, otherClinic, otherRole, otherArea]) {
      expect(isolated.hidden, isEmpty);
      expect(isolated.favorites, isEmpty);
      expect(isolated.order, modules);
    }
  });

  test('unknown IDs and duplicate order entries are ignored', () {
    final restored = DashboardPreferences.fromJson(
      '{"schema_version":1,"order":["agenda","agenda","unknown"],'
      '"hidden":["patients","unknown"],"favorites":["inventory","unknown"]}',
      moduleIds: modules,
    );

    expect(restored.order, ['agenda', 'inventory', 'patients', 'hospital']);
    expect(restored.hidden, {'patients'});
    expect(restored.favorites, {'inventory'});
  });

  test('eligibility filter never restores an unauthorized shortcut', () {
    final preferences = DashboardPreferences.defaults(modules)
        .withVisibility('patients', false)
        .withFavorite('hospital', true);

    expect(preferences.visibleOrder(['agenda', 'hospital']), ['agenda', 'hospital']);
    expect(preferences.visibleOrder(['agenda']), ['agenda']);
  });

  test('unknown schema safely falls back to defaults', () {
    final restored = DashboardPreferences.fromJson(
      '{"schema_version":9,"order":[],"hidden":[],"favorites":[]}',
      moduleIds: modules,
    );
    expect(restored.order, modules);
    expect(restored.hidden, isEmpty);
    expect(restored.favorites, isEmpty);
  });
}
