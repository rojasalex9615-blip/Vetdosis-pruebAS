import '../../../core/widgets/brand_gradient.dart';
import '../../../core/widgets/contrast.dart';
import '../../../core/widgets/neu_controls.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../vet_ui/vet_icons.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_theme.dart';

/// UI state only. The single AiScreen owns its existing conversation and draft.
class AssistantHost extends StatefulWidget {
  const AssistantHost({
    super.key,
    required this.scope,
    required this.module,
    required this.chat,
    required this.child,
    required this.openMain,
  });
  final String scope, module;
  final Widget chat, child;
  final VoidCallback openMain;
  static AssistantHostState? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Access>()?.state;

  @override
  State<AssistantHost> createState() => AssistantHostState();
}

class _Access extends InheritedWidget {
  const _Access(this.state, this.keyboard, {required super.child});
  final bool keyboard;
  final AssistantHostState state;
  @override
  bool updateShouldNotify(_Access oldWidget) => true;
}

class AssistantHostState extends State<AssistantHost>
    with WidgetsBindingObserver {
  static AssistantHostState? _owner;
  static const channel = MethodChannel('vetdosis/assistant');
  bool get android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool integrated = false,
      visible = true,
      overlay = false,
      notification = false;
  bool expanded = false,
      opened = false,
      started = false,
      ready = false,
      foreground = true;
  bool get main => widget.module == 'Asistente IA';
  bool get panel => integrated && opened && !main;
  Offset position = const Offset(1, .75);
  String? notice;
  String get prefKey => 'assistant.ui.v1.${widget.scope}';
  SharedPreferences? prefs;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    foreground =
        (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) ==
        AppLifecycleState.resumed;
    if (android) {
      _owner = this;
      channel.setMethodCallHandler((call) async {
        if (call.method == 'open' && mounted) await syncNative();
      });
    }
    load();
  }

  Future<void> load() async {
    try {
      prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final data = jsonDecode(prefs!.getString(prefKey) ?? '{}') as Map;
      visible = data['show'] != false;
      position = Offset(
        data['left'] == true ? 0 : 1,
        ((data['y'] as num?)?.toDouble() ?? .75).clamp(0, 1),
      );
      integrated = data['integrated'] == true;
      notification = integrated && data['notification'] == true;
      overlay = integrated && data['overlay'] == true;
    } catch (_) {
      notice = 'No se pudieron leer las preferencias del asistente.';
    }
    if (!mounted) return;
    setState(() {
      ready = true;
      started = integrated && main;
    });
    await syncNative();
  }

  void save() {
    prefs
        ?.setString(
          prefKey,
          jsonEncode({
            'integrated': integrated,
            'show': visible,
            'left': position.dx < .5,
            'y': position.dy,
            'overlay': overlay,
            'notification': notification,
          }),
        )
        .catchError((_) {
          if (mounted) {
            setState(
              () => notice = 'No se pudo guardar la posición o el modo.',
            );
          }
          return false;
        });
  }

  int revision = 0;
  Future<void> syncNative({String? request}) async {
    if (!android || !ready || !foreground) return;
    final stamp = ++revision;
    try {
      final response = await channel.invokeMapMethod<String, bool>('sync', {
        'notification': integrated && notification,
        'overlay': integrated && overlay,
        'left': position.dx < .5,
        'y': position.dy,
        'request': request,
      });
      if (!mounted || stamp != revision || response == null) return;
      if (request == null &&
          ((overlay && response['overlay'] != true) ||
              (notification && response['notification'] != true))) {
        setState(() {
          overlay = overlay && response['overlay'] == true;
          notification = notification && response['notification'] == true;
          notice = 'Acceso desactivado. Comprueba los permisos de Android.';
        });
        save();
      }
      if (integrated && response['open'] == true && mounted) widget.openMain();
    } on PlatformException {
      if (mounted && stamp == revision) {
        setState(() {
          notice = 'Android no pudo activar el acceso. Revisa los permisos.';
          overlay = false;
          notification = false;
        });
        save();
      }
    } on MissingPluginException {
      if (mounted) {
        setState(
          () => notice = 'Acceso de Android no disponible en esta versión.',
        );
      }
    }
  }

  void update(VoidCallback change, {String? request}) {
    setState(() {
      notice = null;
      change();
    });
    save();
    syncNative(request: request);
  }

  void redraw(VoidCallback update) => setState(update);
  void minimize() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      opened = false;
      expanded = false;
    });
  }

  @override
  void didUpdateWidget(AssistantHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.module != widget.module) {
      if (oldWidget.module == 'Asistente IA' || main || panel) {
        opened = false;
        expanded = false;
      }
      if (main && integrated) started = true;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (active != foreground) setState(() => foreground = active);
    if (active) syncNative();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (android && _owner == this) {
      _owner = null;
      channel.setMethodCallHandler(null);
      channel.invokeMethod<void>('stop').catchError((_) {});
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Access(
    this,
    MediaQuery.viewInsetsOf(context).bottom > 0,
    child: widget.child,
  );
}

class AssistantStage extends StatelessWidget {
  const AssistantStage({
    super.key,
    required this.child,
    this.reserveShortcut = false,
    this.reserveDock = false,
  });
  final bool reserveShortcut;
  final bool reserveDock;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final host = AssistantHost.of(context);
    if (host == null) return child;
    final show = host.main || host.panel;
    final keyboard = context
        .dependOnInheritedWidgetOfExactType<_Access>()!
        .keyboard;
    return LayoutBuilder(
      builder: (context, bounds) {
        const size = 52.0;
        final theme = Theme.of(context);
        final highContrast = MediaQuery.highContrastOf(context);
        final dark = theme.brightness == Brightness.dark;
        final colors = theme.colorScheme;
        final dockInset = reserveDock
            ? MediaQuery.paddingOf(context).bottom
            : 0.0;
        final w = bounds.maxWidth,
            h = math.max(0.0, bounds.maxHeight - dockInset);
        final bottomSpace = reserveShortcut ? 80.0 : 0.0;
        final dx = math.max(1.0, w - size - 16),
            dy = math.max(1.0, h - size - 24 - bottomSpace);
        final full = host.main || host.expanded || keyboard || h < 370;
        final panelWidth = full ? w : math.min(470.0, w - 16);
        final panelHeight = full ? h : h * .83;
        return Stack(
          children: [
            Positioned.fill(child: child),
            if (host.integrated &&
                !show &&
                host.foreground &&
                host.visible &&
                !keyboard &&
                h > 90 + bottomSpace &&
                w > 90)
              Positioned(
                left: 8 + dx * host.position.dx,
                top: 12 + dy * host.position.dy,
                child: GestureDetector(
                  key: const ValueKey('assistant-bubble'),
                  onLongPress: () => host.update(() => host.visible = false),
                  onPanUpdate: (d) => host.redraw(() {
                    host.position = Offset(
                      (host.position.dx + d.delta.dx / dx).clamp(0, 1),
                      (host.position.dy + d.delta.dy / dy).clamp(0, 1),
                    );
                  }),
                  onPanEnd: (_) => host.update(
                    () => host.position = Offset(
                      host.position.dx < .5 ? 0 : 1,
                      host.position.dy,
                    ),
                  ),
                  child: Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: highContrast ? colors.primary : null,
                      gradient: highContrast ? null : brandGradient(),
                      border: Border.all(
                        color: highContrast
                            ? colors.onPrimary
                            : Colors.white.withValues(alpha: dark ? 0.4 : .72),
                      ),
                      boxShadow: highContrast
                          ? null
                          : [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: dark ? 0.35 : .15,
                                ),
                                blurRadius: 9,
                                offset: const Offset(1, 4),
                              ),
                              BoxShadow(
                                color: VetColors.brandLilac.withValues(
                                  alpha: dark ? 0.48 : .34,
                                ),
                                blurRadius: 14,
                                offset: const Offset(3, 3),
                              ),
                              BoxShadow(
                                color: VetColors.brandAqua.withValues(
                                  alpha: dark ? 0.36 : .24,
                                ),
                                blurRadius: 12,
                                offset: const Offset(-3, -2),
                              ),
                            ],
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: IconButton(
                        tooltip: 'Asistente · ${host.widget.module}',
                        icon: Icon(
                          VetIcons.sparkles,
                          size: 26,
                          color: highContrast
                              ? colors.onPrimary
                              : inkOnGradient(brandGradientColors),
                        ),
                        onPressed: () => host.redraw(() {
                          host.started = true;
                          host.opened = true;
                        }),
                      ),
                    ),
                  ),
                ),
              ),
            if (show || (host.started && host.integrated))
              Positioned(
                key: const ValueKey("assistant-chat"),
                right: full ? 0 : 8,
                bottom: dockInset + (full ? 0 : 8),
                width: panelWidth,
                height: panelHeight,
                child: Offstage(
                  offstage: !show || !host.foreground,
                  child: TickerMode(
                    enabled: show && host.foreground,
                    child: Material(
                      elevation: full ? 0 : 10,
                      shadowColor: dark
                          ? VetColors.brandSky.withValues(alpha: .4)
                          : null,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(full ? 0 : 24),
                        side: full
                            ? BorderSide.none
                            : BorderSide(
                                color: colors.primary.withValues(
                                  alpha: highContrast ? 1 : .28,
                                ),
                              ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: SafeArea(
                        bottom: !reserveDock,
                        child: Column(
                          children: [
                            if (!host.main && h >= 110)
                              Row(
                                children: [
                                  const SizedBox(width: 14),
                                  if (panelWidth >= 300) ...[
                                    BrandGradientIcon(
                                      VetIcons.sparkles,
                                      background: colors.surface,
                                      size: 21,
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  Expanded(
                                    child: Text(
                                      host.widget.module,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: host.expanded
                                        ? 'Reducir chat'
                                        : 'Ampliar chat',
                                    onPressed: () => host.redraw(
                                      () => host.expanded = !host.expanded,
                                    ),
                                    icon: Icon(
                                      host.expanded
                                          ? Icons.fullscreen_exit
                                          : Icons.fullscreen,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Abrir chat principal',
                                    onPressed: host.widget.openMain,
                                    icon: const Icon(Icons.open_in_full),
                                  ),
                                  IconButton(
                                    tooltip: 'Minimizar chat',
                                    onPressed: host.minimize,
                                    icon: const Icon(Icons.remove),
                                  ),
                                ],
                              ),
                            Expanded(
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.all(12),
                                child: MediaQuery(
                                  data: MediaQuery.of(context).copyWith(
                                    size: Size(panelWidth, panelHeight),
                                  ),
                                  child: host.widget.chat,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class AssistantPreferences extends StatelessWidget {
  const AssistantPreferences({super.key});
  @override
  Widget build(BuildContext context) {
    final host = AssistantHost.of(context);
    if (host == null || !host.ready) return const SizedBox.shrink();
    return VetCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: const VetIconBox(
              icon: VetIcons.sparkles,
              accent: VetColors.violet,
              size: 36,
              softGlyphGlow: true,
            ),
            title: Text(
              'Asistente IA',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          RadioGroup<bool>(
            groupValue: host.integrated,
            onChanged: (value) {
              if (value == null) return;
              host.update(() {
                host.integrated = value;
                if (!value) {
                  host.overlay = false;
                  host.notification = false;
                  host.opened = false;
                  host.started = false;
                  host.expanded = false;
                }
              });
            },
            child: const Column(
              children: [
                NeuRadioTile<bool>(
                  value: false,
                  title: Text('Asistencia mínima'),
                  subtitle: Text('Solo el chat habitual.'),
                ),
                NeuRadioTile<bool>(
                  value: true,
                  title: Text('Asistencia semiintegrada'),
                  subtitle: Text('Chat flotante y accesos opcionales.'),
                ),
              ],
            ),
          ),
          if (host.integrated) ...[
            NeuSwitchTile(
              title: const Text('Mostrar burbuja interna'),
              subtitle: const Text(
                'Arrástrala para moverla o mantenla pulsada para ocultarla.',
              ),
              value: host.visible,
              onChanged: (v) => host.update(() => host.visible = v),
            ),
            NeuSwitchTile(
              title: const Text('Colocar a la izquierda'),
              value: host.position.dx < .5,
              onChanged: (v) => host.update(
                () => host.position = Offset(v ? 0 : 1, host.position.dy),
              ),
            ),
            if (host.android) ...[
              NeuSwitchTile(
                title: const Text('Acceso desde notificaciones'),
                value: host.notification,
                onChanged: (v) => host.update(
                  () => host.notification = v,
                  request: v ? 'notification' : null,
                ),
              ),
              NeuSwitchTile(
                title: const Text('Burbuja sobre otras apps'),
                subtitle: const Text(
                  'Solo un acceso a VetDosis. Android exige permiso de superposición y muestra una notificación de servicio.',
                ),
                value: host.overlay,
                onChanged: (v) => host.update(
                  () => host.overlay = v,
                  request: v ? 'overlay' : null,
                ),
              ),
            ],
          ],
          if (host.notice != null) ListTile(subtitle: Text(host.notice!)),
        ],
      ),
    );
  }
}
