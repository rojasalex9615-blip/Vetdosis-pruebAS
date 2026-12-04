import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/domain/pauta_farmacologica.dart';
import 'package:vetdosis_pro/modules/doses/domain/quantity.dart';
import 'package:vetdosis_pro/modules/doses/presentation/rapid_documented_dose_screen.dart';

void main() {
  testWidgets(
    'quick lookup uses the selected published pauta and shows its cautions',
    (tester) async {
      final catalog = FarmacologicoCatalog(
        version: 'test',
        principios: [
          const PrincipioActivo(
            id: 'drug',
            nombre: 'Fármaco prueba',
            sinonimos: null,
            grupo: null,
            grupoFuente: null,
          ),
        ],
        pautas: [
          PautaFarmacologica(
            id: 'pauta',
            idFarmaco: 'drug',
            especie: 'Perro',
            especies: const ['Perro'],
            indicacion: 'Uso documentado',
            dosisMin: Quantity.parse('2'),
            dosisMax: null,
            baseCalculo: 'masa',
            dosisOriginal: '2 mg/kg',
            unidadOriginal: 'mg/kg',
            via: 'IV',
            intervalo: 'Cada 12 horas',
            duracion: null,
            contraindicaciones: 'Precaución documentada',
            autor: 'Autor',
            titulo: 'Libro',
            edicion: '1',
            anio: 2020,
            pagina: '15',
            seccion: null,
            estado: null,
            motivo: null,
            grupo: null,
          ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: RapidDocumentedDoseScreen(catalog: catalog)),
        ),
      );
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perro').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Fármaco');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fármaco prueba'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(RadioListTile<String>));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '5');
      await tester.pumpAndSettle();
      expect(find.text('10 mg'), findsOneWidget);
      expect(find.text('Advertencias: Precaución documentada'), findsOneWidget);
      expect(find.textContaining('Autor · Libro'), findsWidgets);
    },
  );
}
