import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bastelprojekt_app/main.dart';
import 'package:bastelprojekt_app/project_detail_page.dart';
import 'package:bastelprojekt_app/project_store.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('BastelApp starts', (WidgetTester tester) async {
    await tester.pumpWidget(BastelApp(store: ProjectStore(), cloudSync: CloudSyncService()));

    expect(find.byType(MaterialApp), findsOneWidget);
  });

  testWidgets('creates a new project via dialog and shows it in Projects',
      (WidgetTester tester) async {
    await tester.pumpWidget(BastelApp(store: ProjectStore(), cloudSync: CloudSyncService()));

    // Overview page: tap "Projekt anlegen"
    await tester.tap(find.text('Projekt anlegen'));
    await tester.pumpAndSettle();

    // Dialog: enter title and confirm
    await tester.enterText(find.byType(TextField), 'Testprojekt');
    await tester.tap(find.text('Erstellen'));
    await tester.pumpAndSettle();

    // Navigate to Projects page
    await tester.tap(find.text('Projekte').first);
    await tester.pumpAndSettle();

    // Project appears in the list
    expect(find.text('Testprojekt'), findsOneWidget);
  });

  testWidgets('delete confirmation removes a project',
      (WidgetTester tester) async {
    await tester.pumpWidget(BastelApp(store: ProjectStore(), cloudSync: CloudSyncService()));

    // Create a project
    await tester.tap(find.text('Projekt anlegen'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Zu löschendes Projekt');
    await tester.tap(find.text('Erstellen'));
    await tester.pumpAndSettle();

    // Navigate to Projects page
    await tester.tap(find.text('Projekte').first);
    await tester.pumpAndSettle();
    expect(find.text('Zu löschendes Projekt'), findsOneWidget);

    // Tap delete icon on the project card
    await tester.tap(find.byIcon(Icons.delete).first);
    await tester.pumpAndSettle();

    // Confirm deletion in dialog
    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();

    // Project is gone
    expect(find.text('Zu löschendes Projekt'), findsNothing);
  });

  testWidgets('delete confirmation cancel keeps the project',
      (WidgetTester tester) async {
    await tester.pumpWidget(BastelApp(store: ProjectStore(), cloudSync: CloudSyncService()));

    // Create a project
    await tester.tap(find.text('Projekt anlegen'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Bleibt stehen');
    await tester.tap(find.text('Erstellen'));
    await tester.pumpAndSettle();

    // Navigate to Projects page
    await tester.tap(find.text('Projekte').first);
    await tester.pumpAndSettle();
    expect(find.text('Bleibt stehen'), findsOneWidget);

    // Tap delete icon, then cancel
    await tester.tap(find.byIcon(Icons.delete).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();

    // Project is still there
    expect(find.text('Bleibt stehen'), findsOneWidget);
  });

  testWidgets('status toggle cycles project status label',
      (WidgetTester tester) async {
    await tester.pumpWidget(BastelApp(store: ProjectStore(), cloudSync: CloudSyncService()));

    // Create a project
    await tester.tap(find.text('Projekt anlegen'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Status Test');
    await tester.tap(find.text('Erstellen'));
    await tester.pumpAndSettle();

    // Navigate to Projects page
    await tester.tap(find.text('Projekte').first);
    await tester.pumpAndSettle();
    expect(find.text('Status Test'), findsOneWidget);

    // Initial status is "Geplant"
    expect(find.textContaining('Geplant'), findsWidgets);

    // Tap status toggle (refresh icon)
    await tester.tap(find.byIcon(Icons.refresh_rounded).first);
    await tester.pumpAndSettle();

    // Status should now be "In Arbeit"
    expect(find.textContaining('In Arbeit'), findsWidgets);
  });

  testWidgets('shopping list shows missing materials', (WidgetTester tester) async {
    final projects = [
      CraftProject(
        id: 'a', title: 'Hocker', status: ProjectStatus.planned, steps: [],
        materials: [
          ProjectMaterialUsage(materialId: 'wood', quantity: 3.0),
        ],
      ),
      CraftProject(
        id: 'b', title: 'Tisch', status: ProjectStatus.planned, steps: [],
        materials: [
          ProjectMaterialUsage(materialId: 'wood', quantity: 4.0),
        ],
      ),
    ];
    final materials = [
      CraftMaterial(
        id: 'wood', name: 'Eichenholz', quantity: 5.0, unit: 'm', location: 'Lager',
      ),
    ];

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('de'),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: ShoppingPage(projects: projects, materials: materials),
    ));

    // 7 m needed, 5 m on hand → 2 m missing
    expect(find.text('2 m fehlen'), findsOneWidget);
    expect(find.text('Eichenholz'), findsOneWidget);
  });

  testWidgets('shopping list shows nothing when stock covers needs',
      (WidgetTester tester) async {
    final projects = [
      CraftProject(
        id: 'a', title: 'Hocker', status: ProjectStatus.planned, steps: [],
        materials: [
          ProjectMaterialUsage(materialId: 'wood', quantity: 3.0),
        ],
      ),
    ];
    final materials = [
      CraftMaterial(
        id: 'wood', name: 'Eichenholz', quantity: 10.0, unit: 'm', location: 'Lager',
      ),
    ];

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('de'),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: ShoppingPage(projects: projects, materials: materials),
    ));

    expect(find.text('Alles da. Keine fehlenden Materialien.'), findsOneWidget);
  });

  testWidgets('shopping list treats unstocked material as fully missing',
      (WidgetTester tester) async {
    final projects = [
      CraftProject(
        id: 'a', title: 'Hocker', status: ProjectStatus.planned, steps: [],
        materials: [
          ProjectMaterialUsage(materialId: 'missing', quantity: 3.0),
        ],
      ),
    ];

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('de'),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: ShoppingPage(projects: projects, materials: []),
    ));

    expect(find.text('3  fehlen'), findsOneWidget);
  });

  testWidgets('delete a material from inventory', (WidgetTester tester) async {
    List<CraftMaterial> materials = [
      CraftMaterial(id: 'm1', name: 'Eichenholz', quantity: 5.0, unit: 'm', location: 'Lager'),
      CraftMaterial(id: 'm2', name: 'Schrauben', quantity: 10.0, unit: 'Stk.', location: 'Kiste A'),
    ];

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) {
            return InventoryPage(
              store: MaterialStore(),
              projects: [],
              materials: materials,
              onMaterialAdded: (_) {},
              onMaterialDeleted: (m) => setState(() => materials.removeWhere((mm) => mm.id == m.id)),
              onMaterialEdited: (m) => setState(() {
                final idx = materials.indexWhere((mm) => mm.id == m.id);
                if (idx >= 0) materials[idx] = m;
              }),
            );
          },
        ),
      ),
    ));

    expect(find.text('Eichenholz'), findsOneWidget);
    expect(find.text('Schrauben'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete).first);
    await tester.pumpAndSettle();

    expect(find.text('Eichenholz'), findsNothing);
    expect(find.text('Schrauben'), findsOneWidget);
  });

  testWidgets('edit a material in inventory', (WidgetTester tester) async {
    List<CraftMaterial> materials = [
      CraftMaterial(id: 'm1', name: 'Eichenholz', quantity: 5.0, unit: 'm', location: 'Lager'),
    ];

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) {
            return InventoryPage(
              store: MaterialStore(),
              projects: [],
              materials: materials,
              onMaterialAdded: (_) {},
              onMaterialDeleted: (m) => setState(() => materials.removeWhere((mm) => mm.id == m.id)),
              onMaterialEdited: (m) => setState(() {
                final idx = materials.indexWhere((mm) => mm.id == m.id);
                if (idx >= 0) materials[idx] = m;
              }),
            );
          },
        ),
      ),
    ));

    expect(find.text('Eichenholz'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.edit).first);
    await tester.pumpAndSettle();

    // Edit the optional brand field (starts empty)
    await tester.enterText(find.byType(TextField).last, 'braun');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();

    expect(find.textContaining('braun'), findsOneWidget);
    expect(find.text('Eichenholz'), findsOneWidget);
  });

  testWidgets('Wiederherstellungsschlüssel wird maskiert und auf Tippen sichtbar', (WidgetTester tester) async {
    final store = ProjectStore();
    await store.setRecoveryKey('ABCD-1234-EFGH-5678');

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: RecoveryKeyManager(store: store)),
    ));

    // Erst maskiert: nur die letzten vier Stellen sichtbar
    expect(find.textContaining('5678'), findsOneWidget);
    expect(find.text('ABCD-1234-EFGH-5678'), findsNothing);

    // Bei „Schlüssel anzeigen“ wird der Klartext angezeigt
    await tester.tap(find.text('Schlüssel anzeigen'));
    await tester.pumpAndSettle();
    expect(find.text('ABCD-1234-EFGH-5678'), findsOneWidget);
    expect(find.text('Schlüssel verbergen'), findsOneWidget);

    // Wieder verbergen maskiert den Schlüssel erneut
    await tester.tap(find.text('Schlüssel verbergen'));
    await tester.pumpAndSettle();
    expect(find.text('ABCD-1234-EFGH-5678'), findsNothing);
  });

  testWidgets('RecoveryKeyManager erlaubt Eingabe eines vorhandenen Schlüssels und schützt Neu-Generierung',
      (WidgetTester tester) async {
    final store = ProjectStore();

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: RecoveryKeyManager(store: store)),
    ));

    // Ohne Schlüssel kein QR-Code und Eingabe-Button sichtbar
    expect(find.text('QR-Code'), findsNothing);
    expect(find.text('Vorhandenen Schlüssel eingeben'), findsOneWidget);

    await tester.tap(find.text('Vorhandenen Schlüssel eingeben'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'RESTORE-KEY-9999');
    await tester.tap(find.text('Übernehmen'));
    await tester.pumpAndSettle();

    expect(store.getRecoveryKey(), 'RESTORE-KEY-9999');
    expect(find.text('QR-Code'), findsOneWidget);

    // Neu generieren fragt vorher nach Bestätigung; Abbrechen behält alten Schlüssel
    await tester.tap(find.text('Neu generieren'));
    await tester.pumpAndSettle();
    expect(find.text('Neuen Schlüssel generieren?'), findsOneWidget);
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();

    expect(store.getRecoveryKey(), 'RESTORE-KEY-9999');
  });

  testWidgets('ShoppingPage öffnet Bestätigungsdialog und meldet gekaufte Menge',
      (WidgetTester tester) async {
    double? confirmedQty;
    String? confirmedId;
    final projects = [
      CraftProject(
        id: 'p1',
        title: 'Regal',
        status: ProjectStatus.planned,
        steps: const [],
        materials: const [ProjectMaterialUsage(materialId: 'wood', quantity: 5)],
      ),
    ];
    final materials = [
      CraftMaterial(
        id: 'wood',
        name: 'Fichte',
        quantity: 2,
        unit: 'm',
        location: 'Lager',
      ),
    ];

    await tester.pumpWidget(MaterialApp(
      home: ShoppingPage(
        projects: projects,
        materials: materials,
        onConfirmPurchase: (item, qty) async {
          confirmedId = item.material.id;
          confirmedQty = qty;
        },
      ),
    ));

    await tester.tap(find.byIcon(Icons.check_circle));
    await tester.pumpAndSettle();

    expect(find.textContaining('Einkauf bestätigen: Fichte'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '4');
    await tester.tap(find.text('In Vorrat übernehmen'));
    await tester.pumpAndSettle();

    expect(confirmedId, 'wood');
    expect(confirmedQty, 4.0);
  });

  testWidgets('SettingsPage zeigt nur einen Benachrichtigungs-Schalter',
      (WidgetTester tester) async {
    final store = ProjectStore();
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('de'),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(body: SettingsPage(store: store)),
    ));

    expect(find.text('Erinnerungen & Benachrichtigungen'), findsOneWidget);
    expect(find.text('Benachrichtigungen'), findsNothing);
    expect(find.byType(SwitchListTile), findsNWidgets(2));
    expect(find.text('Backup exportieren'), findsOneWidget);
    expect(find.text('Backup importieren'), findsOneWidget);
  });

  testWidgets('ProjectsPage filtert nach Suche und Tag', (WidgetTester tester) async {
    final projects = [
      CraftProject(
        id: 'p1',
        title: 'Eichenhocker',
        status: ProjectStatus.planned,
        category: 'Holz',
        tags: const ['Wohnzimmer'],
        steps: const [],
      ),
      CraftProject(
        id: 'p2',
        title: 'Stofftasche',
        status: ProjectStatus.inWork,
        category: 'Nähen',
        tags: const ['Geschenk'],
        steps: const [],
      ),
    ];

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ProjectsPage(
          onAction: (_) {},
          projects: projects,
          onProjectDeleted: (_) async => false,
          onProjectStatusChanged: (_) {},
          onStepToggled: (_) {},
          materials: const [],
          onMaterialAssigned: (_) async {},
          store: ProjectStore(),
        ),
      ),
    ));

    expect(find.text('Eichenhocker'), findsOneWidget);
    expect(find.text('Stofftasche'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Tasche');
    await tester.pumpAndSettle();
    expect(find.text('Eichenhocker'), findsNothing);
    expect(find.text('Stofftasche'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();
    // Hashtags sind standardmäßig eingeklappt und erscheinen per # Tags-Chip / Hover
    await tester.tap(find.text('# Tags (2)'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, '#Wohnzimmer'));
    await tester.pumpAndSettle();
    expect(find.text('Eichenhocker'), findsOneWidget);
    expect(find.text('Stofftasche'), findsNothing);
  });

  testWidgets('TemplatePage erstellt Vorlage mit Arbeitsschritt',
      (WidgetTester tester) async {
    ProjectTemplate? created;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('de'),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        body: TemplatePage(
          store: TemplateStore(),
          templates: const [],
          materials: const [],
          onTemplateAdded: (t) => created = t,
          onTemplateEdited: (_) {},
          onTemplateDeleted: (_) {},
          onProjectFromTemplate: (_) {},
        ),
      ),
    ));

    await tester.tap(find.text('Vorlage anlegen'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Vogelhaus');
    await tester.enterText(find.byType(TextField).last, 'Holz zusägen');
    await tester.tap(find.byIcon(Icons.add_circle_outline).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Erstellen'));
    await tester.pumpAndSettle();

    expect(created, isNotNull);
    expect(created!.name, 'Vogelhaus');
    expect(created!.steps.single.title, 'Holz zusägen');
  });

  testWidgets('RecoveryKeyManager ruft Re-Encryption-Callback beim Neu-Generieren auf',
      (WidgetTester tester) async {
    final store = ProjectStore();
    await store.setRecoveryKey('OLD-KEY-1234');
    String? reencryptedWith;

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('de'),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        body: RecoveryKeyManager(
          store: store,
          onReencryptWithNewKey: (newKey) async {
            reencryptedWith = newKey;
            await store.setRecoveryKey(newKey);
          },
        ),
      ),
    ));

    await tester.tap(find.text('Neu generieren'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Neu generieren').last);
    await tester.pumpAndSettle();

    expect(reencryptedWith, isNotNull);
    expect(reencryptedWith, isNot('OLD-KEY-1234'));
    expect(store.getRecoveryKey(), reencryptedWith);
  });

  testWidgets('ProjectsPage übersetzt Status-Labels auf Englisch',
      (WidgetTester tester) async {
    final projects = [
      CraftProject(
        id: 'en-1',
        title: 'Lamp',
        status: ProjectStatus.inWork,
        steps: const [],
      ),
    ];

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        body: ProjectsPage(
          onAction: (_) {},
          projects: projects,
          onProjectDeleted: (_) async => false,
          onProjectStatusChanged: (_) {},
          onStepToggled: (_) {},
          materials: const [],
          onMaterialAssigned: (_) async {},
          store: ProjectStore(),
        ),
      ),
    ));

    expect(find.text('Projects'), findsOneWidget);
    expect(find.textContaining('In progress'), findsWidgets);
    expect(find.textContaining('0 steps'), findsOneWidget);
  });

  testWidgets('ProjectDetailPage zeigt Tabs, Scrollbar, Notizen, Anmerkungen und Timeline',
      (WidgetTester tester) async {
    final store = ProjectStore();
    var project = CraftProject(
      id: 'det-1',
      title: 'Werkbankregal',
      status: ProjectStatus.inWork,
      category: 'Holz',
      tags: const ['Werkstatt'],
      steps: const [ProjectStep(title: 'Zusägen')],
      updatedAt: DateTime(2026, 12, 28, 11, 0),
    );

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('de'),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: ProjectDetailPage(
        initialProject: project,
        store: store,
        materials: const [],
        onProjectChanged: (updated) async {
          project = updated;
        },
      ),
    ));
    await tester.pumpAndSettle();

    // Scrollbar & alle 4 Tabs vorhanden
    expect(find.byType(Scrollbar), findsWidgets);
    expect(find.textContaining('Übersicht'), findsOneWidget);
    expect(find.textContaining('Notizen'), findsWidgets);
    expect(find.textContaining('Anmerkungen'), findsWidgets);
    expect(find.textContaining('Timeline'), findsOneWidget);

    // Tab Notizen: Notiz anlegen
    await tester.tap(find.text('Notizen (0)'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '20mm Birke nehmen');
    await tester.tap(find.text('Notiz speichern'));
    await tester.pumpAndSettle();
    expect(find.text('20mm Birke nehmen'), findsOneWidget);
    expect(find.text('Notizen (1)'), findsOneWidget);

    // Tab Anmerkungen: Anmerkung anlegen
    await tester.tap(find.text('Anmerkungen (0)'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Kanten anfasen');
    await tester.tap(find.text('Anmerkung hinzufügen'));
    await tester.pumpAndSettle();
    expect(find.text('Kanten anfasen'), findsOneWidget);
    expect(find.text('Anmerkungen (1)'), findsOneWidget);

    // Tab Timeline: Beide Einträge chronologisch sichtbar
    await tester.tap(find.text('Timeline (2)'));
    await tester.pumpAndSettle();
    expect(find.text('20mm Birke nehmen'), findsOneWidget);
    expect(find.text('Kanten anfasen'), findsOneWidget);
  });

  testWidgets('SettingsPage erlaubt Wechsel der Farbpalette',
      (WidgetTester tester) async {
    final store = ProjectStore();

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('de'),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(body: SettingsPage(store: store)),
    ));

    expect(find.text('Farbpalette'), findsOneWidget);
    expect(find.text('Terrakotta'), findsOneWidget);

    await tester.tap(find.text('Terrakotta'));
    await tester.pumpAndSettle();

    expect(store.palette.name, 'Terrakotta');
    expect(store.palette.primaryValue, AppPalette.terrakotta.primaryValue);

    await tester.tap(find.text('Standard'));
    await tester.pumpAndSettle();
    expect(store.palette.name, 'Werkstatt');
  });

  testWidgets('GitHub-Import-Dialog liest README-Teileliste ein und importiert Projekt',
      (WidgetTester tester) async {
    await tester.pumpWidget(BastelApp(
      store: ProjectStore(),
      cloudSync: CloudSyncService(),
    ));

    await tester.tap(find.text('Aus GitHub'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Oder README / Teileliste direkt einfügen'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField).last,
      '# Mini Lampe\n\n## BOM\n- 2x LED Ring\n\n## Steps\n- [ ] Löten',
    );
    await tester.tap(find.text('Auslesen'));
    await tester.pumpAndSettle();

    expect(find.text('LED Ring'), findsOneWidget);
    expect(find.text('Löten'), findsOneWidget);

    await tester.tap(find.text('Projekt importieren'));
    await tester.pumpAndSettle();

    expect(find.text('Mini Lampe'), findsOneWidget);
  });

  testWidgets('SettingsPage übersetzt auf Englisch und bietet Konto-Löschung',
      (WidgetTester tester) async {
    var deleted = false;
    final store = ProjectStore();

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        body: SettingsPage(
          store: store,
          onDeleteAccount: () async {
            deleted = true;
          },
        ),
      ),
    ));

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('Delete account & all data'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Delete'), 200);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Delete account & all data?'), findsOneWidget);
    await tester.tap(find.text('Delete permanently'));
    await tester.pumpAndSettle();

    expect(deleted, isTrue);
  });

  testWidgets('OverviewPage erlaubt Umbenennen von Werkbank per Antippen',
      (WidgetTester tester) async {
    final store = ProjectStore();
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('de'),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        body: OverviewPage(
          store: store,
          projects: const [],
          materials: const [],
          onAction: (_) {},
          onOpenProjects: () {},
          onMaterialAssigned: (_) async {},
        ),
      ),
    ));

    expect(find.text('Deine Werkbank'), findsOneWidget);
    await tester.tap(find.text('Deine Werkbank'));
    await tester.pumpAndSettle();

    expect(find.text('Bereich umbenennen'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Mein Schreibtisch');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();

    expect(find.text('Mein Schreibtisch'), findsOneWidget);
    expect(store.customization.workbenchTitle, equals('Mein Schreibtisch'));
  });

  testWidgets('ProjectDetailPage öffnet Projekt-Code-Teilen-Dialog im Dark Mode',
      (WidgetTester tester) async {
    final store = ProjectStore();
    final project = CraftProject(
      id: 'p-share-ui',
      title: 'Werkbank-Leuchte',
      status: ProjectStatus.inWork,
      steps: [const ProjectStep(title: 'Holz zuschneiden')],
    );

    await tester.pumpWidget(MaterialApp(
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData.dark(useMaterial3: true),
      locale: const Locale('de'),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: ProjectDetailPage(
        initialProject: project,
        store: store,
        materials: const [],
        onProjectChanged: (_) async {},
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Zähler erhöhen'), findsOneWidget);
    expect(find.byTooltip('Mit Projekt-Code teilen'), findsOneWidget);

    await tester.tap(find.byTooltip('Mit Projekt-Code teilen'));
    await tester.pumpAndSettle();

    expect(find.text('Projekt mit Code teilen'), findsOneWidget);
    final code = store.customization.projectShareCodes['p-share-ui'] ?? '';
    expect(code.length, equals(19)); // XXXX-XXXX-XXXX-XXXX
    expect(find.textContaining('BASTELBUCH_SHARE_V1:'), findsOneWidget);
  });

  testWidgets('Stitch Neo-Tactile Brand Header, Hero und Werkzeuge rendern',
      (WidgetTester tester) async {
    final store = ProjectStore();
    await tester.pumpWidget(BastelApp(
      store: store,
      cloudSync: CloudSyncService(),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Bastelbuch'), findsOneWidget);
    expect(find.text('Aktiv heute'), findsOneWidget);
    expect(find.text('GESAMT'), findsOneWidget);
    expect(find.text('Werkstücke'), findsOneWidget);
    expect(find.text('Fertig'), findsOneWidget);
    expect(find.text('Im Lager'), findsOneWidget);
    expect(find.text('Projekt anlegen'), findsOneWidget);
    expect(find.text('Aus GitHub'), findsOneWidget);
    expect(find.text('Material hinzufügen'), findsOneWidget);
  });

  testWidgets('ProjectDetailPage rendert Stoppuhr, Zähler und erledigten Schritt',
      (WidgetTester tester) async {
    final store = ProjectStore();
    final project = CraftProject(
      id: 'p-stitch-detail',
      title: 'Hocker',
      status: ProjectStatus.inWork,
      steps: const [
        ProjectStep(title: 'Beine schleifen', isDone: true),
        ProjectStep(title: 'Ölen', isDone: false),
      ],
    );

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('de'),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: ProjectDetailPage(
        initialProject: project,
        store: store,
        materials: const [],
        onProjectChanged: (_) async {},
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Session-Timer'), findsOneWidget);
    expect(find.text('Zähler'), findsOneWidget);
    expect(find.text('Beine schleifen'), findsOneWidget);
    expect(find.text('Ölen'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
  });

  testWidgets('ProjectsPage passt ohne Overflow auf schmale Handys (360px)',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final projects = [
      CraftProject(
        id: 'mob-1',
        title: 'Schlüsselbrett',
        status: ProjectStatus.inWork,
        category: 'Holz',
        tags: const ['Flur', 'Eiche'],
        steps: const [ProjectStep(title: 'Schleifen', isDone: true)],
        counterValue: 3,
      ),
    ];

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('de'),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        body: ProjectsPage(
          onAction: (_) {},
          projects: projects,
          onProjectDeleted: (_) async => false,
          onProjectStatusChanged: (_) {},
          onStepToggled: (_) {},
          materials: const [],
          onMaterialAssigned: (_) async {},
          store: ProjectStore(),
          onSyncNow: () {},
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Projekte'), findsOneWidget);
    expect(find.text('Code-Import'), findsOneWidget);
    expect(find.text('GitHub Import'), findsOneWidget);
    expect(find.text('Schlüsselbrett'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ProjectsPage bietet Duplizieren und Als Vorlage speichern',
      (WidgetTester tester) async {
    CraftProject? duplicated;
    CraftProject? templated;
    final project = CraftProject(
      id: 'dup-1',
      title: 'Tischlampe',
      status: ProjectStatus.inWork,
      steps: const [ProjectStep(title: 'Kabel ziehen', isDone: true)],
    );

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('de'),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        body: ProjectsPage(
          onAction: (_) {},
          projects: [project],
          onProjectDeleted: (_) async => false,
          onProjectStatusChanged: (_) {},
          onStepToggled: (_) {},
          materials: const [],
          onMaterialAssigned: (_) async {},
          store: ProjectStore(),
          onProjectDuplicated: (p) => duplicated = p,
          onSaveAsTemplate: (p) => templated = p,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Mehr Aktionen').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Projekt duplizieren'));
    await tester.pumpAndSettle();
    expect(duplicated?.id, equals('dup-1'));

    await tester.tap(find.byTooltip('Mehr Aktionen').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Als Vorlage speichern'));
    await tester.pumpAndSettle();
    expect(templated?.id, equals('dup-1'));
  });

  testWidgets('OverviewPage zeigt Werkbank-Statistik bei vorhandenen Projekten',
      (WidgetTester tester) async {
    final store = ProjectStore();
    final projects = [
      CraftProject(
        id: 'st-1',
        title: 'Regal',
        status: ProjectStatus.inWork,
        cost: 24.5,
        timeSpentHours: 3.5,
        steps: const [
          ProjectStep(title: 'Sägen', isDone: true),
          ProjectStep(title: 'Lackieren', isDone: false),
        ],
      ),
    ];

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('de'),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        body: OverviewPage(
          store: store,
          projects: projects,
          materials: const [],
          onAction: (_) {},
          onOpenProjects: () {},
          onMaterialAssigned: (_) async {},
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Werkbank-Statistik'), findsOneWidget);
    expect(find.text('1 / 2 Schritte erledigt'), findsOneWidget);
    expect(find.text('3.5 Std. · 24.50 € gesamt'), findsOneWidget);
  });
}
