import 'package:flutter/material.dart';

class ResponsiblePicker<T extends String?> extends StatelessWidget {
  const ResponsiblePicker({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });
  final T? value;
  final Map<T, String> options;
  final ValueChanged<T?> onChanged;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DropdownButtonFormField<T>(
      initialValue: value,
      isExpanded: true,
      itemHeight: null,
      borderRadius: BorderRadius.circular(22),
      dropdownColor: scheme.surface,
      iconEnabledColor: scheme.primary,
      decoration: InputDecoration(
        labelText: 'Responsable',
        prefixIcon: Icon(Icons.person_outline_rounded, color: scheme.primary),
      ),
      selectedItemBuilder: (_) => [
        for (final name in options.values)
          Text(name, overflow: TextOverflow.ellipsis),
      ],
      items: [
        for (final e in options.entries)
          DropdownMenuItem<T>(
            value: e.key,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              decoration: e.key == value
                  ? BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      gradient: LinearGradient(
                        colors: [
                          scheme.primary.withValues(alpha: .18),
                          scheme.tertiary.withValues(alpha: .12),
                        ],
                      ),
                    )
                  : null,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      e.value,
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontWeight: e.key == value
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (e.key == value) ...[
                    const SizedBox(width: 6),
                    Icon(
                      Icons.check_circle_rounded,
                      color: scheme.primary,
                      size: 20,
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
      onChanged: onChanged,
    );
  }
}
