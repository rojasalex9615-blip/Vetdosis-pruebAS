import 'package:flutter/services.dart';
import '../domain/toxicology_catalog.dart';
import '../domain/toxicology_catalog_import.dart';

/// Additional GLM references are documentary staging, not clinical approval.
/// Opt in only in an isolated review build or in a test.
Future<ToxicologyCatalog> loadToxicologyCatalog({
  AssetBundle? bundle,
  bool includeGlmStaging = const bool.fromEnvironment(
    'TOXICOLOGY_GLM_STAGING',
    defaultValue: false,
  ),
}) async {
  final assets = bundle ?? rootBundle;
  final source = await assets.loadString('assets/clinical/toxicologia-uam2021.json');
  if (!includeGlmStaging) return importToxicologyCatalog([source]);
  final glm = await assets.loadString('assets/clinical/toxicologia-glm52.json');
  return importToxicologyCatalog([source, glm]);
}
