import 'package:flutter/services.dart';
import '../domain/toxicology_catalog.dart';
import '../domain/toxicology_catalog_import.dart';

/// The additional GLM document is opt-in for isolated QA only.
/// Normal application calls keep the existing UAM catalog unchanged.
Future<ToxicologyCatalog> loadToxicologyCatalog({
  AssetBundle? bundle,
  bool includeStagedGlm = false,
}) async {
  final assets = bundle ?? rootBundle;
  final source = await assets.loadString('assets/clinical/toxicologia-uam2021.json');
  final documents = [source];
  if (includeStagedGlm) {
    documents.add(await assets.loadString('assets/clinical/toxicologia-glm52.json'));
  }
  return importToxicologyCatalog(documents);
}
