import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/widgets/accent_glow.dart';
import '../../../core/widgets/horizontal_choice_strip.dart';
import '../../../core/widgets/workspace_panel.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_icons.dart';
import '../domain/universal_search.dart';

/// Carga los resultados de un apartado. La cáscara la construye con los
/// repositorios que la persona ya puede consultar.
typedef UniversalSearchLoader =
    Future<List<SearchHit>> Function(SearchScope scope);

/// Buscador transversal (UX03): un solo campo para llegar a pacientes,
/// tutores, citas, productos, medicamentos y apartados.
///
/// No decide permisos: [scopes] ya viene filtrado y cada resultado abre el
/// apartado donde el servidor vuelve a autorizar. [unavailable] son los
/// apartados permitidos sin fuente ahora mismo (sin conexión), que se nombran
/// en vez de desaparecer sin explicación.
class UniversalSearchScreen extends StatefulWidget {
  const UniversalSearchScreen({
    super.key,
    required this.scopes,
    required this.load,
    required this.onOpen,
    this.unavailable = const <SearchScope>{},
    this.offline = false,
    this.sessionChanges,
    this.isSessionCurrent,
    this.onRestart,
    this.debounce = const Duration(milliseconds: 250),
  });

  final List<SearchScope> scopes;
  final Set<SearchScope> unavailable;
  final UniversalSearchLoader load;
  final ValueChanged<SearchHit> onOpen;
  final bool offline;
  final Listenable? sessionChanges;
  final bool Function()? isSessionCurrent;
  final VoidCallback? onRestart;
  final Duration debounce;

  @override
  State<UniversalSearchScreen> createState() => _UniversalSearchScreenState();
}

class _UniversalSearchScreenState extends State<UniversalSearchScreen> {
  final search = TextEditingController();
  final Map<SearchScope, List<SearchHit>> _hits = {};
  final Map<SearchScope, String> _errors = {};
  final Set<SearchScope> _loading = {};
  UniversalSearchIndex? _index;
  SearchScope? _filter;
  Timer? _timer;
  String query = '';
  bool _invalidated = false;

  bool get _current =>
      !_invalidated && (widget.isSessionCurrent?.call() ?? true);

  void _sessionChanged() {
    if (!mounted || _invalidated || _current) return;
    _timer?.cancel();
    search.clear();
    setState(() {
      _invalidated = true;
      _hits.clear();
      _errors.clear();
      _loading.clear();
      _index = null;
      _filter = null;
      query = '';
    });
  }

  @override
  void initState() {
    super.initState();
    widget.sessionChanges?.addListener(_sessionChanged);
    for (final scope in widget.scopes) {
      _load(scope);
    }
  }

  @override
  void dispose() {
    widget.sessionChanges?.removeListener(_sessionChanged);
    _timer?.cancel();
    search.dispose();
    super.dispose();
  }

  Future<void> _load(SearchScope scope) async {
    if (!_current) return;
    setState(() => _loading.add(scope));
    try {
      final hits = await widget.load(scope);
      if (!mounted || !_current) return;
      setState(() {
        _hits[scope] = hits;
        _errors.remove(scope);
        _index = UniversalSearchIndex([
          for (final value in _hits.values) ...value,
        ]);
      });
    } catch (_) {
      if (!mounted || !_current) return;
      setState(
        () => _errors[scope] =
            'No se pudo consultar ${scope.label.toLowerCase()}. '
            'Revisa conexión y permisos.',
      );
    } finally {
      if (mounted && _current) setState(() => _loading.remove(scope));
    }
  }

  void _onQueryChanged(String value) {
    _timer?.cancel();
    _timer = Timer(widget.debounce, () {
      if (!mounted || !_current) return;
      setState(() {
        query = value;
        // Un filtro por apartado que deja de tener coincidencias escondería
        // resultados de otros apartados y, si solo queda un grupo, la fila de
        // chips desaparece y no habría forma de soltarlo: se suelta solo.
        if (_filter != null) {
          final outcome =
              _index?.search(value) ?? const SearchOutcome(query: '');
          if (!outcome.groups.any((group) => group.scope == _filter)) {
            _filter = null;
          }
        }
      });
    });
  }

  void _clear() {
    _timer?.cancel();
    search.clear();
    setState(() {
      query = '';
      _filter = null;
    });
  }

  bool get _loadingAnything => _loading.isNotEmpty;

  List<SearchGroup> get _visibleGroups {
    final outcome = _index?.search(query) ?? const SearchOutcome(query: '');
    final groups = _filter == null
        ? outcome.groups
        : outcome.groups.where((g) => g.scope == _filter).toList();
    return groups;
  }

  bool get _tooShort {
    final normalized = normalizeSearchText(query);
    return normalized.isNotEmpty &&
        normalized.length < universalSearchMinimumChars;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!_current) {
      return Scaffold(
        appBar: AppBar(title: const Text('Buscar en la clínica')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'El acceso cambió. Consulta de nuevo con tus permisos vigentes.',
                ),
                if (widget.onRestart != null) ...[
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: widget.onRestart,
                    icon: const Icon(VetIcons.refresh),
                    label: const Text('Reabrir búsqueda'),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }
    final groups = _visibleGroups;
    final outcome = _index?.search(query) ?? const SearchOutcome(query: '');
    return Scaffold(
      appBar: AppBar(title: const Text('Buscar en la clínica')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: TextField(
                    key: const ValueKey('universal-search-field'),
                    controller: search,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      labelText: 'Buscar en la clínica',
                      hintText: 'Paciente, tutor, cita, producto o apartado',
                      prefixIcon: const Icon(VetIcons.search),
                      suffixIcon: query.isEmpty && search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Limpiar búsqueda',
                              icon: const Icon(VetIcons.close),
                              onPressed: _clear,
                            ),
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: _onQueryChanged,
                  ),
                ),
                if (widget.offline)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      'Sin conexión: se busca en los apartados y en el '
                      'vademécum guardado. Pacientes, agenda e inventario '
                      'requieren conexión.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (widget.unavailable.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Text(
                      'No se consulta ahora: '
                      '${widget.unavailable.map((s) => s.label).join(', ')}.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (outcome.groups.length > 1)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: HorizontalChoiceStrip(
                      children: [
                        glowChip(
                          ChoiceChip(
                            label: Text('Todo (${outcome.total})'),
                            selected: _filter == null,
                            onSelected: (_) => setState(() => _filter = null),
                          ),
                        ),
                        for (final group in outcome.groups)
                          glowChip(
                            ChoiceChip(
                              label: Text(
                                '${group.scope.label} (${group.total})',
                              ),
                              selected: _filter == group.scope,
                              onSelected: (_) =>
                                  setState(() => _filter = group.scope),
                            ),
                          ),
                      ],
                    ),
                  ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
                    children: [
                      if (_tooShort)
                        _Note(
                          icon: VetIcons.search,
                          text:
                              'Escribe al menos $universalSearchMinimumChars '
                              'letras para buscar.',
                        ),
                      if (!_tooShort && query.trim().isEmpty)
                        _IdleHint(
                          loaded: _hits,
                          loading: _loading,
                          scopes: widget.scopes,
                        ),
                      if (!_tooShort && query.trim().isNotEmpty) ...[
                        if (groups.isEmpty &&
                            !_loadingAnything &&
                            _errors.isEmpty)
                          VetEmptyState(
                            icon: VetIcons.searchOff,
                            text:
                                'Sin coincidencias para «${query.trim()}». '
                                'Se busca solo en los apartados disponibles.',
                          ),
                        for (final group in groups) ...[
                          _GroupHeader(group: group),
                          for (final hit in group.hits)
                            _HitTile(
                              hit: hit,
                              onTap: () {
                                if (!_current) {
                                  _sessionChanged();
                                  return;
                                }
                                Navigator.of(context).pop();
                                widget.onOpen(hit);
                              },
                            ),
                        ],
                      ],
                      if (_loadingAnything)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            'Buscando…',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      for (final entry in _errors.entries)
                        _Note(icon: VetIcons.searchOff, text: entry.value),
                      const SizedBox(height: 16),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          'El buscador no muestra datos clínicos: abre el '
                          'apartado y allí se aplican los permisos de la '
                          'cuenta.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _IdleHint extends StatelessWidget {
  const _IdleHint({
    required this.loaded,
    required this.loading,
    required this.scopes,
  });

  final Map<SearchScope, List<SearchHit>> loaded;
  final Set<SearchScope> loading;
  final List<SearchScope> scopes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Escribe al menos $universalSearchMinimumChars letras. '
            'Se busca en:',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 8),
          for (final scope in scopes)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${scope.label} · '
                '${loading.contains(scope) ? 'cargando' : '${loaded[scope]?.length ?? 0}'}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.group});

  final SearchGroup group;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Row(
        children: [
          Icon(
            _scopeIcon(group.scope),
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              group.total > group.hits.length
                  ? '${group.scope.label} · ${group.hits.length} de ${group.total}'
                  : '${group.scope.label} · ${group.total}',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HitTile extends StatelessWidget {
  const _HitTile({required this.hit, required this.onTap});

  final SearchHit hit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = hit.route == null
        ? theme.colorScheme.primary
        : sectionAccent(hit.route!);
    return ListTile(
      key: ValueKey(
        'search-hit:${hit.scope.name}:${hit.patientId ?? hit.route ?? ''}:'
        '${hit.title}',
      ),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: accent.withValues(alpha: .16),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          hit.route == null ? _scopeIcon(hit.scope) : sectionIcon(hit.route!),
          color: accent,
          size: 20,
        ),
      ),
      title: Text(hit.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: hit.subtitle == null || hit.subtitle!.trim().isEmpty
          ? null
          : Text(hit.subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: const Icon(VetIcons.chevronRight),
      onTap: onTap,
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

IconData _scopeIcon(SearchScope scope) => switch (scope) {
  SearchScope.patients => VetIcons.paw,
  SearchScope.owners => VetIcons.userPaw,
  SearchScope.appointments => VetIcons.calendar,
  SearchScope.inventory => VetIcons.box,
  SearchScope.catalog => VetIcons.pills,
  SearchScope.destinations => VetIcons.compass,
};
