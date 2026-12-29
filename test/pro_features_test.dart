import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bastelprojekt_app/pro_features.dart';
import 'package:bastelprojekt_app/project_store.dart';

void main() {
  test('CutListCalculator packs parts into minimal sheets and flags oversized', () {
    final res = CutListCalculator.pack(
      sheetWidthMm: 1000,
      sheetHeightMm: 500,
      kerfMm: 3,
      parts: const [
        CutPart(name: 'A', widthMm: 450, heightMm: 450, quantity: 2),
        CutPart(name: 'Riesenteil', widthMm: 2000, heightMm: 1200, quantity: 1),
      ],
    );

    expect(res.sheetCount, equals(1));
    expect(res.placed.length, equals(2));
    expect(res.unplaced.length, equals(1));
    expect(res.unplaced.first.name, equals('Riesenteil'));
    expect(res.usedAreaRatio, greaterThan(0.7));
  });

  test('SmartNoteParser extracts materials, prices, done and open steps', () {
    final parsed = SmartNoteParser.parse('''
Kanten sind geschliffen
Noch 2 Dosen Lack 14,90€
[x] Grundierung auftragen
[ ] Griffe anschrauben
Notiz zum Holz
''');

    expect(parsed.doneSteps, contains('Kanten sind geschliffen'));
    expect(parsed.doneSteps, contains('Grundierung auftragen'));
    expect(parsed.openSteps, contains('Griffe anschrauben'));
    expect(parsed.materials.length, equals(1));
    expect(parsed.materials.first.quantity, equals(2));
    expect(parsed.materials.first.unitPrice, equals(14.9));
    expect(parsed.notes, contains('Notiz zum Holz'));
  });

  test('lowStockMaterials and groupMaterialsByLocation work accurately', () {
    final mats = [
      CraftMaterial(
        id: 'm1',
        name: 'Schrauben',
        quantity: 2,
        minimumStock: 10,
        unit: 'Stk.',
        location: 'Box B',
      ),
      CraftMaterial(
        id: 'm2',
        name: 'Leim',
        quantity: 5,
        minimumStock: 2,
        unit: 'Stk.',
        location: 'Box A',
      ),
    ];

    expect(lowStockMaterials(mats).map((m) => m.id), equals(['m1']));
    final grouped = groupMaterialsByLocation(mats);
    expect(grouped.keys.toList(), equals(['Box A', 'Box B']));
  });

  test('BuildReportExporter creates valid escaped HTML build report', () {
    final project = CraftProject(
      id: 'rep-1',
      title: 'Lampen <Test>',
      status: ProjectStatus.inWork,
      category: 'Elektronik',
      cost: 19.5,
      timeSpentHours: 2.0,
      steps: const [ProjectStep(title: 'Löten', isDone: true)],
      materials: const [ProjectMaterialUsage(materialId: 'm1', quantity: 2)],
    );
    final html = BuildReportExporter.buildHtmlReport(
      project: project,
      materials: [
        CraftMaterial(
          id: 'm1',
          name: 'LED Strip',
          quantity: 5,
          unit: 'm',
          location: 'Regal',
          unitPrice: 4.5,
        ),
      ],
      notes: [
        ProjectNote(
          id: 'n1',
          projectId: 'rep-1',
          content: 'Alles passt!',
          createdAt: DateTime(2026, 12, 29),
        ),
      ],
    );

    expect(html, contains('Lampen &lt;Test&gt;'));
    expect(html, contains('LED Strip'));
    expect(html, contains('9.00 €'));
    expect(html, contains('Alles passt!'));
    expect(html, contains('100%'));
  });

  testWidgets('ProWorkbenchBanner and CutListCalculatorDialog render cleanly',
      (WidgetTester tester) async {
    var cutOpened = false;
    var counterTapped = false;
    final active = CraftProject(
      id: 'act-1',
      title: 'Werkstattwagen',
      status: ProjectStatus.inWork,
      whereILeftOff: 'Rollen montieren',
      counterValue: 4,
      steps: const [],
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ProWorkbenchBanner(
          activeProject: active,
          lowStockCount: 2,
          onIncrementCounter: () => counterTapped = true,
          onOpenActiveProject: () {},
          onOpenCutList: () => cutOpened = true,
          onOpenQrLabels: () {},
          onOpenSmartCapture: () {},
        ),
      ),
    ));

    expect(find.text('Werkstattwagen'), findsOneWidget);
    expect(find.text('2× Nachbestellen!'), findsOneWidget);

    await tester.tap(find.text('4'));
    expect(counterTapped, isTrue);

    await tester.tap(find.text('Schnittlisten-Rechner'));
    expect(cutOpened, isTrue);
  });

  testWidgets('StorageQrLabelsDialog renders location QR cards',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StorageQrLabelsDialog(
          materials: [
            CraftMaterial(
              id: 'm1',
              name: 'Eichenleisten',
              quantity: 4,
              unit: 'Stk.',
              location: 'Regal 3',
            ),
          ],
        ),
      ),
    ));

    expect(find.text('Regal 3'), findsOneWidget);
    expect(find.textContaining('Eichenleisten'), findsOneWidget);
  });
}
