import 'package:flutter/material.dart';

/// Keep the user's font scale and palette, including high contrast.
extension RecordTypography on BuildContext {
  TextStyle get recordTitle => Theme.of(
    this,
  ).textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w800, height: 1.32);

  TextStyle get recordDetail => Theme.of(
    this,
  ).textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.w500, height: 1.5);

  TextStyle get recordNote => Theme.of(this).textTheme.bodySmall!.copyWith(
    fontSize: 12,
    height: 1.5,
    color: Theme.of(this).colorScheme.onSurfaceVariant,
  );

  TextStyle get recordValue => recordDetail.copyWith(
    fontWeight: FontWeight.w700,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}
