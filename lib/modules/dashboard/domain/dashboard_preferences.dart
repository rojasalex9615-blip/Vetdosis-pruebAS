import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Personal presentation preferences for the Home module shortcuts.
///
/// These preferences are deliberately separate from ClinicExperience:
/// hiding a shortcut never changes clinic-wide availability or permissions.
class DashboardPreferences {
  DashboardPreferences({
    required List<String> order,
    required Set<String> hidden,
    required Set<String> favorites,
  }) : order = List.unmodifiable(order),
       hidden = Set.unmodifiable(hidden),
       favorites = Set.unmodifiable(favorites);

  static const schemaVersion = 1;

  final List<String> order;
  final Set<String> hidden;
  final Set<String> favorites;

  factory DashboardPreferences.defaults(List<String> moduleIds) =>
      DashboardPreferences(order: moduleIds, hidden: const {}, favorites: const {});

  factory DashboardPreferences.fromJson(
    String? raw, {
    required List<String> moduleIds,
  }) {
    final defaults = DashboardPreferences.defaults(moduleIds);
    if (raw == null || raw.isEmpty) return defaults;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map || decoded['schema_version'] != schemaVersion) {
        return defaults;
      }
      final allowed = moduleIds.toSet();
      final rawOrder = decoded['order'];
      final rawHidden = decoded['hidden'];
      final rawFavorites = decoded['favorites'];
      if (rawOrder is! List ||
          rawHidden is! List ||
          rawFavorites is! List) {
        return defaults;
      }
      final seen = <String>{};
      final parsedOrder = <String>[
        for (final value in rawOrder)
          if (value is String && allowed.contains(value) && seen.add(value))
            value,
        for (final id in moduleIds)
          if (seen.add(id)) id,
      ];
      return DashboardPreferences(
        order: parsedOrder,
        hidden: rawHidden.whereType<String>().where(allowed.contains).toSet(),
        favorites: rawFavorites
            .whereType<String>()
            .where(allowed.contains)
            .toSet(),
      );
    } catch (_) {
      return defaults;
    }
  }

  DashboardPreferences withOrder(List<String> next) =>
      DashboardPreferences(order: next, hidden: hidden, favorites: favorites);

  DashboardPreferences withVisibility(String moduleId, bool visible) {
    final next = Set<String>.from(hidden);
    if (visible) {
      next.remove(moduleId);
    } else {
      next.add(moduleId);
    }
    return DashboardPreferences(order: order, hidden: next, favorites: favorites);
  }

  DashboardPreferences withFavorite(String moduleId, bool favorite) {
    final next = Set<String>.from(favorites);
    if (favorite) {
      next.add(moduleId);
    } else {
      next.remove(moduleId);
    }
    return DashboardPreferences(order: order, hidden: hidden, favorites: next);
  }

  List<String> visibleOrder(Iterable<String> eligibleIds) {
    final eligible = eligibleIds.toSet();
    return order.where((id) => eligible.contains(id) && !hidden.contains(id)).toList();
  }

  String toJson() => jsonEncode({
    'schema_version': schemaVersion,
    'order': order,
    'hidden': hidden.toList()..sort(),
    'favorites': favorites.toList()..sort(),
  });
}

/// Device-local persistence, scoped to user + clinic + role + active area.
///
/// This is not synchronized between devices and is never an authorization
/// source. The encoded scope avoids placing raw identifiers in preference keys.
class LocalDashboardPreferencesStore {
  static const _prefix = 'dashboard_home_preferences_v1_';

  String _key(String scope) =>
      '$_prefix${base64Url.encode(utf8.encode(scope)).replaceAll('=', '')}';

  /// Refreshes the plugin cache from platform storage before a read.
  Future<void> reload() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
  }

  Future<DashboardPreferences> read({
    required String scope,
    required List<String> moduleIds,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    return DashboardPreferences.fromJson(
      prefs.getString(_key(scope)),
      moduleIds: moduleIds,
    );
  }

  Future<void> save({
    required String scope,
    required DashboardPreferences value,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _key(scope);
    try {
      final saved = await prefs.setString(key, value.toJson());
      if (saved) return;
    } catch (_) {
      // SharedPreferences may have updated its in-memory cache before the
      // platform write failed. Reload below to reconcile with persisted data.
    }

    try {
      await prefs.reload();
    } catch (_) {
      throw StateError(
        'No se pudo confirmar si los cambios del Inicio llegaron a guardarse. '
        'Vuelve a cargar las preferencias antes de continuar.',
      );
    }
    // A matching in-memory value is not proof that the platform write
    // succeeded: SharedPreferences may have changed its cache before failing.
    // Keep the operation unsuccessful/uncertain unless setString returned true.
    throw StateError(
      'No se pudo confirmar que los cambios del Inicio se guardaran. '
      'Las preferencias se recargaron; vuelve a cargar antes de continuar.',
    );
  }

  Future<void> clear(String scope) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(scope));
  }
}
