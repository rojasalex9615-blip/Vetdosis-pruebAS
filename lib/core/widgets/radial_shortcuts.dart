import 'package:flutter/services.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../vet_ui/vet_icons.dart';
import 'brand_gradient.dart';
import 'contrast.dart';

typedef RayItem = (String, IconData);
const rayCalculations = 'Accesos de cálculo';

class RadialShortcuts extends StatefulWidget {
  const RadialShortcuts({
    super.key,
    required this.scope,
    required this.options,
    required this.onSelect,
  });
  final String scope;
  final List<RayItem> options;
  final ValueChanged<String> onSelect;
  @override
  State<RadialShortcuts> createState() => _RadialShortcutsState();
}

class _RadialShortcutsState extends State<RadialShortcuts> {
  final portal = OverlayPortalController();
  LocalHistoryEntry? entry;
  List<String>? saved;
  Offset center = Offset.zero;
  int hover = -1;
  double radius = 130;
  bool dragging = false;
  String get storageKey => 'ray.v1.${widget.scope}';
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final key = storageKey;
    final prefs = await SharedPreferences.getInstance();
    if (mounted &&
        key == storageKey &&
        saved == null &&
        prefs.containsKey(key)) {
      setState(() => saved = prefs.getStringList(key));
    }
  }

  List<RayItem> get items {
    final choices = {for (final item in widget.options) item.$1: item};
    final result = [
      for (final name in saved ?? choices.keys)
        if (choices.containsKey(name)) choices[name]!,
    ].take(4).toList();
    result.insert(result.length ~/ 2, (rayCalculations, VetIcons.calculator));
    return result;
  }

  @override
  void dispose() {
    final old = entry;
    entry = null;
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => old.remove());
    }
    super.dispose();
  }

  void close() {
    entry?.remove();
  }

  void open({bool drag = false}) {
    if (portal.isShowing) return;
    final box = context.findRenderObject()! as RenderBox;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    center = box.localToGlobal(box.size.center(Offset.zero), ancestor: overlay);
    radius = math
        .min(150, math.min(center.dx, overlay.size.width - center.dx) - 30)
        .clamp(60, 150)
        .toDouble();
    hover = -1;
    dragging = drag;
    entry = LocalHistoryEntry(
      onRemove: () {
        if (!mounted) return;
        entry = null;
        portal.hide();
        dragging = false;
      },
    );
    ModalRoute.of(context)!.addLocalHistoryEntry(entry!);
    if (drag) HapticFeedback.lightImpact();
    portal.show();
  }

  Offset delta(int i, int count) {
    final angle = (i - count ~/ 2) * .64;
    return Offset(math.sin(angle), -math.cos(angle)) * radius;
  }

  void move(LongPressMoveUpdateDetails d) {
    if (!dragging) return;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final offset = overlay.globalToLocal(d.globalPosition) - center;
    final list = items;
    int next = -1;
    double best = 42;
    for (int i = 0; i < list.length; i++) {
      final distance = (delta(i, list.length) - offset).distance;
      if (distance < best) {
        best = distance;
        next = i;
      }
    }
    if (next != hover) {
      if (next >= 0) HapticFeedback.selectionClick();
      setState(() => hover = next);
    }
  }

  void choose(String name) {
    close();
    if (name == rayCalculations || widget.options.any((e) => e.$1 == name)) {
      widget.onSelect(name);
    }
  }

  Future<void> edit() async {
    close();
    final selected = items
        .map((e) => e.$1)
        .where((e) => e != rayCalculations)
        .toList();
    final options = widget.options;
    final result = await showModalBottomSheet<List<String>>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => SafeArea(
          child: FractionallySizedBox(
            heightFactor: .78,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: ListView(
                children: [
                  Text(
                    'Personalizar el rayo',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const Text(
                    'Elige hasta cuatro accesos en el orden que prefieras. Los cálculos rápidos se quedan en el centro.',
                  ),

                  for (final item in options)
                    CheckboxListTile(
                      title: Text(item.$1),
                      secondary: selected.contains(item.$1)
                          ? Text('${selected.indexOf(item.$1) + 1}')
                          : Icon(item.$2),
                      value: selected.contains(item.$1),
                      onChanged:
                          !selected.contains(item.$1) && selected.length >= 4
                          ? null
                          : (checked) => refresh(() {
                              if (checked == true) {
                                selected.add(item.$1);
                              } else {
                                selected.remove(item.$1);
                              }
                            }),
                    ),
                  Wrap(
                    spacing: 16,
                    children: [
                      TextButton(
                        onPressed: () => refresh(() {
                          selected
                            ..clear()
                            ..addAll(options.take(4).map((e) => e.$1));
                        }),
                        child: const Text('Restablecer'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, selected),
                        child: const Text('Guardar'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (result == null || !mounted) return;
    final key = storageKey;
    setState(() => saved = result);
    final prefs = await SharedPreferences.getInstance();
    final stored = await prefs.setStringList(key, result);
    if (!stored && mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('No se guardaron los accesos en el dispositivo.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => OverlayPortal(
    controller: portal,
    overlayChildBuilder: panel,
    child: GestureDetector(
      onLongPressStart: (_) => open(drag: true),
      onLongPressMoveUpdate: move,
      onLongPressCancel: close,
      onLongPressEnd: (_) {
        if (!dragging) return;
        final list = items;
        if (hover >= 0 && hover < list.length) {
          choose(list[hover].$1);
        } else {
          close();
        }
      },
      child: Semantics(
        label: 'Accesos rápidos',
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: brandGradient(),
          ),
          child: FloatingActionButton(
            heroTag: 'dose-label-scanner',
            backgroundColor: Colors.transparent,
            foregroundColor: inkOnGradient(brandGradientColors),
            elevation: 0,
            highlightElevation: 0,
            hoverElevation: 0,
            focusElevation: 0,
            onPressed: () => open(),
            child: const Icon(VetIcons.quickActions),
          ),
        ),
      ),
    ),
  );
  Widget panel(BuildContext context) {
    final list = items;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final top = center.dy - radius - 42;
    final compact =
        top < 110 || MediaQuery.textScalerOf(context).scale(16) > 25;
    return BlockSemantics(
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: [
            Positioned.fill(
              child: ModalBarrier(
                color: const Color(0x9c10152b),
                onDismiss: close,
                semanticsLabel: 'Cerrar accesos',
              ),
            ),
            if (compact && !dragging)
              SafeArea(
                child: Center(
                  child: Card(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final item in list)
                          ListTile(
                            leading: Icon(item.$2),
                            title: Text(item.$1),
                            onTap: () => choose(item.$1),
                          ),
                        ListTile(
                          title: const Text('Personalizar'),
                          onTap: edit,
                        ),
                        ListTile(title: const Text('Cerrar'), onTap: close),
                      ],
                    ),
                  ),
                ),
              )
            else ...[
              if (top > 60)
                Positioned(
                  left: 8,
                  right: 8,
                  bottom: MediaQuery.sizeOf(context).height - top,
                  child: Center(
                    child: Material(
                      borderRadius: BorderRadius.circular(24),
                      child: hover >= 0 && hover < list.length
                          ? Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              child: Text(list[hover].$1),
                            )
                          : TextButton.icon(
                              onPressed: edit,
                              icon: const Icon(Icons.tune),
                              label: const Text('Personalizar'),
                            ),
                    ),
                  ),
                ),
              for (int i = 0; i < list.length; i++)
                Positioned(
                  left: center.dx - 26,
                  top: center.dy - 26,
                  width: 52,
                  height: 52,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: reduced
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    builder: (context, v, child) => Transform.translate(
                      offset: delta(i, list.length) * v,
                      child: Transform.scale(scale: v, child: child),
                    ),
                    child: circle(
                      list[i],
                      i,
                      i == hover,
                      () => choose(list[i].$1),
                    ),
                  ),
                ),
              Positioned(
                left: center.dx - 30,
                top: center.dy - 30,
                width: 60,
                height: 60,
                child: circle(
                  ('Cerrar', VetIcons.quickActions),
                  5,
                  false,
                  close,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget circle(RayItem item, int i, bool active, VoidCallback tap) {
    const palette = [
      Color(0xff57ead8),
      Color(0xff71dafa),
      Color(0xffa29fff),
      Color(0xffc29aff),
      Color(0xff81c8ff),
    ];
    final a = palette[i % 5];
    return AnimatedScale(
      scale: active ? 1.18 : 1,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 100),
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: i == 5
              ? brandGradient()
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [a, palette[(i + 1) % 5]],
                ),
          border: Border.all(
            color: active ? Colors.white : Colors.white54,
            width: active ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: a.withValues(alpha: active ? .65 : .32),
              blurRadius: active ? 18 : 10,
            ),
          ],
        ),
        child: IconButton(
          tooltip: item.$1,
          color: const Color(0xff162440),
          onPressed: tap,
          icon: Icon(item.$2),
        ),
      ),
    );
  }
}
