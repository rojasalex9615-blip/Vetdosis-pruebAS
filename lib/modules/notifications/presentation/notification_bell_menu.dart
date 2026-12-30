import '../../../core/widgets/workspace_panel.dart';
import '../../../vet_ui/vet_components.dart' show VetIconBox;
import '../../../vet_ui/vet_theme.dart' show VetColors;
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../vet_ui/vet_icons.dart';
import '../../../core/widgets/brand_progress.dart';
import '../data/inbox_source.dart';
import '../domain/inbox.dart';

/// Campana de la barra: despliega las notificaciones recientes y marca con un
/// numero las que llegaron desde la ultima vez que se abrio.
///
/// Abrir el menu da por vistas las que se muestran; los puntos de «nuevo» se
/// conservan mientras el menu sigue abierto, para que se distinga que llego.
class NotificationBellMenu extends StatefulWidget {
  const NotificationBellMenu({
    super.key,
    required this.source,
    required this.seenStore,
    required this.clinicId,
    required this.userId,
    required this.onOpenItem,
    this.onOpenAll,
    this.refreshKey,
    this.iconBuilder,
    this.pollEvery = const Duration(minutes: 2),
    this.now = DateTime.now,
  });

  final InboxSource source;
  final InboxSeenStore seenStore;
  final String clinicId;
  final String userId;
  final ValueChanged<InboxItem> onOpenItem;

  /// Lleva a la pantalla completa de avisos del equipo.
  final VoidCallback? onOpenAll;

  /// Al cambiar (la pantalla actual) se vuelve a consultar, para que al
  /// volver de leer un mensaje el contador ya este al dia.
  final Object? refreshKey;

  /// Pinta el icono base; la barra Neu lo mete en su placa.
  final Widget Function(BuildContext context, bool unread)? iconBuilder;

  final Duration pollEvery;
  final DateTime Function() now;

  @override
  State<NotificationBellMenu> createState() => _NotificationBellMenuState();
}

class _NotificationBellMenuState extends State<NotificationBellMenu> {
  final _menu = MenuController();
  List<InboxItem> items = const [];
  DateTime? seen;

  /// La marca de visto anterior a abrir el menu: decide los puntos de nuevo
  /// que se ven dentro mientras esta abierto.
  DateTime? shownSeen;
  bool busy = false;
  String? error;
  int _generation = 0;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _refresh() {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    load();
  }

  void _start() {
    _poll?.cancel();
    load();
    _poll = Timer.periodic(widget.pollEvery, (_) {
      _refresh();
    });
  }

  @override
  void didUpdateWidget(NotificationBellMenu old) {
    super.didUpdateWidget(old);
    final scope =
        old.clinicId != widget.clinicId ||
        old.userId != widget.userId ||
        old.source != widget.source;
    if (scope) {
      // Otra cuenta u otra clinica: nada de lo mostrado le corresponde.
      items = const [];
      seen = null;
      shownSeen = null;
      _start();
    } else if (old.refreshKey != widget.refreshKey) {
      load();
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    final generation = ++_generation;
    // Sin setState: load() tambien corre desde initState. El indicador se
    // pinta en cuanto llega la respuesta o en el siguiente cuadro.
    busy = true;
    error = null;
    try {
      final stored = await widget.seenStore.read(
        widget.clinicId,
        widget.userId,
      );
      final next = await widget.source.load(widget.clinicId, widget.userId);
      if (!mounted || generation != _generation) return;
      setState(() {
        items = next;
        // Primera vez en este telefono: solo la ultima semana cuenta como
        // nueva, para no estrenar la campana con treinta pendientes.
        seen = stored ?? widget.now().toUtc().subtract(const Duration(days: 7));
      });
      if (_menu.isOpen) await _markSeen();
    } catch (_) {
      if (!mounted || generation != _generation) return;
      // Sin detalle: el error del servidor puede traer datos de la cuenta.
      setState(() => error = 'No se pudieron consultar tus notificaciones.');
    } finally {
      if (mounted && generation == _generation) setState(() => busy = false);
    }
  }

  /// Da por vistas las que hay. Se guarda la hora de la mas reciente, no la
  /// del telefono: un reloj adelantado no debe ocultar lo que llegue despues.
  Future<void> _markSeen() async {
    if (items.isEmpty) return;
    final newest = items.first.createdAt;
    if (seen != null && !newest.isAfter(seen!)) return;
    setState(() => seen = newest);
    try {
      await widget.seenStore.write(widget.clinicId, widget.userId, newest);
    } catch (_) {
      // Si no se pudo guardar, la proxima vez vuelven a salir como nuevas.
    }
  }

  int get unread => inboxUnread(items, seen);

  void _toggle() {
    if (_menu.isOpen) {
      _menu.close();
      return;
    }
    shownSeen = seen;
    _menu.open();
    _markSeen();
    _refresh();
  }

  Widget _tile(BuildContext context, InboxItem item, double width) {
    final fresh = isInboxUnread(item, shownSeen);
    final scheme = Theme.of(context).colorScheme;
    final neu =
        Theme.of(context).extension<WorkspaceStyle>()?.neumorphic == true &&
        !MediaQuery.highContrastOf(context);
    final accent = switch (item.kind) {
      InboxKind.task ||
      InboxKind.duty ||
      InboxKind.dutyCancelled => scheme.tertiary,
      _ => scheme.primary,
    };
    final tone = neu ? switch (item.kind) {
      InboxKind.task => VetColors.lilac,
      InboxKind.duty || InboxKind.dutyCancelled => VetColors.brandSky,
      InboxKind.privateMessage => VetColors.mint,
      InboxKind.mention => VetColors.brandLilac,
      InboxKind.announcement => VetColors.cyan,
      InboxKind.groupMessage => VetColors.turquoise,
    } : scheme.primary;
    return MenuItemButton(
      onPressed: () => widget.onOpenItem(item),
      style: MenuItemButton.styleFrom(
        backgroundColor: fresh
            ? tone.withValues(alpha: neu ? .10 : .065)
            : null,
        shape: neu
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: fresh
                      ? tone.withValues(alpha: .25)
                      : Colors.transparent,
                ),
              )
            : null,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      child: SizedBox(
        width: width - 24,
        child: Row(
          children: [
            if (neu)
              VetIconBox(
                icon: item.kind.icon,
                accent: tone,
                softPastel: true,
                size: 40,
                softGlyphGlow: true,
              )
            else
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: RadialGradient(
                    radius: .8,
                    colors: [
                      accent.withValues(alpha: .24),
                      accent.withValues(alpha: .06),
                    ],
                  ),
                  border: Border.all(color: accent.withValues(alpha: .18)),
                ),
                child: Icon(item.kind.icon, size: 20, color: accent),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: fresh ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  if (item.body.isNotEmpty)
                    Text(
                      item.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  Text(
                    '${item.kind.label} · ${inboxAge(item.createdAt, widget.now().toUtc())}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (fresh)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Semantics(
                  label: 'Nueva',
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: scheme.primary,
                      boxShadow: [
                        BoxShadow(
                          color: tone.withValues(alpha: .45),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = unread;
    final label = count > 99 ? '99+' : '$count';
    final scheme = Theme.of(context).colorScheme;
    final width = (MediaQuery.sizeOf(context).width - 32).clamp(160.0, 332.0);
    return MenuAnchor(
      controller: _menu,
      // El menu se recoloca solo para no salirse de la pantalla.
      alignmentOffset: const Offset(0, 4),
      // Sin recorte, las esquinas redondeadas dejaban ver el fondo cuadrado
      // del panel y se veia montado encima de la cabecera.
      clipBehavior: Clip.antiAlias,
      style: MenuStyle(
        maximumSize: WidgetStatePropertyAll(Size(width, 520)),
        backgroundColor: WidgetStatePropertyAll(
          scheme.surface.withValues(alpha: .98),
        ),
        side: WidgetStatePropertyAll(
          BorderSide(color: scheme.primary.withValues(alpha: .16)),
        ),
        elevation: const WidgetStatePropertyAll(8),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
      ),
      menuChildren: [
        Container(
          width: width,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                scheme.primary.withValues(alpha: .13),
                scheme.tertiary.withValues(alpha: .08),
              ],
            ),
          ),
          child: Row(
            children: [
              Icon(VetIcons.bell, color: scheme.primary, size: 21),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Notificaciones',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (busy)
          SizedBox(
            width: width,
            height: 42,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: BrandProgressBar(),
            ),
          ),
        if (error != null) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: SizedBox(
              width: width - 32,
              child: Row(
                children: [
                  Icon(VetIcons.warningTriangle, color: scheme.error),
                  const SizedBox(width: 12),
                  Expanded(child: Text(error!)),
                ],
              ),
            ),
          ),
          MenuItemButton(
            closeOnActivate: false,
            onPressed: _refresh,
            style: MenuItemButton.styleFrom(foregroundColor: scheme.primary),
            leadingIcon: const Icon(VetIcons.refresh),
            child: const Text('Reintentar'),
          ),
        ] else if (items.isEmpty && !busy)
          SizedBox(
            width: width,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(VetIcons.checkCircle, size: 34, color: scheme.primary),
                  const SizedBox(height: 10),
                  Text(
                    'No tienes notificaciones recientes.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Aquí aparecen anuncios, mensajes, tareas y cambios en tu horario.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            child: _tile(context, item, width - 12),
          ),
        if (widget.onOpenAll != null) ...[
          const Divider(height: 1),
          MenuItemButton(
            leadingIcon: const Icon(VetIcons.megaphone),
            onPressed: widget.onOpenAll,
            child: SizedBox(
              width: width - 90,
              child: const Text('Ver todos los anuncios y avisos'),
            ),
          ),
        ],
      ],
      builder: (context, controller, _) => IconButton(
        tooltip: count == 0
            ? 'Notificaciones, ninguna nueva'
            : 'Notificaciones, $count nuevas',
        onPressed: _toggle,
        icon: Badge(
          isLabelVisible: count > 0,
          label: ExcludeSemantics(child: Text(label)),
          offset: const Offset(6, -6),
          child:
              widget.iconBuilder?.call(context, count > 0) ??
              const Icon(VetIcons.bell),
        ),
      ),
    );
  }
}
