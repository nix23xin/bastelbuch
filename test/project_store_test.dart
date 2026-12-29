import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bastelprojekt_app/project_store.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('loads an empty list when no projects are stored', () async {
    expect(await ProjectStore().loadProjects(), isEmpty);
  });

  test('round-trips project status and completed steps', () async {
    final project = CraftProject(
      id: 'one',
      title: 'Hocker',
      status: ProjectStatus.paused,
      steps: [
        const ProjectStep(title: 'Sägen', isDone: true),
        const ProjectStep(title: 'Schleifen'),
      ],
    );
    final store = ProjectStore();

    await store.saveProjects([project]);
    final loaded = (await store.loadProjects()).single;

    expect(loaded.id, 'one');
    expect(loaded.title, 'Hocker');
    expect(loaded.status, ProjectStatus.paused);
    expect(loaded.steps.map((step) => (step.title, step.isDone)), [
      ('Sägen', true),
      ('Schleifen', false),
    ]);
  });

  test('reports zero progress when a project has no steps', () {
    final project = CraftProject(
      id: 'empty',
      title: 'Leeres Projekt',
      status: ProjectStatus.planned,
      steps: const [],
    );

    expect(project.progress, 0);
  });

  test('surfaces invalid stored JSON without replacing it', () async {
    const invalid = '{not json';
    SharedPreferences.setMockInitialValues({'projects_v1': invalid});
    final store = ProjectStore();

    await expectLater(store.loadProjects(), throwsFormatException);
    expect(
      (await SharedPreferences.getInstance()).getString('projects_v1'),
      invalid,
    );
  });

  test('encrypts stored data when recovery key is set', () async {
    final project = CraftProject(
      id: 'enc-one',
      title: 'Geheimnisvoll',
      status: ProjectStatus.planned,
      steps: [],
    );
    final store = ProjectStore(recoveryKey: 'mein-geheimer-schluessel');

    await store.saveProjects([project]);
    final raw = (await SharedPreferences.getInstance())
        .getString('projects_v1');

    expect(raw, isNotNull);
    expect(raw!.startsWith('ENC2:'), isTrue);
    expect(raw, isNot(contains('Geheimnisvoll')));
  });

  test('round-trips encrypted project with recovery key', () async {
    final project = CraftProject(
      id: 'enc-two',
      title: 'Verschlüsseltes Projekt',
      status: ProjectStatus.inWork,
      steps: [
        const ProjectStep(title: 'Planen', isDone: true),
        const ProjectStep(title: 'Bauen'),
      ],
    );
    final store = ProjectStore(recoveryKey: 'mein-geheimer-schluessel');

    await store.saveProjects([project]);
    final loaded = (await store.loadProjects()).single;

    expect(loaded.id, 'enc-two');
    expect(loaded.title, 'Verschlüsseltes Projekt');
    expect(loaded.status, ProjectStatus.inWork);
    expect(loaded.steps.map((step) => (step.title, step.isDone)), [
      ('Planen', true),
      ('Bauen', false),
    ]);
  });

  test('fails to decrypt encrypted data with wrong recovery key', () async {
    final project = CraftProject(
      id: 'enc-three',
      title: 'Falscher Schlüssel',
      status: ProjectStatus.planned,
      steps: [],
    );
    final store = ProjectStore(recoveryKey: 'richtiger-schluessel');

    await store.saveProjects([project]);

    final wrongStore = ProjectStore(recoveryKey: 'falscher-schluessel');
    await expectLater(wrongStore.loadProjects(), throwsArgumentError);
  });

  test('MaterialStore loads empty list when no materials stored', () async {
    expect(await MaterialStore().loadMaterials(), isEmpty);
  });

  test('MaterialStore round-trips materials', () async {
    final material = CraftMaterial(
      id: 'mat-one',
      name: 'Eichenholz, 20 mm',
      quantity: 2.4,
      unit: 'm',
      location: 'Werkstatt · Regal 2',
      color: 'braun',
      size: '20 mm',
      brand: 'Holzhandel Müller',
    );
    final store = MaterialStore();

    await store.saveMaterials([material]);
    final loaded = (await store.loadMaterials()).single;

    expect(loaded.id, 'mat-one');
    expect(loaded.name, 'Eichenholz, 20 mm');
    expect(loaded.quantity, 2.4);
    expect(loaded.unit, 'm');
    expect(loaded.location, 'Werkstatt · Regal 2');
    expect(loaded.color, 'braun');
    expect(loaded.size, '20 mm');
    expect(loaded.brand, 'Holzhandel Müller');
  });

  test('MaterialStore encrypts stored data with recovery key', () async {
    final material = CraftMaterial(
      id: 'mat-enc',
      name: 'Geheimes Holz',
      quantity: 1.0,
      unit: 'Stk.',
      location: 'Tresor',
    );
    final store = MaterialStore(recoveryKey: 'material-key');

    await store.saveMaterials([material]);
    final raw = (await SharedPreferences.getInstance())
        .getString('materials_v1');

    expect(raw, isNotNull);
    expect(raw!.startsWith('ENC2:'), isTrue);
    expect(raw, isNot(contains('Geheimes Holz')));
  });

  test('MaterialStore round-trips encrypted materials', () async {
    final material = CraftMaterial(
      id: 'mat-enc-two',
      name: 'Verschlüsseltes Material',
      quantity: 5.0,
      unit: 'kg',
      location: 'Lager A',
    );
    final store = MaterialStore(recoveryKey: 'material-key');

    await store.saveMaterials([material]);
    final loaded = (await store.loadMaterials()).single;

    expect(loaded.id, 'mat-enc-two');
    expect(loaded.name, 'Verschlüsseltes Material');
    expect(loaded.quantity, 5.0);
    expect(loaded.unit, 'kg');
    expect(loaded.location, 'Lager A');
  });

  test('MaterialStore deducts materials on usage', () async {
    final material = CraftMaterial(
      id: 'mat-deduct',
      name: 'Eichenholz',
      quantity: 10.0,
      unit: 'm',
      location: 'Werkstatt',
    );
    final store = MaterialStore();

    await store.saveMaterials([material]);
    await store.deductMaterials([
      ProjectMaterialUsage(materialId: 'mat-deduct', quantity: 2.5),
    ]);

    final loaded = (await store.loadMaterials()).single;
    expect(loaded.quantity, 7.5);
  });

  test('MaterialStore clamps material quantity at zero', () async {
    final material = CraftMaterial(
      id: 'mat-clamp',
      name: 'Schrauben',
      quantity: 1.0,
      unit: 'Stk.',
      location: 'Kiste A',
    );
    final store = MaterialStore();

    await store.saveMaterials([material]);
    await store.deductMaterials([
      ProjectMaterialUsage(materialId: 'mat-clamp', quantity: 5.0),
    ]);

    final loaded = (await store.loadMaterials()).single;
    expect(loaded.quantity, 0);
  });

  test('MaterialStore ignores unknown material IDs on deduction', () async {
    final material = CraftMaterial(
      id: 'mat-unknown',
      name: 'Holz',
      quantity: 5.0,
      unit: 'm',
      location: 'Lager',
    );
    final store = MaterialStore();

    await store.saveMaterials([material]);
    await store.deductMaterials([
      ProjectMaterialUsage(materialId: 'nonexistent', quantity: 2.0),
    ]);

    final loaded = (await store.loadMaterials()).single;
    expect(loaded.quantity, 5.0);
  });

  test('MaterialStore shoppingList bundles missing materials across projects', () {
    final wood = CraftMaterial(
      id: 'wood', name: 'Eichenholz', quantity: 5.0, unit: 'm', location: 'Lager',
    );
    final screws = CraftMaterial(
      id: 'screws', name: 'Schrauben', quantity: 2.0, unit: 'Stk.', location: 'Kiste',
    );
    final store = MaterialStore();

    final projectA = CraftProject(
      id: 'a', title: 'Hocker', status: ProjectStatus.planned, steps: [],
      materials: [
        ProjectMaterialUsage(materialId: 'wood', quantity: 3.0),
        ProjectMaterialUsage(materialId: 'screws', quantity: 1.0),
      ],
    );
    final projectB = CraftProject(
      id: 'b', title: 'Tisch', status: ProjectStatus.planned, steps: [],
      materials: [
        ProjectMaterialUsage(materialId: 'wood', quantity: 4.0),
      ],
    );

    final list = store.shoppingList(
      projects: [projectA, projectB],
      materials: [wood, screws],
    );

    expect(list.length, 1);
    final woodItem = list.single;
    expect(woodItem.material.id, 'wood');
    expect(woodItem.needed, 7.0);
    expect(woodItem.onHand, 5.0);
    expect(woodItem.missing, 2.0);
  });

  test('MaterialStore shoppingList omits materials with enough stock', () {
    final wood = CraftMaterial(
      id: 'wood', name: 'Eichenholz', quantity: 10.0, unit: 'm', location: 'Lager',
    );
    final store = MaterialStore();

    final project = CraftProject(
      id: 'a', title: 'Hocker', status: ProjectStatus.planned, steps: [],
      materials: [ProjectMaterialUsage(materialId: 'wood', quantity: 3.0)],
    );

    final list = store.shoppingList(
      projects: [project],
      materials: [wood],
    );

    expect(list, isEmpty);
  });

  test('MaterialStore shoppingList treats unstocked material as fully missing', () {
    final store = MaterialStore();

    final project = CraftProject(
      id: 'a', title: 'Hocker', status: ProjectStatus.planned, steps: [],
      materials: [ProjectMaterialUsage(materialId: 'missing', quantity: 3.0)],
    );

    final list = store.shoppingList(
      projects: [project],
      materials: [],
    );

    expect(list.length, 1);
    expect(list.single.missing, 3.0);
    expect(list.single.onHand, 0);
  });

  // ── CloudSyncService ohne konfigurierte Keys ──────────────────────

  test('CloudSyncService is not configured without Supabase keys', () {
    final sync = CloudSyncService();
    expect(sync.isConfigured, isFalse);
  });

  test('CloudSyncService download returns null when not configured', () async {
    final sync = CloudSyncService();
    expect(await sync.downloadProjects(), isNull);
    expect(await sync.downloadMaterials(), isNull);
    expect(await sync.downloadTemplates(), isNull);
  });

  // ── Projekt-Konfliktlösung (letzter-schreibt-gewinnt) ─────────────

  test('mergeProjects keeps local-only projects', () {
    final store = ProjectStore();
    final local = [
      CraftProject(
        id: 'local-only', title: 'Lokal', status: ProjectStatus.planned, steps: [],
        updatedAt: DateTime(2026, 1, 1),
      ),
    ];
    final cloud = <CraftProject>[];

    final merged = store.mergeProjects(local, cloud);

    expect(merged.length, 1);
    expect(merged.single.id, 'local-only');
  });

  test('mergeProjects keeps cloud-only projects', () {
    final store = ProjectStore();
    final local = <CraftProject>[];
    final cloud = [
      CraftProject(
        id: 'cloud-only', title: 'Cloud', status: ProjectStatus.planned, steps: [],
        updatedAt: DateTime(2026, 1, 1),
      ),
    ];

    final merged = store.mergeProjects(local, cloud);

    expect(merged.length, 1);
    expect(merged.single.id, 'cloud-only');
  });

  test('mergeProjects picks newer updatedAt on conflict', () {
    final store = ProjectStore();
    final local = [
      CraftProject(
        id: 'conflict', title: 'Lokal', status: ProjectStatus.planned, steps: [],
        updatedAt: DateTime(2026, 1, 1),
      ),
    ];
    final cloud = [
      CraftProject(
        id: 'conflict', title: 'Cloud', status: ProjectStatus.inWork, steps: [],
        updatedAt: DateTime(2026, 6, 1),
      ),
    ];

    final merged = store.mergeProjects(local, cloud);

    expect(merged.length, 1);
    expect(merged.single.title, 'Cloud');
    expect(merged.single.status, ProjectStatus.inWork);
  });

  test('mergeProjects picks local when local is newer', () {
    final store = ProjectStore();
    final local = [
      CraftProject(
        id: 'conflict', title: 'Lokal', status: ProjectStatus.inWork, steps: [],
        updatedAt: DateTime(2026, 6, 1),
      ),
    ];
    final cloud = [
      CraftProject(
        id: 'conflict', title: 'Cloud', status: ProjectStatus.planned, steps: [],
        updatedAt: DateTime(2026, 1, 1),
      ),
    ];

    final merged = store.mergeProjects(local, cloud);

    expect(merged.length, 1);
    expect(merged.single.title, 'Lokal');
    expect(merged.single.status, ProjectStatus.inWork);
  });

  test('mergeProjects picks cloud on tie (equal updatedAt)', () {
    final store = ProjectStore();
    final local = [
      CraftProject(
        id: 'conflict', title: 'Lokal', status: ProjectStatus.planned, steps: [],
        updatedAt: DateTime(2026, 1, 1),
      ),
    ];
    final cloud = [
      CraftProject(
        id: 'conflict', title: 'Cloud', status: ProjectStatus.inWork, steps: [],
        updatedAt: DateTime(2026, 1, 1),
      ),
    ];

    final merged = store.mergeProjects(local, cloud);

    // Gleiche updatedAt → Cloud gewinnt (Quelle der Wahrheit bei Sync)
    expect(merged.length, 1);
    expect(merged.single.title, 'Cloud');
    expect(merged.single.status, ProjectStatus.inWork);
  });

  // ── ProjectStore mit Cloud-Sync (nicht konfiguriert) ──────────────

  test('ProjectStore loadProjects falls back to local when cloud not configured', () async {
    final project = CraftProject(
      id: 'local-proj', title: 'Lokales Projekt', status: ProjectStatus.planned, steps: [],
    );
    final store = ProjectStore(cloudSync: CloudSyncService());

    await store.saveProjects([project]);
    final loaded = (await store.loadProjects());

    expect(loaded.length, 1);
    expect(loaded.single.id, 'local-proj');
    expect(loaded.single.title, 'Lokales Projekt');
  });

  // ── Supabase Auth (Magic Link) ohne konfigurierte Keys ────────────

  test('CloudSyncService signInWithMagicLink returns false when not configured', () async {
    final sync = CloudSyncService();
    expect(await sync.signInWithMagicLink('test@example.com'), isFalse);
  });

  test('CloudSyncService currentUser is null when not configured', () {
    final sync = CloudSyncService();
    expect(sync.currentUser, isNull);
  });

  test('CloudSyncService currentUserId is null when not configured', () {
    final sync = CloudSyncService();
    expect(sync.currentUserId, isNull);
  });

  test('CloudSyncService signOut does not throw when not configured', () async {
    final sync = CloudSyncService();
    await expectLater(sync.signOut(), completes);
  });

  // ── Berechtigungen ohne konfigurierte Keys ────────────────────────

  test('CloudSyncService grantProjectPermission does not throw when not configured', () async {
    final sync = CloudSyncService();
    await expectLater(
      sync.grantProjectPermission('proj-1', 'user-1', 'edit'),
      completes,
    );
  });

  test('CloudSyncService revokeProjectPermission does not throw when not configured', () async {
    final sync = CloudSyncService();
    await expectLater(
      sync.revokeProjectPermission('proj-1', 'user-1'),
      completes,
    );
  });

  test('CloudSyncService listProjectPermissions returns empty when not configured', () async {
    final sync = CloudSyncService();
    expect(await sync.listProjectPermissions('proj-1'), isEmpty);
  });

  test('CloudSyncService checkProjectPermission returns false when not configured', () {
    final sync = CloudSyncService();
    expect(sync.checkProjectPermission('proj-1', 'user-1', 'edit'), isFalse);
  });

  test('CloudSyncService grantMaterialPermission does not throw when not configured', () async {
    final sync = CloudSyncService();
    await expectLater(
      sync.grantMaterialPermission('mat-1', 'user-1', 'edit'),
      completes,
    );
  });

  test('CloudSyncService revokeMaterialPermission does not throw when not configured', () async {
    final sync = CloudSyncService();
    await expectLater(
      sync.revokeMaterialPermission('mat-1', 'user-1'),
      completes,
    );
  });

  test('CloudSyncService listMaterialPermissions returns empty when not configured', () async {
    final sync = CloudSyncService();
    expect(await sync.listMaterialPermissions('mat-1'), isEmpty);
  });

  test('CloudSyncService checkMaterialPermission returns false when not configured', () {
    final sync = CloudSyncService();
    expect(sync.checkMaterialPermission('mat-1', 'user-1', 'edit'), isFalse);
  });

  // ── Notizen ──────────────────────────────────────────────────────────

  test('ProjectStore loads empty notes when none stored', () async {
    final store = ProjectStore();
    expect(await store.loadNotes('proj-1'), isEmpty);
  });

  test('ProjectStore round-trips a note', () async {
    final store = ProjectStore();
    final note = ProjectNote(
      id: 'note-1',
      projectId: 'proj-1',
      content: 'Holz noch schleifen',
      createdAt: DateTime(2026, 12, 21, 10, 0),
    );

    await store.saveNote('proj-1', note);
    final loaded = (await store.loadNotes('proj-1')).single;

    expect(loaded.id, 'note-1');
    expect(loaded.projectId, 'proj-1');
    expect(loaded.content, 'Holz noch schleifen');
    expect(loaded.createdAt, DateTime(2026, 12, 21, 10, 0));
  });

  test('ProjectStore loads notes only for their project', () async {
    final store = ProjectStore();
    await store.saveNote('proj-1', ProjectNote(
      id: 'note-1', projectId: 'proj-1', content: 'Notiz A',
      createdAt: DateTime(2026, 12, 21),
    ));
    await store.saveNote('proj-2', ProjectNote(
      id: 'note-2', projectId: 'proj-2', content: 'Notiz B',
      createdAt: DateTime(2026, 12, 21),
    ));

    expect((await store.loadNotes('proj-1')).length, 1);
    expect((await store.loadNotes('proj-2')).length, 1);
    expect((await store.loadNotes('proj-3')).isEmpty, isTrue);
  });

  test('ProjectStore deletes a note', () async {
    final store = ProjectStore();
    await store.saveNote('proj-1', ProjectNote(
      id: 'note-1', projectId: 'proj-1', content: 'Zum Löschen',
      createdAt: DateTime(2026, 12, 21),
    ));
    await store.saveNote('proj-1', ProjectNote(
      id: 'note-2', projectId: 'proj-1', content: 'Bleibt',
      createdAt: DateTime(2026, 12, 21),
    ));

    await store.deleteNote('note-1');
    final loaded = await store.loadNotes('proj-1');

    expect(loaded.length, 1);
    expect(loaded.single.id, 'note-2');
  });

  test('ProjectStore round-trips a note with updatedAt', () async {
    final store = ProjectStore();
    final note = ProjectNote(
      id: 'note-1',
      projectId: 'proj-1',
      content: 'Ursprünglich',
      createdAt: DateTime(2026, 12, 21, 9, 0),
      updatedAt: DateTime(2026, 12, 21, 10, 0),
    );

    await store.saveNote('proj-1', note);
    final loaded = (await store.loadNotes('proj-1')).single;

    expect(loaded.updatedAt, DateTime(2026, 12, 21, 10, 0));
  });

  // ── Timeline ─────────────────────────────────────────────────────────

  test('ProjectStore timeline returns empty when no activity', () async {
    final store = ProjectStore();
    expect(await store.getProjectTimeline('proj-1'), isEmpty);
  });

  test('ProjectStore timeline mixes notes and comments chronologically', () async {
    final store = ProjectStore();

    await store.saveComment('proj-1', Comment(
      id: 'c-1', projectId: 'proj-1', authorId: 'u1', authorName: 'Ich',
      text: 'Kommentar früh', createdAt: DateTime(2026, 12, 21, 9, 0),
    ));
    await store.saveNote('proj-1', ProjectNote(
      id: 'n-1', projectId: 'proj-1', content: 'Notiz spät',
      createdAt: DateTime(2026, 12, 21, 11, 0),
    ));
    await store.saveComment('proj-1', Comment(
      id: 'c-2', projectId: 'proj-1', authorId: 'u1', authorName: 'Ich',
      text: 'Kommentar mittags', createdAt: DateTime(2026, 12, 21, 10, 0),
    ));

    final timeline = await store.getProjectTimeline('proj-1');

    expect(timeline.length, 3);
    expect(timeline[0].type, 'note');
    expect(timeline[0].timestamp, DateTime(2026, 12, 21, 11, 0));
    expect(timeline[1].type, 'comment');
    expect(timeline[1].timestamp, DateTime(2026, 12, 21, 10, 0));
    expect(timeline[2].type, 'comment');
    expect(timeline[2].timestamp, DateTime(2026, 12, 21, 9, 0));
  });

  test('ProjectStore timeline does not include other projects', () async {
    final store = ProjectStore();
    await store.saveComment('proj-1', Comment(
      id: 'c-1', projectId: 'proj-1', authorId: 'u1', authorName: 'Ich',
      text: 'Kommentar proj-1', createdAt: DateTime(2026, 12, 21),
    ));
    await store.saveComment('proj-2', Comment(
      id: 'c-2', projectId: 'proj-2', authorId: 'u1', authorName: 'Ich',
      text: 'Kommentar proj-2', createdAt: DateTime(2026, 12, 21),
    ));

    final timeline = await store.getProjectTimeline('proj-1');

    expect(timeline.length, 1);
    expect(timeline.single.content, 'Kommentar proj-1');
  });

  test('ProjectStore saveComment keeps comments from other projects', () async {
    final store = ProjectStore();
    await store.saveComment('proj-1', Comment(
      id: 'c-1', projectId: 'proj-1', authorId: 'u1', authorName: 'Ich',
      text: 'Kommentar 1', createdAt: DateTime(2026, 12, 21, 9, 0),
    ));
    await store.saveComment('proj-2', Comment(
      id: 'c-2', projectId: 'proj-2', authorId: 'u1', authorName: 'Ich',
      text: 'Kommentar 2', createdAt: DateTime(2026, 12, 21, 10, 0),
    ));

    expect((await store.loadComments('proj-1')).single.id, 'c-1');
    expect((await store.loadComments('proj-2')).single.id, 'c-2');
  });

  test('MaterialStore deductMaterials preserves category and sets updatedAt', () async {
    final store = MaterialStore();
    await store.saveMaterials([
      CraftMaterial(
        id: 'wood',
        name: 'Eiche',
        quantity: 10,
        unit: 'm',
        location: 'Regal 1',
        category: 'Holz',
        deviceId: 'dev-1',
      ),
    ]);

    await store.deductMaterials([
      const ProjectMaterialUsage(materialId: 'wood', quantity: 3),
    ]);

    final loaded = (await store.loadMaterials()).single;
    expect(loaded.quantity, 7);
    expect(loaded.category, 'Holz');
    expect(loaded.deviceId, 'dev-1');
    expect(loaded.updatedAt, isNotNull);
  });

  test('MaterialStore addMaterialStock adds stock and preserves metadata', () async {
    final store = MaterialStore();
    await store.saveMaterials([
      CraftMaterial(
        id: 'screws',
        name: 'Schrauben',
        quantity: 10,
        unit: 'Stk.',
        location: 'Kiste 1',
        category: 'Werkstatt',
        deviceId: 'dev-2',
        minimumStock: 5,
      ),
    ]);

    await store.addMaterialStock('screws', 15);
    await store.addMaterialStock('screws', 0);

    final loaded = (await store.loadMaterials()).single;
    expect(loaded.quantity, 25);
    expect(loaded.category, 'Werkstatt');
    expect(loaded.deviceId, 'dev-2');
    expect(loaded.minimumStock, 5);
    expect(loaded.updatedAt, isNotNull);
  });

  test('ProjectStore persists shopping item statuses', () async {
    final store = ProjectStore();
    expect(await store.loadShoppingStatuses(), isEmpty);

    await store.saveShoppingStatus('wood', ShoppingItemStatus.confirmed);
    await store.saveShoppingStatus('paint', ShoppingItemStatus.cancelled);

    final loaded = await store.loadShoppingStatuses();
    expect(loaded['wood'], ShoppingItemStatus.confirmed);
    expect(loaded['paint'], ShoppingItemStatus.cancelled);

    await store.clearShoppingStatuses();
    expect(await store.loadShoppingStatuses(), isEmpty);
  });

  test('ProjectStore persists change journal history', () async {
    final store = ProjectStore();
    await store.saveProjects([
      CraftProject(
        id: 'p1',
        title: 'Regal',
        status: ProjectStatus.planned,
        steps: const [],
      ),
    ]);
    // Allow async journal write to complete
    await Future<void>.delayed(Duration.zero);

    final loaded = await store.loadChangeJournal();
    expect(loaded, isNotEmpty);
    expect(loaded.any((e) => e.changeType == 'projects_save'), isTrue);

    await store.clearChangeJournal();
    expect(await store.loadChangeJournal(), isEmpty);
  });

  test('ProjectStore round-trips dueDate and targetDate', () async {
    final store = ProjectStore();
    final stepDue = DateTime(2026, 12, 30);
    final target = DateTime(2027, 1, 5);
    await store.saveProjects([
      CraftProject(
        id: 'p-due',
        title: 'Tisch',
        status: ProjectStatus.inWork,
        targetDate: target,
        steps: [ProjectStep(title: 'Schleifen', dueDate: stepDue)],
      ),
    ]);

    final loaded = (await store.loadProjects()).single;
    expect(loaded.targetDate, target);
    expect(loaded.steps.single.dueDate, stepDue);
  });

  test('detectProjectConflicts finds differing versions and ignores equal ones', () {
    final store = ProjectStore();
    final local = [
      CraftProject(
        id: 'same',
        title: 'Identisch',
        status: ProjectStatus.planned,
        steps: const [],
      ),
      CraftProject(
        id: 'diff',
        title: 'Konflikt',
        status: ProjectStatus.inWork,
        steps: const [],
      ),
    ];
    final cloud = [
      CraftProject(
        id: 'same',
        title: 'Identisch',
        status: ProjectStatus.planned,
        steps: const [],
      ),
      CraftProject(
        id: 'diff',
        title: 'Konflikt',
        status: ProjectStatus.paused,
        steps: const [],
      ),
    ];

    final conflicts = store.detectProjectConflicts(local, cloud);
    expect(conflicts.length, 1);
    expect(conflicts.single.local.id, 'diff');
    expect(conflicts.single.local.status, ProjectStatus.inWork);
    expect(conflicts.single.cloud.status, ProjectStatus.paused);
  });

  test('decodeCloudProjectsPayload decrypts encrypted project list', () async {
    final store = ProjectStore(recoveryKey: 'MY-TEST-KEY-1234');
    await store.saveProjects([
      CraftProject(
        id: 'enc-1',
        title: 'Geheimprojekt',
        status: ProjectStatus.planned,
        steps: const [],
      ),
    ]);

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('projects_v1')!;
    expect(raw.startsWith('ENC2:'), isTrue);

    final decoded = store.decodeCloudProjectsPayload(raw);
    expect(decoded.single.id, 'enc-1');
    expect(decoded.single.title, 'Geheimprojekt');
  });

  test('CloudSyncService.isRoleAllowed enforces view < comment < edit', () {
    expect(CloudSyncService.isRoleAllowed('edit', 'view'), isTrue);
    expect(CloudSyncService.isRoleAllowed('edit', 'comment'), isTrue);
    expect(CloudSyncService.isRoleAllowed('edit', 'edit'), isTrue);
    expect(CloudSyncService.isRoleAllowed('comment', 'view'), isTrue);
    expect(CloudSyncService.isRoleAllowed('comment', 'comment'), isTrue);
    expect(CloudSyncService.isRoleAllowed('comment', 'edit'), isFalse);
    expect(CloudSyncService.isRoleAllowed('view', 'comment'), isFalse);
    expect(CloudSyncService.isRoleAllowed('view', 'edit'), isFalse);
    expect(CloudSyncService.isRoleAllowed('unknown', 'view'), isFalse);
  });

  test('CraftProject round-trips category, tags, cost, timeSpentHours, photoPaths', () async {
    final store = ProjectStore();
    await store.saveProjects([
      CraftProject(
        id: 'full-1',
        title: 'Schreibtisch',
        status: ProjectStatus.inWork,
        category: 'Holz',
        tags: const ['Eiche', 'Büro'],
        cost: 129.5,
        timeSpentHours: 8.5,
        photoPaths: const ['/tmp/a.jpg', '/tmp/b.jpg'],
        steps: const [ProjectStep(title: 'Zuschnitt')],
      ),
    ]);

    final loaded = (await store.loadProjects()).single;
    expect(loaded.category, 'Holz');
    expect(loaded.tags, ['Eiche', 'Büro']);
    expect(loaded.cost, 129.5);
    expect(loaded.timeSpentHours, 8.5);
    expect(loaded.photoPaths, ['/tmp/a.jpg', '/tmp/b.jpg']);

    final copied = loaded.copyWith(status: ProjectStatus.completed);
    expect(copied.category, 'Holz');
    expect(copied.tags, ['Eiche', 'Büro']);
    expect(copied.cost, 129.5);
    expect(copied.photoPaths.length, 2);
  });

  test('ProjectStore updateNote modifies content and sets updatedAt', () async {
    final store = ProjectStore();
    await store.saveNote('proj-1', ProjectNote(
      id: 'n1',
      projectId: 'proj-1',
      content: 'Alt',
      createdAt: DateTime(2026, 12, 20),
    ));
    await store.saveNote('proj-2', ProjectNote(
      id: 'n2',
      projectId: 'proj-2',
      content: 'Andere Notiz',
      createdAt: DateTime(2026, 12, 20),
    ));

    await store.updateNote('n1', 'Neu');

    final n1 = (await store.loadNotes('proj-1')).single;
    final n2 = (await store.loadNotes('proj-2')).single;
    expect(n1.content, 'Neu');
    expect(n1.updatedAt, isNotNull);
    expect(n2.content, 'Andere Notiz');
  });

  test('ProjectStore persists overview layout config', () async {
    final store = ProjectStore();
    await store.saveOverviewLayout(const OverviewLayoutConfig(
      order: ['summary', 'projects', 'actions'],
      hidden: {'actions'},
    ));

    final loaded = await store.loadOverviewLayout();
    expect(loaded.order, ['summary', 'projects', 'actions']);
    expect(loaded.hidden, {'actions'});
  });

  test('ProjectStore exports and imports JSON backup bundle', () {
    final store = ProjectStore();
    final json = store.exportBackupJson(
      projects: [
        CraftProject(
          id: 'p1',
          title: 'Hocker',
          status: ProjectStatus.planned,
          category: 'Holz',
          steps: const [ProjectStep(title: 'Sägen')],
        ),
      ],
      materials: [
        CraftMaterial(
          id: 'm1',
          name: 'Buche',
          quantity: 4,
          unit: 'm',
          location: 'Regal',
          color: 'hell',
          size: '2m',
          brand: 'Holzwerk',
        ),
      ],
      templates: const [
        ProjectTemplate(
          id: 't1',
          name: 'Standard-Regal',
          category: 'Holz',
          steps: [ProjectStep(title: 'Messen')],
        ),
      ],
    );

    final bundle = store.importBackupJson(json);
    expect(bundle.projects.single.title, 'Hocker');
    expect(bundle.materials.single.brand, 'Holzwerk');
    expect(bundle.templates.single.steps.single.title, 'Messen');
    expect(() => store.importBackupJson('{"bad": true}'), throwsFormatException);
  });

  test('ProjectTemplate toProject transfers category and resets step flags', () {
    const tpl = ProjectTemplate(
      id: 't1',
      name: 'Lampe',
      category: 'Elektronik',
      steps: [ProjectStep(title: 'Löten', isDone: true)],
      materials: [ProjectMaterialUsage(materialId: 'led', quantity: 2)],
    );

    final project = tpl.toProject('new-id');
    expect(project.id, 'new-id');
    expect(project.category, 'Elektronik');
    expect(project.steps.single.isDone, isFalse);
    expect(project.materials.single.materialId, 'led');
  });

  test('ProjectStore persists custom AppPalette across reload', () async {
    final store = ProjectStore();
    expect(store.palette.name, 'Werkstatt');

    await store.setPalette(AppPalette.wald);
    final reloaded = ProjectStore();
    await reloaded.loadConfig();

    expect(reloaded.palette.name, 'Wald');
    expect(reloaded.palette.primaryValue, AppPalette.wald.primaryValue);
    expect(reloaded.palette.accentValue, AppPalette.wald.accentValue);
    expect(reloaded.palette.canvasValue, AppPalette.wald.canvasValue);
  });

  test('CraftProject round-trips whereILeftOff and counterValue', () async {
    final store = ProjectStore();
    await store.saveProjects([
      CraftProject(
        id: 'krafio-1',
        title: 'Strickpullover',
        status: ProjectStatus.inWork,
        whereILeftOff: 'Reihe 14, Ärmel links',
        counterValue: 14,
        steps: const [],
      ),
    ]);

    final loaded = (await store.loadProjects()).single;
    expect(loaded.whereILeftOff, 'Reihe 14, Ärmel links');
    expect(loaded.counterValue, 14);
  });

  test('RecoveryCryptoHelper uses salted PBKDF2 (ENC2:) and stays unique per write', () {
    final c1 = RecoveryCryptoHelper.encryptText('hello world', 'secret-key');
    final c2 = RecoveryCryptoHelper.encryptText('hello world', 'secret-key');
    expect(c1.startsWith('ENC2:'), isTrue);
    expect(c2.startsWith('ENC2:'), isTrue);
    expect(c1, isNot(c2)); // Zufälliger Salt + IV
    expect(RecoveryCryptoHelper.decryptText(c1, 'secret-key'), 'hello world');
    expect(RecoveryCryptoHelper.decryptText(c2, 'secret-key'), 'hello world');
  });

  test('ProjectStore deleteAccountAndLocalData clears all stored data and key', () async {
    final store = ProjectStore(useCloudSync: true);
    await store.setRecoveryKey('KEY-TO-DELETE');
    await store.saveProjects([
      CraftProject(
        id: 'p1',
        title: 'Regal',
        status: ProjectStatus.planned,
        steps: const [],
      ),
    ]);
    await store.saveShoppingStatus('m1', ShoppingItemStatus.confirmed);

    await store.deleteAccountAndLocalData();

    expect(store.getRecoveryKey(), isEmpty);
    expect(store.syncEnabled, isFalse);
    expect(await store.loadProjects(), isEmpty);
    expect(await store.loadShoppingStatuses(), isEmpty);
  });

  test('CloudSyncService verifyEmailOtp returns false when not configured', () async {
    final sync = CloudSyncService();
    expect(await sync.verifyEmailOtp('a@b.de', '123456'), isFalse);
  });

  test('RecoveryCryptoHelper encryptBytes and decryptBytes round-trip BBE2 payload', () {
    final plain = Uint8List.fromList(List<int>.generate(256, (i) => i % 251));
    const key = 'bastelbuch-test-recovery-key';

    final encryptedA = RecoveryCryptoHelper.encryptBytes(plain, key);
    final encryptedB = RecoveryCryptoHelper.encryptBytes(plain, key);

    expect(encryptedA.sublist(0, 4), equals(Uint8List.fromList('BBE2'.codeUnits)));
    expect(encryptedA, isNot(equals(encryptedB)));

    final decrypted = RecoveryCryptoHelper.decryptBytes(encryptedA, key);
    expect(decrypted, equals(plain));
  });

  test('CraftProject preserves remotePhotoKeys across JSON round-trip', () {
    final project = CraftProject(
      id: 'proj-photo-sync',
      title: 'Foto Sync Test',
      status: ProjectStatus.inWork,
      steps: const [],
      updatedAt: DateTime.utc(2026, 12, 28),
      photoPaths: const ['/tmp/local/photo_1.jpg'],
      remotePhotoKeys: const {'/tmp/local/photo_1.jpg': 'user-1/proj-photo-sync/abc.enc'},
    );

    final restored = CraftProject.fromMap(project.toMap());
    expect(restored.remotePhotoKeys, equals(project.remotePhotoKeys));
  });

  test('CloudSyncService.buildRemotePhotoName hashes local path to .enc filename', () {
    const localPath = '/Users/secret/private_photo.jpg';
    final remoteName = CloudSyncService.buildRemotePhotoName(localPath);

    expect(remoteName, endsWith('.enc'));
    expect(remoteName.length, equals(64 + 4));
    expect(remoteName.contains('private_photo'), isFalse);
    expect(remoteName, equals(CloudSyncService.buildRemotePhotoName(localPath)));
  });

  test('CraftMaterial unitPrice round-trips and computes ShoppingItem estimatedCost', () {
    final material = CraftMaterial(
      id: 'mat-price',
      name: 'Eichenleiste',
      quantity: 2,
      unit: 'm',
      location: 'Regal A',
      unitPrice: 4.5,
    );

    final restored = CraftMaterial.fromMap(material.toMap());
    expect(restored.unitPrice, equals(4.5));

    final item = ShoppingItem(
      material: restored,
      needed: 5,
      onHand: 2,
      missing: 3,
    );
    expect(item.estimatedCost, closeTo(13.5, 0.001));
  });

  test('ProjectStore persists WorkspaceCustomization, categories, units, and share codes', () async {
    final store = ProjectStore();
    await store.loadWorkspaceCustomization();
    await store.saveWorkspaceCustomization(
      store.customization.copyWith(
        workbenchTitle: 'Mein Schreibtisch',
        workbenchSubtitle: 'Alles auf einen Blick',
        tabLabels: const {'projects': 'Aufträge'},
      ),
    );
    await store.addCategory('3D-Druck');
    await store.addUnit('Spule');
    await store.setProjectShareCode('p1', 'ABCD-1234');

    final reloaded = ProjectStore();
    final loaded = await reloaded.loadWorkspaceCustomization();
    expect(loaded.workbenchTitle, equals('Mein Schreibtisch'));
    expect(loaded.workbenchSubtitle, equals('Alles auf einen Blick'));
    expect(loaded.tabLabels['projects'], equals('Aufträge'));
    expect(loaded.categories, contains('3D-Druck'));
    expect(loaded.units, contains('Spule'));
    expect(loaded.projectShareCodes['p1'], equals('ABCD-1234'));
  });

  test('ProjectStore exportEncryptedProjectBundle / importEncryptedProjectBundle isolates single project', () {
    final project = CraftProject(
      id: 'orig-1',
      title: 'Schreibtischlampe',
      status: ProjectStatus.inWork,
      steps: [const ProjectStep(title: 'Holz sägen')],
    );
    final bundle = ProjectStore.exportEncryptedProjectBundle(project, 'LAMP-9999');
    expect(bundle, startsWith('BASTELBUCH_SHARE_V1:'));

    final imported = ProjectStore.importEncryptedProjectBundle(bundle, 'LAMP-9999');
    expect(imported.title, equals('Schreibtischlampe'));
    expect(imported.id, isNot(equals('orig-1')));
    expect(imported.steps.single.title, equals('Holz sägen'));

    expect(
      () => ProjectStore.importEncryptedProjectBundle(bundle, 'WRONG-CODE'),
      throwsA(anything),
    );
  });

  test('CloudSyncService password auth returns false when not configured', () async {
    final sync = CloudSyncService();
    expect(await sync.signInWithPassword('a@b.de', '123456'), isFalse);
    expect(sync.lastAuthError, isNotNull);
    expect(await sync.signUpWithPassword('a@b.de', '123456'), isFalse);
    expect(sync.lastAuthError, isNotNull);
  });

  test('SecureKeyVault persists auth token and stores projectShareCodes outside SharedPreferences', () async {
    await SecureKeyVault.writeAuthToken('refresh-token-xyz');
    expect(await SecureKeyVault.readAuthToken(), equals('refresh-token-xyz'));
    await SecureKeyVault.writeAuthToken('');
    expect(await SecureKeyVault.readAuthToken(), isNull);

    final store = ProjectStore();
    await store.setProjectShareCode('proj-sec', 'AAAA-BBBB-CCCC-DDDD');
    final prefs = await SharedPreferences.getInstance();
    final rawPrefs = prefs.getString('workspace_customization_v1') ?? '';
    expect(rawPrefs.contains('AAAA-BBBB-CCCC-DDDD'), isFalse);

    final reloaded = ProjectStore();
    final loaded = await reloaded.loadWorkspaceCustomization();
    expect(loaded.projectShareCodes['proj-sec'], equals('AAAA-BBBB-CCCC-DDDD'));
  });

  test('ProjectStore does not flood journal on empty or unchanged saves', () async {
    final store = ProjectStore();
    await store.saveProjects([]);
    await store.saveProjects([]);
    expect(store.changeHistory, isEmpty);

    final p = CraftProject(
      id: 'p1',
      title: 'Regal',
      status: ProjectStatus.planned,
      steps: const [],
    );
    await store.saveProjects([p]);
    await store.saveProjects([p]);
    await store.saveProjects([p]);
    expect(store.changeHistory.length, equals(1));
  });

  test('RecoveryCryptoHelper strong mode uses ENC3 prefix and round-trips', () {
    final encrypted = RecoveryCryptoHelper.encryptText(
      'Geheimer Bauplan',
      'AAAA-BBBB-CCCC-DDDD',
      strong: true,
    );
    expect(encrypted, startsWith(RecoveryCryptoHelper.v3Prefix));
    expect(
      RecoveryCryptoHelper.decryptText(encrypted, 'AAAA-BBBB-CCCC-DDDD'),
      equals('Geheimer Bauplan'),
    );
  });

  test('ProjectStore skips uploading empty project list before cloud pull', () async {
    final fakeSync = _RecordingCloudSync();
    final store = ProjectStore(useCloudSync: true, cloudSync: fakeSync);

    await store.saveProjects([]);
    expect(fakeSync.uploadCalls, equals(0));

    await store.syncProjectsWithConflicts();
    await store.saveProjects([]);
    expect(fakeSync.uploadCalls, equals(1));
  });

  test('MaterialStore.syncMaterials merges across devices with last-write-wins',
      () async {
    final key = 'SYNC-MATS-KEY-1234';
    final older = CraftMaterial(
      id: 'm1',
      name: 'Buche',
      quantity: 2,
      unit: 'm',
      location: 'Keller',
      updatedAt: DateTime.utc(2026, 12, 1),
    );
    final newer = CraftMaterial(
      id: 'm1',
      name: 'Buche geölt',
      quantity: 5,
      unit: 'm',
      location: 'Regal A',
      updatedAt: DateTime.utc(2026, 12, 20),
    );
    final otherDeviceOnly = CraftMaterial(
      id: 'm2',
      name: 'Schrauben',
      quantity: 50,
      unit: 'Stk.',
      location: 'Box 2',
      updatedAt: DateTime.utc(2026, 12, 10),
    );

    final fakeSync = _RecordingCloudSync(
      materialRows: [
        {
          'device_id': 'phone',
          'encrypted_data': RecoveryCryptoHelper.encryptText(
            jsonEncode([newer.toMap(), otherDeviceOnly.toMap()]),
            key,
          ),
        },
      ],
    );
    final matStore = MaterialStore(recoveryKey: key, cloudSync: fakeSync);

    final merged = await matStore.syncMaterials([older]);
    expect(merged.length, equals(2));
    expect(merged.firstWhere((m) => m.id == 'm1').name, equals('Buche geölt'));
    expect(merged.firstWhere((m) => m.id == 'm1').quantity, equals(5));
    expect(merged.firstWhere((m) => m.id == 'm2').name, equals('Schrauben'));
    expect(fakeSync.materialUploadCalls, equals(1));
  });

  test('TemplateStore.syncTemplates merges across devices with last-write-wins',
      () async {
    final key = 'SYNC-TPL-KEY-5678';
    final localTpl = ProjectTemplate(
      id: 't1',
      name: 'Hocker Alt',
      category: 'Holz',
      steps: const [ProjectStep(title: 'Sägen')],
      updatedAt: DateTime.utc(2026, 12, 1),
    );
    final cloudTplNewer = ProjectTemplate(
      id: 't1',
      name: 'Hocker Neu',
      category: 'Holz',
      steps: const [ProjectStep(title: 'Sägen'), ProjectStep(title: 'Ölen')],
      updatedAt: DateTime.utc(2026, 12, 22),
    );
    final cloudTplSecond = ProjectTemplate(
      id: 't2',
      name: 'Lampe',
      category: 'Elektronik',
      steps: const [ProjectStep(title: 'Löten')],
      updatedAt: DateTime.utc(2026, 12, 15),
    );

    final fakeSync = _RecordingCloudSync(
      templateRows: [
        {
          'device_id': 'mac',
          'encrypted_data': RecoveryCryptoHelper.encryptText(
            jsonEncode([cloudTplNewer.toMap(), cloudTplSecond.toMap()]),
            key,
          ),
        },
      ],
    );
    final tplStore = TemplateStore(recoveryKey: key, cloudSync: fakeSync);

    final merged = await tplStore.syncTemplates([localTpl]);
    expect(merged.length, equals(2));
    expect(merged.firstWhere((t) => t.id == 't1').name, equals('Hocker Neu'));
    expect(merged.firstWhere((t) => t.id == 't1').steps.length, equals(2));
    expect(merged.firstWhere((t) => t.id == 't2').name, equals('Lampe'));
    expect(fakeSync.templateUploadCalls, equals(1));
  });

  test('CloudSyncService.hashShareCode is deterministic and case-insensitive', () {
    final a = CloudSyncService.hashShareCode('abcd-1234-efgh-5678');
    final b = CloudSyncService.hashShareCode('  ABCD-1234-EFGH-5678 ');
    expect(a, equals(b));
    expect(a.length, equals(64));
  });

  test('ProjectStore pushSharedProjectLive and pullSharedProjectLive round-trip',
      () async {
    final fakeSync = _RecordingCloudSync();
    final store = ProjectStore(useCloudSync: true, cloudSync: fakeSync);
    const code = 'LIVE-SYNC-CODE-2026';
    await store.setProjectShareCode('p-live', code);

    final project = CraftProject(
      id: 'p-live',
      title: 'Gemeinsame Bank',
      status: ProjectStatus.inWork,
      steps: const [ProjectStep(title: 'Schleifen', isDone: true)],
      updatedAt: DateTime.utc(2026, 12, 29, 13, 0),
    );

    final pushed = await store.pushSharedProjectLive(project);
    expect(pushed, isTrue);

    final pulled = await store.pullSharedProjectLive('p-live');
    expect(pulled, isNotNull);
    expect(pulled!.id, equals('p-live'));
    expect(pulled.title, equals('Gemeinsame Bank'));
    expect(pulled.steps.single.isDone, isTrue);
  });
}

class _RecordingCloudSync extends CloudSyncService {
  _RecordingCloudSync({
    this.materialRows = const [],
    this.templateRows = const [],
  });

  final List<Map<String, dynamic>> materialRows;
  final List<Map<String, dynamic>> templateRows;
  final Map<String, String> sharedBlobs = {};

  int uploadCalls = 0;
  int materialUploadCalls = 0;
  int templateUploadCalls = 0;

  @override
  bool get isConfigured => true;

  @override
  String? get currentUserId => 'test-user-1';

  @override
  Future<bool> publishSharedProject({
    required String shareCode,
    required String encryptedBlob,
  }) async {
    sharedBlobs[CloudSyncService.hashShareCode(shareCode)] = encryptedBlob;
    return true;
  }

  @override
  Future<String?> fetchSharedProject({required String shareCode}) async {
    return sharedBlobs[CloudSyncService.hashShareCode(shareCode)];
  }

  @override
  Future<void> uploadProjects(String encryptedData) async {
    uploadCalls++;
  }

  @override
  Future<void> uploadMaterials(String encryptedData) async {
    materialUploadCalls++;
  }

  @override
  Future<void> uploadTemplates(String encryptedData) async {
    templateUploadCalls++;
  }

  @override
  Future<List<Map<String, dynamic>>> downloadAllProjects() async => const [];

  @override
  Future<List<Map<String, dynamic>>> downloadAllMaterials() async =>
      materialRows;

  @override
  Future<List<Map<String, dynamic>>> downloadAllTemplates() async =>
      templateRows;
}
