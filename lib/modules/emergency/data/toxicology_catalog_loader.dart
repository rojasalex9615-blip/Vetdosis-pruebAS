import 'package:flutter/services.dart';
import '../domain/toxicology_catalog.dart';
import '../domain/toxicology_catalog_import.dart';

Future<ToxicologyCatalog> loadToxicologyCatalog({AssetBundle? bundle}) async {
  final source = await (bundle ?? rootBundle)
      .loadString('assets/clinical/toxicologia-uam2021.json');
  return importToxicologyCatalog([source]);
}
