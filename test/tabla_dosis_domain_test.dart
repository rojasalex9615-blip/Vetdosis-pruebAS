import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/domain/manufacturer_pauta.dart';
import 'package:vetdosis_pro/modules/doses/domain/pauta_farmacologica.dart';
import 'package:vetdosis_pro/modules/doses/domain/tabla_dosis.dart';

const _farmacologico = '''
{"schema_version":1,"version":"prueba","farmacos":[
  {"id":"F1","principio_activo":"Fenbendazol","grupo_clasificacion":"II"}],
 "dosis":[
  {"id":"D1","id_farmaco":"F1","especie":"Perro y gato","especies":["Perro","Gato"],
   "indicacion":"Parásitos","dosis_original":"50","unidad_original":"mg/kg",
   "dosis_min":"50","dosis_max":"50","base_calculo":"masa","via":"oral",
   "intervalo":"cada 24 h","duracion":"3 días",
   "condiciones_contraindicaciones":"No en gestación",
   "autor":"Ramsey, I. (ed.) / BSAVA","titulo":"BSAVA","anio":2017,
   "edicion_pagina":"274","estado_normalizacion":"verificada"},
  {"id":"D2","id_farmaco":"F1","especie":"Bovino","especies":["Bovino"],
   "indicacion":"Neumonía","dosis_min":"5","dosis_max":"10",
   "base_calculo":"masa","via":"i.m."}]}
''';

const _marcas = '''
{"schema_version":1,"note":"","pautas":[
  {"id":"m1","product_name":"PANACUR 10%","manufacturer":"LAB A",
   "product_url":"https://example.test/m1",
   "presentation":"Suspensión oral; frasco de 100 mL",
   "registro":"Q-1234","ingredients":"Fenbendazol",
   "ingredient_amount":"100","ingredient_unit":"mg","ingredient_base":"por mL",
   "species":"Caninos","indication":"Parásitos intestinales",
   "literal":"1 mL por 2 kg cada 24 h durante 3 días",
   "route":"Oral","dose_amount":"1","dose_unit":"mL",
   "dose_reference":"por 2 kg","rule":"proporcional al peso",
   "interval":"cada 24 horas","duration":"3 días",
   "age_weight_limits":"Mayores de 2 semanas",
   "contraindications":"No en hembras gestantes",
   "consulted_at":"2026-11-01","state":"sin verificar","warnings":[]}]}
''';

TablaDosis _tabla() => TablaDosis.desde(
  principios: FarmacologicoCatalog.parse(_farmacologico),
  marcas: ManufacturerPautaCatalog.parse(_marcas).pautas,
);


void main() {
  test('la tabla tiene las 15 columnas en cada fila', () {
    for (final fila in _tabla().filas) {
      expect(fila.columnas.length, 15);
      expect(fila.columnas.keys, [
        'Tipo',
        'Especie',
        'Principio activo',
        'Nombre comercial',
        'Presentación',
        'Indicación',
        'Dosis',
        'Vía',
        'Intervalo',
        'Duración',
        'Condiciones',
        'Edad y peso',
        'Fuente',
        'Año',
        'Estado',
      ]);
    }
  });

  test('principios y marcas conviven sin fundirse en una fila', () {
    final tabla = _tabla();
    expect(tabla.filas.length, 3);
    expect(tabla.dePrincipios, 2);
    expect(tabla.deMarcas, 1);

    final principio = tabla.filas.firstWhere(
      (f) => f.origen == OrigenDosis.principio,
    );
    expect(principio.principioActivo, 'Fenbendazol');
    expect(principio.nombreComercial, '—');
    expect(principio.dosis, '50 mg/kg');
    expect(principio.fuente, contains('BSAVA'));
    expect(principio.anio, '2017');
    expect(principio.estado, 'verificada');

    final marca = tabla.filas.singleWhere((f) => f.origen == OrigenDosis.marca);
    expect(marca.nombreComercial, 'PANACUR 10%');
    expect(marca.principioActivo, contains('Fenbendazol'));
    expect(marca.presentacion, contains('frasco de 100 mL'));
    expect(marca.dosis, contains('1 mL por 2 kg'));
    expect(marca.edadPeso, 'Mayores de 2 semanas');
    expect(marca.anio, '2026');
  });

  test('sin dato no se inventa: queda un guion', () {
    final bovino = _tabla().filas.firstWhere((f) => f.especie == 'Bovino');
    expect(bovino.intervalo, '—');
    expect(bovino.duracion, '—');
    expect(bovino.condiciones, '—');
    expect(bovino.fuente, '—', reason: 'esa pauta no cita libro');
  });

  test('buscar recorre las 15 columnas y respeta el origen', () {
    final tabla = _tabla();
    expect(tabla.buscar('panacur').single.nombreComercial, 'PANACUR 10%');
    expect(tabla.buscar('neumonia').single.especie, 'Bovino');
    expect(tabla.buscar('gestacion').single.origen, OrigenDosis.principio);
    expect(tabla.buscar('', origen: OrigenDosis.marca).length, 1);
    expect(tabla.buscar('', especie: 'Bovinos').single.especie, 'Bovino');
    expect(tabla.buscar('', especie: 'Perros').length, 2);
  });

  test('el CSV lleva encabezado de 15 columnas y una fila por pauta', () {
    final csv = tablaDosisCsv(_tabla().filas);
    expect(csv.startsWith('\uFEFF'), isTrue, reason: 'Excel necesita el BOM');
    final lineas = csv.substring(1).split('\r\n')..removeLast();
    expect(lineas.first, columnasTablaDosis.join(','));
    expect(lineas.length, 4);
    expect(lineas[1].split(',').first, 'Principio activo');
    expect(lineas.last.split(',').first, 'Marca comercial');
  });

  test('el CSV entrecomilla comas y comillas sin perder la coma decimal', () {
    final fila = FilaDosis(
      id: 'x',
      origen: OrigenDosis.marca,
      especie: 'Perros',
      grupos: const ['Perros'],
      principioActivo: 'Fenbendazol',
      nombreComercial: 'MARCA "ESPECIAL"',
      presentacion: 'Frasco 100 mL; caja',
      indicacion: 'Parásitos, giardia y más',
      dosis: '0,5 mL por 10 kg',
      via: 'Oral',
      intervalo: 'cada 24 h',
      duracion: '3 días',
      condiciones: '—',
      edadPeso: '—',
      fuente: 'LAB A',
      anio: '2026',
      estado: 'sin verificar',
    );
    final csv = tablaDosisCsv([fila], conBom: false, finLinea: '\n');
    final linea = csv.split('\n').firstWhere((l) => l.isNotEmpty && !l.startsWith('Tipo'));
    expect(linea, contains('"MARCA ""ESPECIAL"""'));
    expect(linea, contains('"Parásitos, giardia y más"'));
    expect(linea, contains('"0,5 mL por 10 kg"'));
    expect(linea, contains('"Frasco 100 mL; caja"'));
  });


  test('advertencias se conservan en Condiciones (vacías y no vacías)', () {
    final vacia = FilaDosis(
      id: 'v',
      origen: OrigenDosis.marca,
      especie: 'Perros',
      grupos: const ['Perros'],
      principioActivo: 'Fenbendazol',
      nombreComercial: 'MARCA',
      presentacion: '—',
      indicacion: 'Indicación',
      dosis: '1 mg/kg',
      via: 'Oral',
      intervalo: 'cada 24 h',
      duracion: '3 días',
      condiciones: '—',
      edadPeso: '—',
      fuente: 'LAB A',
      anio: '2026',
      estado: 'sin verificar',
      advertencias: const <String>[],
    );
    expect(vacia.columnas['Condiciones'], '—');
    expect(vacia.advertencias, isEmpty);

    final conAviso = FilaDosis(
      id: 'a',
      origen: OrigenDosis.marca,
      especie: 'Perros',
      grupos: const ['Perros'],
      principioActivo: 'Fenbendazol',
      nombreComercial: 'MARCA',
      presentacion: '—',
      indicacion: 'Indicación',
      dosis: '1 mg/kg',
      via: 'Oral',
      intervalo: 'cada 24 h',
      duracion: '3 días',
      condiciones: 'No en gestación',
      edadPeso: '—',
      fuente: 'LAB A',
      anio: '2026',
      estado: 'sin verificar',
      advertencias: const ['Dosis discrepante', 'referencia ambigua'],
    );
    final condiciones = conAviso.columnas['Condiciones']!;
    expect(condiciones, contains('No en gestación'));
    expect(condiciones, contains('Advertencias:'));
    expect(condiciones, contains('Dosis discrepante; referencia ambigua'));
    expect(conAviso.advertencias, ['Dosis discrepante', 'referencia ambigua']);
    expect(conAviso.warnings, ['Dosis discrepante', 'referencia ambigua']);

    final soloAviso = FilaDosis(
      id: 's',
      origen: OrigenDosis.marca,
      especie: 'Perros',
      grupos: const ['Perros'],
      principioActivo: 'Fenbendazol',
      nombreComercial: 'MARCA',
      presentacion: '—',
      indicacion: 'Indicación',
      dosis: '1 mg/kg',
      via: 'Oral',
      intervalo: 'cada 24 h',
      duracion: '3 días',
      condiciones: '—',
      edadPeso: '—',
      fuente: 'LAB A',
      anio: '2026',
      estado: 'sin verificar',
      warnings: const ['solo aviso'],
    );
    expect(soloAviso.columnas['Condiciones'], 'Advertencias: solo aviso');
  });

  test('CSV trata texto de fórmula como texto y conserva la fuente', () {
    final tabla = TablaDosis.desde(
      principios: FarmacologicoCatalog.parse(_farmacologico),
      marcas: ManufacturerPautaCatalog.parse(
        _marcas.replaceFirst('PANACUR 10%', '=1+1'),
      ).pautas,
    );
    expect(tabla.filas.last.nombreComercial, '=1+1');
    expect(tablaDosisCsv(tabla.filas), contains("'=1+1"));
  });
}
