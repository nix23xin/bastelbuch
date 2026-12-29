import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:bastelprojekt_app/github_importer.dart';
import 'package:bastelprojekt_app/notification_service.dart';
import 'package:bastelprojekt_app/pro_features.dart';
import 'package:bastelprojekt_app/project_detail_page.dart';
import 'package:bastelprojekt_app/project_store.dart';

void main() {
  final cloudSync = CloudSyncService();
  runApp(
    BastelApp(
      store: ProjectStore(cloudSync: cloudSync),
      cloudSync: cloudSync,
    ),
  );
}

const _ink = Color(0xFF111827);
const _blue = Color(0xFF0066FF);
const _blueWash = Color(0xFFDAE1FF);
const _line = Color(0xFFC0C6DB);
const _muted = Color(0xFF404758);

Color _statusBgColor(ProjectStatus status) {
  switch (status) {
    case ProjectStatus.planned:
      return const Color(0xFFFFB800); // Sunny Amber
    case ProjectStatus.inWork:
      return const Color(0xFF0066FF); // Electric Blue
    case ProjectStatus.paused:
      return const Color(0xFFFF2E63); // Coral Pink
    case ProjectStatus.completed:
      return const Color(0xFF00C853); // Emerald Mint
  }
}

Color _statusFgColor(ProjectStatus status) {
  switch (status) {
    case ProjectStatus.planned:
    case ProjectStatus.completed:
      return const Color(0xFF111827);
    case ProjectStatus.inWork:
    case ProjectStatus.paused:
      return Colors.white;
  }
}

const _craftCategories = [
  'Allgemein',
  'Holz',
  'Nähen',
  'Werkstatt',
  'Elektronik',
];

const _commonUnits = ['Stk.', 'm', 'cm', 'g', 'kg', 'l', 'Rolle', 'Set'];

String _statusLabel(BuildContext context, ProjectStatus status) {
  switch (status) {
    case ProjectStatus.planned:
      return _t(context, 'Geplant', 'Planned');
    case ProjectStatus.inWork:
      return _t(context, 'In Arbeit', 'In progress');
    case ProjectStatus.paused:
      return _t(context, 'Pausiert', 'Paused');
    case ProjectStatus.completed:
      return _t(context, 'Abgeschlossen', 'Completed');
  }
}

String _t(BuildContext context, String de, String en) {
  final code = Localizations.maybeLocaleOf(context)?.languageCode ?? 'de';
  return code == 'en' ? en : de;
}

String _formatDate(DateTime d) => '${d.day}.${d.month}.${d.year}';

class BastelApp extends StatefulWidget {
  const BastelApp({
    required this.store,
    required this.cloudSync,
    super.key,
  });

  final ProjectStore store;
  final CloudSyncService cloudSync;

  @override
  State<BastelApp> createState() => _BastelAppState();
}

class _BastelAppState extends State<BastelApp> {
  late final VoidCallback _rebuild;

  @override
  void initState() {
    super.initState();
    _rebuild = () => setState(() {});
    widget.store.addListener(_rebuild);
  }

  @override
  void dispose() {
    widget.store.removeListener(_rebuild);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.store.palette;
    final primary = palette.primary;
    final accent = palette.accent;
    final canvas = palette.canvas;
    final wash = palette.primaryWash;
    final darkCanvas = Color.lerp(const Color(0xFF101519), primary, 0.10)!;
    final darkSurface = Color.lerp(const Color(0xFF1A2228), primary, 0.12)!;
    final darkWash = Color.lerp(const Color(0xFF1F2A33), primary, 0.30)!;
    final darkBorder = Colors.white.withValues(alpha: 0.26);

    final lightScheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.light,
    ).copyWith(
      primary: primary,
      primaryContainer: wash,
      onPrimary: Colors.white,
      surface: Colors.white,
      onSurface: _ink,
      secondary: accent,
    );
    final darkScheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.dark,
    ).copyWith(
      primary: Color.lerp(primary, Colors.white, 0.28)!,
      primaryContainer: darkWash,
      onPrimary: Colors.white,
      surface: darkSurface,
      onSurface: Colors.white,
      secondary: accent,
    );

    return MaterialApp(
      title: 'Bastelbuch',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: lightScheme,
        scaffoldBackgroundColor: canvas,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: _ink,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          shape: Border(
            bottom: BorderSide(color: _ink, width: 2),
          ),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: _ink, width: 2),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: _ink, width: 2),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: _ink, width: 2),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: lightScheme.primary, width: 2.5),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: _ink, width: 2),
            ),
            textStyle: const TextStyle(fontWeight: FontWeight.w800),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: _ink,
            side: const BorderSide(color: _ink, width: 2),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            textStyle: const TextStyle(fontWeight: FontWeight.w700),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: Colors.white,
          selectedColor: lightScheme.primary,
          secondarySelectedColor: lightScheme.primary,
          checkmarkColor: Colors.white,
          shape: const StadiumBorder(),
          side: const BorderSide(color: _ink, width: 2),
          labelStyle: const TextStyle(
            color: _ink,
            fontWeight: FontWeight.w700,
            fontSize: 12.5,
          ),
          secondaryLabelStyle: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 12.5,
          ),
        ),
        dialogTheme: DialogThemeData(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: const BorderSide(color: _ink, width: 2),
          ),
        ),
        navigationBarTheme: const NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: Color(0xFFDAE1FF),
          indicatorShape: StadiumBorder(
            side: BorderSide(color: _ink, width: 1.8),
          ),
          elevation: 0,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        ),
        textTheme: const TextTheme(
          headlineMedium: TextStyle(
            color: _ink,
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
          ),
          titleLarge: TextStyle(
            color: _ink,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
          titleMedium: TextStyle(
            color: _ink,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
          bodyMedium: TextStyle(color: _ink, fontSize: 14, height: 1.4),
          bodySmall: TextStyle(color: _muted, fontSize: 12, height: 1.35),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: darkScheme,
        scaffoldBackgroundColor: darkCanvas,
        appBarTheme: AppBarTheme(
          backgroundColor: darkSurface,
          foregroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          shape: Border(
            bottom: BorderSide(
              color: Colors.white.withValues(alpha: 0.22),
              width: 2,
            ),
          ),
        ),
        cardTheme: CardThemeData(
          color: darkSurface,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: darkBorder, width: 2),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: darkSurface,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: darkBorder, width: 2),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: darkBorder, width: 2),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: darkScheme.primary, width: 2.5),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: Colors.white24, width: 2),
            ),
            textStyle: const TextStyle(fontWeight: FontWeight.w800),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            backgroundColor: darkSurface,
            foregroundColor: Colors.white,
            side: BorderSide(color: darkBorder, width: 2),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            textStyle: const TextStyle(fontWeight: FontWeight.w700),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: darkSurface,
          selectedColor: darkScheme.primary,
          shape: const StadiumBorder(),
          side: BorderSide(color: darkBorder, width: 1.8),
        ),
        dialogTheme: DialogThemeData(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: const BorderSide(color: Colors.white24, width: 2),
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: darkSurface,
          indicatorColor: darkWash,
          indicatorShape: StadiumBorder(
            side: BorderSide(color: darkBorder, width: 1.8),
          ),
          elevation: 0,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        ),
        textTheme: const TextTheme(
          headlineMedium: TextStyle(
            color: Colors.white,
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
          ),
          titleLarge: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
          titleMedium: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
          bodyMedium: TextStyle(color: Colors.white, fontSize: 14, height: 1.4),
          bodySmall: TextStyle(color: Color(0xFFB5C4C9), fontSize: 12, height: 1.35),
        ),
      ),
      themeMode: widget.store.themeMode,
      locale: widget.store.locale,
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: AppShell(store: widget.store, cloudSync: widget.cloudSync),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({
    required this.store,
    required this.cloudSync,
    super.key,
  });

  final ProjectStore store;
  final CloudSyncService cloudSync;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  late final MaterialStore _materialStore;
  late final TemplateStore _templateStore;
  late final NotificationService _notificationService;
  List<CraftProject> _projects = [];
  List<CraftMaterial> _materials = [];
  List<ProjectTemplate> _templates = [];
  Map<String, ShoppingItemStatus> _shoppingStatuses = {};
  Timer? _saveTimer;

  static const _labels = [
    'Übersicht',
    'Projekte',
    'Vorrat',
    'Einkaufsliste',
    'Vorlagen',
    'Einstellungen',
  ];

  static const _labelsEn = [
    'Overview',
    'Projects',
    'Inventory',
    'Shopping list',
    'Templates',
    'Settings',
  ];

  @override
  void initState() {
    super.initState();
    _materialStore = MaterialStore(cloudSync: widget.cloudSync);
    _templateStore = TemplateStore(cloudSync: widget.cloudSync);
    _notificationService =
        NotificationService(FlutterLocalNotificationsPlugin());
    widget.store.addListener(_syncRecoveryKey);
    _initialize();
  }

  void _syncRecoveryKey() {
    final key = widget.store.getRecoveryKey();
    _materialStore.recoveryKey = key;
    _templateStore.recoveryKey = key;
  }

  Future<void> _initialize() async {
    await widget.store.loadConfig();
    await widget.cloudSync.restoreSession();
    _syncRecoveryKey();
    await widget.store.loadChangeJournal();
    final statuses = await widget.store.loadShoppingStatuses();
    if (mounted) {
      setState(() => _shoppingStatuses = statuses);
    }
    await _loadProjects();
    await _loadMaterials();
    await _loadTemplates();
    _scheduleAutoSave();
    if (widget.store.syncEnabled &&
        widget.cloudSync.isConfigured &&
        widget.cloudSync.currentUserId != null) {
      unawaited(_syncNow(silent: true));
    }
    if (widget.store.getNotificationsEnabled()) {
      await _notificationService.initialize();
      await _notificationService.checkAndNotifyTriggers(
        projects: _projects,
        materials: _materials,
      );
    }
  }

  Future<void> _loadTemplates() async {
    final templates = await _templateStore.loadTemplates();
    setState(() => _templates = templates);
  }

  Future<void> _saveTemplates() async {
    await _templateStore.saveTemplates(_templates);
  }

  @override
  void dispose() {
    widget.store.removeListener(_syncRecoveryKey);
    _saveTimer?.cancel();
    _saveProjects();
    _saveMaterials();
    super.dispose();
  }

  Future<void> _loadProjects() async {
    final projects = await widget.store.loadProjects();
    setState(() => _projects = projects);
  }

  Future<void> _saveProjects() async {
    await widget.store.saveProjects(_projects);
  }

  Future<void> _loadMaterials() async {
    final materials = await _materialStore.loadMaterials();
    setState(() => _materials = materials);
  }

  Future<void> _saveMaterials() async {
    await _materialStore.saveMaterials(_materials);
  }

  void _scheduleAutoSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer.periodic(const Duration(seconds: 30), (_) async {
      try {
        if (_projects.isNotEmpty) {
          await _saveProjects();
        }
        if (_materials.isNotEmpty) {
          await _saveMaterials();
        }
      } catch (_) {
        // Auto-Save fehlgeschlagen – lokale Daten bleiben bestehen
      }
    });
  }

  Future<void> _confirmShoppingPurchase(
    ShoppingItem item,
    double boughtQuantity,
  ) async {
    if (_shoppingStatuses[item.material.id] == ShoppingItemStatus.confirmed) {
      return;
    }
    await _materialStore.addMaterialStock(item.material.id, boughtQuantity);
    await _loadMaterials();
    await widget.store.saveShoppingStatus(
      item.material.id,
      ShoppingItemStatus.confirmed,
    );
    if (!mounted) return;
    setState(() {
      _shoppingStatuses = {
        ..._shoppingStatuses,
        item.material.id: ShoppingItemStatus.confirmed,
      };
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${boughtQuantity.toStringAsFixed(boughtQuantity.truncateToDouble() == boughtQuantity ? 0 : 1)} '
          '${item.material.unit} ${item.material.name} zum Vorrat hinzugefügt.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _cancelShoppingPurchase(ShoppingItem item) async {
    await widget.store.saveShoppingStatus(
      item.material.id,
      ShoppingItemStatus.cancelled,
    );
    if (!mounted) return;
    setState(() {
      _shoppingStatuses = {
        ..._shoppingStatuses,
        item.material.id: ShoppingItemStatus.cancelled,
      };
    });
  }

  Future<void> _syncNow({bool silent = false}) async {
    if (!widget.store.syncEnabled || !widget.cloudSync.isConfigured) {
      if (silent || !mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cloud-Sync ist nicht aktiviert oder nicht konfiguriert.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (widget.cloudSync.currentUserId == null) {
      if (silent || !mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bitte zuerst unter Einstellungen → Cloud-Konto & Freigaben anmelden.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final result = await widget.store.syncProjectsWithConflicts();
    var finalProjects = result.merged;

    if (!silent && result.conflicts.isNotEmpty && mounted) {
      final choices = await showDialog<Map<String, bool>>(
        context: context,
        builder: (_) => _ConflictResolutionDialog(conflicts: result.conflicts),
      );
      if (choices != null) {
        final conflictMap = {for (final c in result.conflicts) c.local.id: c};
        finalProjects = finalProjects.map((p) {
          final conflict = conflictMap[p.id];
          if (conflict == null) return p;
          final keepLocal = choices[p.id] ?? true;
          return keepLocal ? conflict.local : conflict.cloud;
        }).toList();
      }
    }

    // Zusammengeführten Stand IMMER zurück in die Cloud laden, wenn lokal
    // Projekte vorhanden sind (sonst sieht das zweite Gerät 0 Projekte!).
    final downloadError = widget.cloudSync.lastError;
    String? uploadError;
    if (finalProjects.isNotEmpty) {
      await widget.store.saveProjects(finalProjects);
      uploadError = widget.cloudSync.lastError;
    }

    // Materialien & Vorlagen geräteübergreifend synchronisieren
    final syncedMaterials = await _materialStore.syncMaterials(_materials);
    final materialsError = widget.cloudSync.lastError;
    final syncedTemplates = await _templateStore.syncTemplates(_templates);
    final templatesError = widget.cloudSync.lastError;

    if (!mounted) return;
    // Verschlüsselter Foto-Sync über Supabase Storage (falls angemeldet)
    try {
      final supportDir = await getApplicationSupportDirectory();
      final photoCacheDir = '${supportDir.path}/synced_photos';
      final withPhotos = await widget.cloudSync.syncProjectPhotos(
        finalProjects,
        recoveryKey: widget.store.getRecoveryKey(),
        cacheDirPath: photoCacheDir,
      );
      finalProjects = withPhotos;
      if (finalProjects.isNotEmpty) {
        await widget.store.saveProjects(finalProjects);
      }
    } catch (_) {
      // Foto-Sync-Fehler blockiert Projekt-Sync nicht
    }

    if (!mounted) return;
    setState(() {
      _projects = finalProjects;
      _materials = syncedMaterials;
      _templates = syncedTemplates;
    });
    if (silent) return;
    final syncError =
        uploadError ?? downloadError ?? materialsError ?? templatesError;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          syncError != null
              ? 'Sync fehlgeschlagen: $syncError'
              : (result.conflicts.isEmpty
                  ? 'Synchronisation abgeschlossen (${finalProjects.length} Projekte, ${syncedMaterials.length} Materialien, ${syncedTemplates.length} Vorlagen).'
                  : 'Synchronisation abgeschlossen (${result.conflicts.length} Konflikt(e) gelöst).'),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _duplicateProject(CraftProject project) {
    final copy = CraftProject(
      id: '${DateTime.now().millisecondsSinceEpoch}-copy',
      title: '${project.title} (${_t(context, 'Kopie', 'Copy')})',
      status: ProjectStatus.planned,
      category: project.category,
      tags: List<String>.from(project.tags),
      steps: project.steps
          .map((s) => ProjectStep(title: s.title, isDone: false))
          .toList(),
      materials: List<ProjectMaterialUsage>.from(project.materials),
      cost: project.cost,
      updatedAt: DateTime.now(),
    );
    setState(() => _projects.add(copy));
    _scheduleAutoSave();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _t(
            context,
            '„${project.title}“ dupliziert.',
            'Duplicated "${project.title}".',
          ),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _saveProjectAsTemplate(CraftProject project) {
    final template = ProjectTemplate(
      id: 'tpl-${DateTime.now().millisecondsSinceEpoch}',
      name: project.title,
      category: project.category ?? 'Allgemein',
      steps: project.steps
          .map((s) => ProjectStep(title: s.title, isDone: false))
          .toList(),
      materials: List<ProjectMaterialUsage>.from(project.materials),
      updatedAt: DateTime.now(),
    );
    setState(() => _templates.add(template));
    _saveTemplates();
    _scheduleAutoSave();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _t(
            context,
            '„${project.title}“ als Vorlage gespeichert.',
            'Saved "${project.title}" as template.',
          ),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _tabLabel(BuildContext context, String key, String de, String en) {
    final custom = widget.store.customization.tabLabels[key]?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    return _t(context, de, en);
  }

  Widget _animatedPage() {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.025),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: KeyedSubtree(
        key: ValueKey<int>(_index),
        child: _page(),
      ),
    );
  }

  Widget _page() {
    switch (_index) {
      case 1:
        return ProjectsPage(
          onAction: _handleAction,
          projects: _projects,
          onProjectDeleted: _deleteProject,
          onProjectStatusChanged: _updateProjectStatus,
          onStepToggled: _updateProjectSteps,
          materials: _materials,
          onMaterialAssigned: _handleMaterialAssigned,
          store: widget.store,
          currentUserId: widget.cloudSync.currentUserId,
          onSyncNow: _syncNow,
          onProjectDuplicated: _duplicateProject,
          onSaveAsTemplate: _saveProjectAsTemplate,
        );
      case 2:
        return InventoryPage(
          store: _materialStore,
          projects: _projects,
          materials: _materials,
          onMaterialAdded: _addCraftMaterial,
          onMaterialDeleted: _deleteCraftMaterial,
          onMaterialEdited: _editCraftMaterial,
          currentUserId: widget.cloudSync.currentUserId,
          categories: widget.store.customization.categories,
          units: widget.store.customization.units,
        );
      case 3:
        return ShoppingPage(
          projects: _projects,
          materials: _materials,
          statuses: _shoppingStatuses,
          onConfirmPurchase: _confirmShoppingPurchase,
          onCancelPurchase: _cancelShoppingPurchase,
        );
      case 4:
        return TemplatePage(
          store: _templateStore,
          templates: _templates,
          materials: _materials,
          onTemplateAdded: _addTemplate,
          onTemplateEdited: _editTemplate,
          onTemplateDeleted: _deleteTemplate,
          onProjectFromTemplate: _createProjectFromTemplate,
        );
      case 5:
        return SettingsPage(
          store: widget.store,
          projects: _projects,
          materials: _materials,
          templates: _templates,
          notificationService: _notificationService,
          onSyncNow: _syncNow,
          onImportBackup: _importBackup,
          onDeleteAccount: _deleteAccountAndData,
          onReencryptWithNewKey: _reencryptAllData,
        );
      default:
        return OverviewPage(
          onAction: _handleAction,
          onOpenProjects: () => setState(() => _index = 1),
          projects: _projects,
          materials: _materials,
          onProjectDeleted: _deleteProject,
          onProjectStatusChanged: _updateProjectStatus,
          onStepToggled: _updateProjectSteps,
          onMaterialAssigned: _handleMaterialAssigned,
          store: widget.store,
        );
    }
  }

  void _handleAction(String action) {
    if (action == 'Neues Projekt') {
      _showCreateProjectDialog();
    } else if (action == 'Material hinzufügen') {
      setState(() => _index = 2);
    } else if (action == 'Aus GitHub') {
      _showGitHubImportDialog();
    } else if (action == 'Per Projekt-Code') {
      _showSharedProjectImportDialog();
    }
  }

  Future<void> _showSharedProjectImportDialog() async {
    var bundleText = '';
    var codeText = '';
    final imported = await showDialog<CraftProject>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_t(context, 'Projekt per Code importieren', 'Import shared project')),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                maxLines: 4,
                onChanged: (v) => bundleText = v,
                decoration: InputDecoration(
                  labelText: _t(context, 'Projekt-Paket (BASTELBUCH_SHARE_V1:...)', 'Project bundle'),
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                onChanged: (v) => codeText = v,
                decoration: InputDecoration(
                  labelText: _t(context, 'Projekt-Code', 'Project code'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(_t(context, 'Abbrechen', 'Cancel')),
          ),
          FilledButton(
            onPressed: () {
              try {
                final project = ProjectStore.importEncryptedProjectBundle(
                  bundleText,
                  codeText,
                );
                Navigator.of(dialogContext).pop(project);
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      _t(
                        context,
                        'Import fehlgeschlagen: Code oder Paket ungültig.',
                        'Import failed: invalid code or bundle.',
                      ),
                    ),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: Text(_t(context, 'Importieren', 'Import')),
          ),
        ],
      ),
    );
    if (imported == null || !mounted) return;
    if (codeText.trim().isNotEmpty) {
      await widget.store.setProjectShareCode(imported.id, codeText.trim());
    }
    if (!mounted) return;
    setState(() {
      _projects.add(imported);
    });
    _scheduleAutoSave();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _t(
            context,
            '„${imported.title}“ importiert (Live-Sync per Code aktiv).',
            'Imported "${imported.title}" (live code sync active).',
          ),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _showGitHubImportDialog() async {
    final result = await showDialog<GitHubImportResult>(
      context: context,
      builder: (_) => const _GitHubImportDialog(),
    );
    if (result == null || !mounted) return;

    final nowId = DateTime.now().millisecondsSinceEpoch;
    final updatedMaterials = List<CraftMaterial>.from(_materials);
    final usages = <ProjectMaterialUsage>[];

    var matSeq = 0;
    for (final part in result.parts.where((p) => p.selected)) {
      final existingIdx = updatedMaterials.indexWhere(
        (m) => m.name.trim().toLowerCase() == part.name.trim().toLowerCase(),
      );
      String matId;
      if (existingIdx >= 0) {
        matId = updatedMaterials[existingIdx].id;
      } else {
        matId = 'gh-$nowId-${matSeq++}';
        updatedMaterials.add(
          CraftMaterial(
            id: matId,
            name: part.name,
            quantity: 0,
            unit: part.unit,
            location: 'GitHub Import',
            category: result.category,
            updatedAt: DateTime.now(),
          ),
        );
      }
      usages.add(ProjectMaterialUsage(
        materialId: matId,
        quantity: part.quantity,
      ));
    }

    final steps = result.steps
        .where((s) => s.selected)
        .map((s) => ProjectStep(title: s.title, isDone: s.isDone))
        .toList();

    final firstOpenStep = steps.where((s) => !s.isDone).firstOrNull;
    final project = CraftProject(
      id: '$nowId',
      title: result.title,
      status: ProjectStatus.planned,
      category: result.category,
      tags: result.tags,
      steps: steps,
      materials: usages,
      whereILeftOff: firstOpenStep?.title ??
          (result.description.isNotEmpty ? result.description : null),
      updatedAt: DateTime.now(),
    );

    final noteLines = <String>[
      'Importiert von GitHub: ${result.repoRef.htmlUrl}',
      if (result.bomSource != null) 'Teileliste aus: ${result.bomSource}',
      if (result.description.isNotEmpty) '',
      if (result.description.isNotEmpty) result.description,
    ];
    await widget.store.saveNote(
      project.id,
      ProjectNote(
        id: 'note-$nowId',
        projectId: project.id,
        content: noteLines.join('\n'),
        createdAt: DateTime.now(),
      ),
    );

    setState(() {
      _materials = updatedMaterials;
      _projects.add(project);
      _index = 1;
    });
    await _saveProjects();
    await _saveMaterials();
    _scheduleAutoSave();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '„${project.title}“ importiert (${usages.length} Teile, ${steps.length} Schritte).',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<bool> _deleteProject(CraftProject project) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Projekt löschen?'),
        content: Text('"${project.title}" wirklich löschen?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Löschen'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      setState(() {
        _projects.removeWhere((p) => p.id == project.id);
        _scheduleAutoSave();
      });
      return true;
    }
    return false;
  }

  void _updateProjectStatus(CraftProject project) {
    final idx = ProjectStatus.values.indexOf(project.status);
    final next = ProjectStatus.values[(idx + 1) % ProjectStatus.values.length];
    final willBeCompleted = next == ProjectStatus.completed;
    final wasCompleted = project.status == ProjectStatus.completed;

    setState(() {
      _projects = _projects.map((p) {
        if (p.id == project.id) {
          return p.copyWith(
            status: next,
            updatedAt: DateTime.now(),
          );
        }
        return p;
      }).toList();
    });
    _scheduleAutoSave();

    if (willBeCompleted && !wasCompleted) {
      _deductProjectMaterials(project);
    }
  }

  Future<void> _deductProjectMaterials(CraftProject project) async {
    if (project.materials.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Materialien abziehen?'),
        content: Text(
          '${project.materials.length} Material(e) vom Bestand abziehen für "${project.title}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Bestätigen'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _materialStore.deductMaterials(project.materials);
      await _loadMaterials();
    }
  }

  void _updateProjectSteps(CraftProject project) {
    if (project.steps.isEmpty) return;
    final toggled = !project.steps.first.isDone;
    setState(() {
      _projects = _projects.map((p) {
        if (p.id == project.id) {
          return p.copyWith(
            steps: [
              project.steps.first.copyWith(isDone: toggled),
              ...project.steps.skip(1),
            ],
            updatedAt: DateTime.now(),
          );
        }
        return p;
      }).toList();
    });
    _scheduleAutoSave();
  }

  void _addCraftMaterial(CraftMaterial material) {
    setState(() {
      _materials.add(material);
    });
    _scheduleAutoSave();
  }

  void _deleteCraftMaterial(CraftMaterial material) {
    setState(() {
      _materials.removeWhere((m) => m.id == material.id);
    });
    _scheduleAutoSave();
  }

  void _editCraftMaterial(CraftMaterial material) {
    setState(() {
      final idx = _materials.indexWhere((m) => m.id == material.id);
      if (idx >= 0) _materials[idx] = material;
    });
    _scheduleAutoSave();
  }

  void _addTemplate(ProjectTemplate template) {
    setState(() {
      _templates.add(template);
    });
    _saveTemplates();
    _scheduleAutoSave();
  }

  void _editTemplate(ProjectTemplate template) {
    setState(() {
      final idx = _templates.indexWhere((t) => t.id == template.id);
      if (idx >= 0) _templates[idx] = template;
    });
    _saveTemplates();
    _scheduleAutoSave();
  }

  Future<void> _reencryptAllData(String newKey) async {
    await widget.store.setRecoveryKey(newKey);
    _syncRecoveryKey();
    await widget.store.saveProjects(_projects);
    await _materialStore.saveMaterials(_materials);
    await _templateStore.saveTemplates(_templates);
  }

  Future<void> _importBackup(BackupBundle bundle) async {
    await widget.store.saveProjects(bundle.projects);
    await _materialStore.saveMaterials(bundle.materials);
    await _templateStore.saveTemplates(bundle.templates);
    if (!mounted) return;
    setState(() {
      _projects = List<CraftProject>.from(bundle.projects);
      _materials = List<CraftMaterial>.from(bundle.materials);
      _templates = List<ProjectTemplate>.from(bundle.templates);
    });
  }

  Future<void> _deleteAccountAndData() async {
    await widget.store.deleteAccountAndLocalData();
    _syncRecoveryKey();
    if (!mounted) return;
    setState(() {
      _projects = [];
      _materials = [];
      _templates = [];
      _shoppingStatuses = {};
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _t(
            context,
            'Konto und alle lokalen Daten wurden gelöscht.',
            'Account and all local data deleted.',
          ),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _deleteTemplate(String id) {
    setState(() {
      _templates.removeWhere((t) => t.id == id);
    });
    _saveTemplates();
    _scheduleAutoSave();
  }

  void _createProjectFromTemplate(ProjectTemplate template) {
    final project = template.toProject(
      DateTime.now().millisecondsSinceEpoch.toString(),
    );
    setState(() {
      _projects.add(project);
    });
    _scheduleAutoSave();
  }

  Future<void> _handleMaterialAssigned(CraftProject updated) async {
    setState(() {
      _projects = _projects.map((p) {
        if (p.id == updated.id) return updated;
        return p;
      }).toList();
    });
    _scheduleAutoSave();
  }

  Future<void> _showCreateProjectDialog() async {
    var titleValue = '';
    return showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Neues Projekt'),
        content: TextFormField(
          onChanged: (v) => titleValue = v,
          decoration: const InputDecoration(hintText: 'Projekttitel'),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final initial = titleValue.trim();
              Navigator.of(context).pop();
              final created = await showDialog<CraftProject>(
                context: context,
                builder: (_) => _ProjectEditorDialog(
                  initial: initial.isEmpty
                      ? null
                      : CraftProject(
                          id: DateTime.now().millisecondsSinceEpoch.toString(),
                          title: initial,
                          status: ProjectStatus.planned,
                          steps: const [],
                        ),
                  isCreate: true,
                  categories: widget.store.customization.categories,
                ),
              );
              if (created != null && mounted) {
                setState(() {
                  _projects.add(created);
                  _scheduleAutoSave();
                });
              }
            },
            child: Text(_t(context, 'Mehr Details', 'More details')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () {
              final title = titleValue.trim();
              if (title.isNotEmpty) {
                final project = CraftProject(
                  id: DateTime.now().millisecondsSinceEpoch.toString(),
                  title: title,
                  status: ProjectStatus.planned,
                  steps: [],
                  updatedAt: DateTime.now(),
                );
                setState(() {
                  _projects.add(project);
                  _scheduleAutoSave();
                });
                Navigator.of(context).pop();
              }
            },
            child: Text('Erstellen'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEn =
        (Localizations.maybeLocaleOf(context)?.languageCode ?? 'de') == 'en';
    final titleText = isEn ? _labelsEn[_index] : _labels[_index];
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderStrong =
        isDark ? Colors.white.withValues(alpha: 0.26) : _ink;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderStrong, width: 2),
                boxShadow: isDark
                    ? null
                    : const [
                        BoxShadow(
                          color: _ink,
                          blurRadius: 0,
                          offset: Offset(0, 2),
                        ),
                      ],
              ),
              child: const Icon(
                Icons.handyman_rounded,
                color: Colors.white,
                size: 21,
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Bastelbuch',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.4,
                    height: 1.1,
                  ),
                ),
                Text(
                  titleText,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white70 : _muted,
                    height: 1.15,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 820;
          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                NavigationRail(
                  selectedIndex: _index,
                  onDestinationSelected: (value) {
                    HapticFeedback.selectionClick();
                    setState(() => _index = value);
                  },
                  labelType: NavigationRailLabelType.all,
                  backgroundColor: isDark ? scheme.surface : Colors.white,
                  indicatorColor: scheme.primaryContainer,
                  indicatorShape: StadiumBorder(
                    side: BorderSide(color: borderStrong, width: 1.8),
                  ),
                  destinations: [
                    NavigationRailDestination(
                      icon: const Icon(Icons.dashboard_outlined),
                      selectedIcon: const Icon(Icons.dashboard_rounded),
                      label: Text(_tabLabel(context, 'overview', 'Übersicht', 'Overview')),
                    ),
                    NavigationRailDestination(
                      icon: const Icon(Icons.folder_outlined),
                      selectedIcon: const Icon(Icons.folder_rounded),
                      label: Text(_tabLabel(context, 'projects', 'Projekte', 'Projects')),
                    ),
                    NavigationRailDestination(
                      icon: const Icon(Icons.inventory_2_outlined),
                      selectedIcon: const Icon(Icons.inventory_2_rounded),
                      label: Text(_tabLabel(context, 'inventory', 'Vorrat', 'Inventory')),
                    ),
                    NavigationRailDestination(
                      icon: const Icon(Icons.shopping_basket_outlined),
                      selectedIcon: const Icon(Icons.shopping_basket_rounded),
                      label: Text(_tabLabel(context, 'shopping', 'Einkauf', 'Shopping')),
                    ),
                    NavigationRailDestination(
                      icon: const Icon(Icons.description_outlined),
                      selectedIcon: const Icon(Icons.description_rounded),
                      label: Text(_tabLabel(context, 'templates', 'Vorlagen', 'Templates')),
                    ),
                    NavigationRailDestination(
                      icon: const Icon(Icons.tune_rounded),
                      selectedIcon: const Icon(Icons.tune_rounded),
                      label: Text(_t(context, 'Einstellungen', 'Settings')),
                    ),
                  ],
                ),
                Container(width: 2, color: borderStrong),
                Expanded(child: _animatedPage()),
              ],
            );
          }

          return _animatedPage();
        },
      ),
      bottomNavigationBar: MediaQuery.sizeOf(context).width < 820
          ? Container(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: borderStrong, width: 2),
                ),
              ),
              child: NavigationBar(
                selectedIndex: _index,
                onDestinationSelected: (value) {
                  HapticFeedback.selectionClick();
                  setState(() => _index = value);
                },
                destinations: [
                  NavigationDestination(
                    icon: const Icon(Icons.dashboard_outlined),
                    selectedIcon: const Icon(Icons.dashboard_rounded),
                    label: _tabLabel(context, 'overview', 'Übersicht', 'Overview'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.folder_outlined),
                    selectedIcon: const Icon(Icons.folder_rounded),
                    label: _tabLabel(context, 'projects', 'Projekte', 'Projects'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.inventory_2_outlined),
                    selectedIcon: const Icon(Icons.inventory_2_rounded),
                    label: _tabLabel(context, 'inventory', 'Vorrat', 'Inventory'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.shopping_basket_outlined),
                    selectedIcon: const Icon(Icons.shopping_basket_rounded),
                    label: _tabLabel(context, 'shopping', 'Einkauf', 'Shopping'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.description_outlined),
                    selectedIcon: const Icon(Icons.description_rounded),
                    label: _tabLabel(context, 'templates', 'Vorlagen', 'Templates'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.tune_rounded),
                    selectedIcon: const Icon(Icons.tune_rounded),
                    label: _t(context, 'Mehr', 'More'),
                  ),
                ],
              ),
            )
          : null,
    );
  }
}

class OverviewPage extends StatefulWidget {
  const OverviewPage({
    required this.onAction,
    required this.onOpenProjects,
    required this.projects,
    required this.materials,
    required this.onMaterialAssigned,
    required this.store,
    this.onProjectDeleted,
    this.onProjectStatusChanged,
    this.onStepToggled,
    super.key,
  });

  final ValueChanged<String> onAction;
  final VoidCallback onOpenProjects;
  final List<CraftProject> projects;
  final List<CraftMaterial> materials;
  final Future<void> Function(CraftProject) onMaterialAssigned;
  final Future<bool> Function(CraftProject)? onProjectDeleted;
  final void Function(CraftProject)? onProjectStatusChanged;
  final void Function(CraftProject)? onStepToggled;
  final ProjectStore store;

  @override
  State<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends State<OverviewPage> {
  Future<void> _customizeLayout() async {
    final updated = await showDialog<OverviewLayoutConfig>(
      context: context,
      builder: (_) =>
          _OverviewLayoutDialog(initial: widget.store.overviewLayout),
    );
    if (updated != null) {
      await widget.store.saveOverviewLayout(updated);
      if (mounted) setState(() {});
    }
  }

  Future<void> _editWorkbenchBranding() async {
    var titleValue = widget.store.customization.workbenchTitle ??
        _t(context, 'Deine Werkbank', 'Your Workbench');
    var subtitleValue = widget.store.customization.workbenchSubtitle ??
        _t(
          context,
          'Ein ruhiger Überblick über das, woran du gerade tüftelst.',
          'A calm overview of what you are currently crafting.',
        );
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_t(context, 'Bereich umbenennen', 'Rename workspace')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              initialValue: titleValue,
              onChanged: (v) => titleValue = v,
              decoration: InputDecoration(
                labelText: _t(context, 'Titel (z. B. Mein Schreibtisch)', 'Title'),
              ),
            ),
            const SizedBox(height: 10),
            TextFormField(
              initialValue: subtitleValue,
              onChanged: (v) => subtitleValue = v,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: _t(context, 'Untertitel', 'Subtitle'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await widget.store.saveWorkspaceCustomization(
                widget.store.customization.copyWith(
                  clearWorkbenchTitle: true,
                  clearWorkbenchSubtitle: true,
                ),
              );
              if (dialogContext.mounted) Navigator.of(dialogContext).pop(true);
            },
            child: Text(_t(context, 'Standard', 'Reset')),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(_t(context, 'Abbrechen', 'Cancel')),
          ),
          FilledButton(
            onPressed: () async {
              final t = titleValue.trim();
              final s = subtitleValue.trim();
              await widget.store.saveWorkspaceCustomization(
                widget.store.customization.copyWith(
                  workbenchTitle: t.isEmpty ? null : t,
                  clearWorkbenchTitle: t.isEmpty,
                  workbenchSubtitle: s.isEmpty ? null : s,
                  clearWorkbenchSubtitle: s.isEmpty,
                ),
              );
              if (dialogContext.mounted) Navigator.of(dialogContext).pop(true);
            },
            child: Text(_t(context, 'Speichern', 'Save')),
          ),
        ],
      ),
    );
    if (saved == true && mounted) setState(() {});
  }

  Widget _buildSection(String id) {
    final scheme = Theme.of(context).colorScheme;
    switch (id) {
      case 'actions':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final tiles = [
                  _TactileActionTile(
                    backgroundColor: scheme.primary,
                    foregroundColor: Colors.white,
                    icon: Icons.add_rounded,
                    label: _t(context, 'Projekt anlegen', 'New project'),
                    onTap: () => widget.onAction('Neues Projekt'),
                  ),
                  _TactileActionTile(
                    backgroundColor: const Color(0xFFFFB800),
                    foregroundColor: _ink,
                    icon: Icons.code_rounded,
                    label: _t(context, 'Aus GitHub', 'From GitHub'),
                    onTap: () => widget.onAction('Aus GitHub'),
                  ),
                  _TactileActionTile(
                    backgroundColor: const Color(0xFF00C853),
                    foregroundColor: _ink,
                    icon: Icons.inventory_2_outlined,
                    label: _t(context, 'Material hinzufügen', 'Add material'),
                    onTap: () => widget.onAction('Material hinzufügen'),
                  ),
                ];
                if (constraints.maxWidth >= 460) {
                  return Row(
                    children: [
                      Expanded(child: tiles[0]),
                      const SizedBox(width: 10),
                      Expanded(child: tiles[1]),
                      const SizedBox(width: 10),
                      Expanded(child: tiles[2]),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    tiles[0],
                    const SizedBox(height: 10),
                    tiles[1],
                    const SizedBox(height: 10),
                    tiles[2],
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
            Builder(
              builder: (context) {
                final active = widget.projects
                    .where((p) => p.status == ProjectStatus.inWork)
                    .firstOrNull;
                final lowCount = lowStockMaterials(widget.materials).length;
                return ProWorkbenchBanner(
                  activeProject: active,
                  lowStockCount: lowCount,
                  onIncrementCounter: active == null
                      ? null
                      : () async {
                          HapticFeedback.lightImpact();
                          await widget.onMaterialAssigned(
                            active.copyWith(
                              counterValue: active.counterValue + 1,
                              updatedAt: DateTime.now(),
                            ),
                          );
                        },
                  onOpenActiveProject: active == null
                      ? null
                      : widget.onOpenProjects,
                  onOpenCutList: () {
                    showDialog<void>(
                      context: context,
                      builder: (_) => const CutListCalculatorDialog(),
                    );
                  },
                  onOpenQrLabels: () {
                    showDialog<void>(
                      context: context,
                      builder: (_) =>
                          StorageQrLabelsDialog(materials: widget.materials),
                    );
                  },
                  onOpenSmartCapture: () async {
                    final parsed = await showDialog<SmartParseResult>(
                      context: context,
                      builder: (_) => const SmartQuickCaptureDialog(),
                    );
                    if (parsed == null || parsed.isEmpty || !mounted) return;
                    final target = active ?? widget.projects.firstOrNull;
                    if (target != null) {
                      final newSteps = [
                        ...target.steps,
                        ...parsed.doneSteps.map(
                          (t) => ProjectStep(title: t, isDone: true),
                        ),
                        ...parsed.openSteps.map(
                          (t) => ProjectStep(title: t, isDone: false),
                        ),
                      ];
                      await widget.onMaterialAssigned(
                        target.copyWith(
                          steps: newSteps,
                          updatedAt: DateTime.now(),
                        ),
                      );
                      if (parsed.notes.isNotEmpty) {
                        await widget.store.saveNote(
                          target.id,
                          ProjectNote(
                            id: 'smart-${DateTime.now().millisecondsSinceEpoch}',
                            projectId: target.id,
                            content: parsed.notes.join('\n'),
                            createdAt: DateTime.now(),
                          ),
                        );
                      }
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'In „${target.title}“ übernommen (${parsed.doneSteps.length + parsed.openSteps.length} Schritte, ${parsed.notes.length} Notizen).',
                            ),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    } else if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Erstelle zuerst ein Projekt, um erkannte Schritte direkt zuzuordnen.',
                          ),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  },
                );
              },
            ),
            const SizedBox(height: 22),
          ],
        );
      case 'projects':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionHeading(
              title: _t(context, 'Gerade in Arbeit', 'Currently in progress'),
              action: _t(context, 'Alle Projekte', 'All projects'),
              onAction: widget.onOpenProjects,
            ),
            const SizedBox(height: 12),
            if (widget.projects.isEmpty)
              _EmptyStateCard(
                icon: Icons.construction_rounded,
                title: _t(
                  context,
                  'Keine Projekte vorhanden. Erstelle eins!',
                  'No projects yet. Create one!',
                ),
                actionLabel: _t(context, 'Neues Projekt', 'New project'),
                onAction: () => widget.onAction('Neues Projekt'),
              )
            else
              _ResponsiveProjectGrid(cards: _projectCards(widget.projects)),
            const SizedBox(height: 22),
          ],
        );
      case 'summary':
        final totalHours = widget.projects.fold<double>(
          0,
          (sum, p) => sum + (p.timeSpentHours ?? 0),
        );
        final totalCost = widget.projects.fold<double>(
          0,
          (sum, p) => sum + (p.cost ?? 0),
        );
        final totalSteps = widget.projects.fold<int>(
          0,
          (sum, p) => sum + p.steps.length,
        );
        final doneSteps = widget.projects.fold<int>(
          0,
          (sum, p) => sum + p.steps.where((s) => s.isDone).length,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.projects.isNotEmpty) ...[
              _SummaryCard(
                icon: Icons.bar_chart_rounded,
                title: _t(context, 'Werkbank-Statistik', 'Workbench stats'),
                value:
                    '$doneSteps / $totalSteps ${_t(context, 'Schritte erledigt', 'steps done')}',
                detail: _t(
                  context,
                  '${totalHours.toStringAsFixed(1)} Std. · ${totalCost.toStringAsFixed(2)} € gesamt',
                  '${totalHours.toStringAsFixed(1)} hrs · €${totalCost.toStringAsFixed(2)} total',
                ),
                tint: const Color(0xFFC6FFC6),
              ),
              const SizedBox(height: 12),
              WorkbenchBudgetCard(projects: widget.projects),
              const SizedBox(height: 12),
            ],
            LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 560;
                final missing = MaterialStore().shoppingList(
                  projects: widget.projects,
                  materials: widget.materials,
                );
                final reserved = widget.projects
                    .expand((p) => p.materials.map((u) => u.materialId))
                    .toSet()
                    .length;
                final cards = [
                  _SummaryCard(
                    icon: Icons.shopping_basket_outlined,
                    title: _t(context, 'Noch zu besorgen', 'Still needed'),
                    value:
                        '${missing.length} ${_t(context, 'Materialien', 'materials')}',
                    detail: missing.isEmpty
                        ? _t(context, 'Alles da.', 'All stocked.')
                        : _t(
                            context,
                            'Aus ${missing.length} Projekten zusammengefasst',
                            'Aggregated across ${missing.length} items',
                          ),
                    tint: const Color(0xFFFFDEA8),
                  ),
                  _SummaryCard(
                    icon: Icons.inventory_2_outlined,
                    title: _t(context, 'Im Vorrat', 'In inventory'),
                    value:
                        '${widget.materials.length} ${_t(context, 'Einträge', 'entries')}',
                    detail: _t(
                      context,
                      '$reserved davon gerade reserviert',
                      '$reserved currently reserved',
                    ),
                    tint: const Color(0xFFDAE1FF),
                  ),
                ];
                if (compact) {
                  return Column(
                    children: [
                      cards[0],
                      const SizedBox(height: 10),
                      cards[1],
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: cards[0]),
                    const SizedBox(width: 12),
                    Expanded(child: cards[1]),
                  ],
                );
              },
            ),
            const SizedBox(height: 18),
          ],
        );
      default:
        return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = widget.store.overviewLayout;
    final visibleSections =
        layout.order.where((id) => !layout.hidden.contains(id)).toList();

    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderStrong =
        isDark ? Colors.white.withValues(alpha: 0.26) : _ink;
    final avgProgress = widget.projects.isEmpty
        ? 0.0
        : widget.projects.fold<double>(0, (sum, p) => sum + p.progress) /
            widget.projects.length;
    final doneCount = widget.projects
        .where((p) => p.status == ProjectStatus.completed)
        .length;

    return _PageFrame(
      children: [
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            boxShadow: isDark
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.55),
                      blurRadius: 0,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : const [
                    BoxShadow(
                      color: _ink,
                      blurRadius: 0,
                      offset: Offset(0, 4),
                    ),
                  ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    scheme.primary,
                    Color.lerp(scheme.secondary, const Color(0xFFBD0041), 0.45)!,
                  ],
                ),
                border: Border.all(
                  color: borderStrong,
                  width: 2,
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: -24,
                    top: -28,
                    child: ExcludeSemantics(
                      child: Container(
                        width: 136,
                        height: 136,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: -18,
                    bottom: -36,
                    child: ExcludeSemantics(
                      child: Container(
                        width: 112,
                        height: 112,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFFFFB800).withValues(alpha: 0.22),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: _ink,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.24),
                                  width: 1.5,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.bolt_rounded,
                                    size: 15,
                                    color: Color(0xFFFFB800),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _t(context, 'Aktiv heute', 'Active today'),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                border: Border.all(color: _ink, width: 2),
                                boxShadow: const [
                                  BoxShadow(
                                    color: _ink,
                                    blurRadius: 0,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: IconButton(
                                padding: EdgeInsets.zero,
                                onPressed: _customizeLayout,
                                icon: const Icon(
                                  Icons.dashboard_customize_outlined,
                                  size: 18,
                                  color: _ink,
                                ),
                                tooltip: _t(
                                  context,
                                  'Ansicht anpassen',
                                  'Customize view',
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Semantics(
                                button: true,
                                hint: _t(
                                  context,
                                  'Werkbank-Titel und Untertitel bearbeiten',
                                  'Edit workspace title and subtitle',
                                ),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: _editWorkbenchBranding,
                                  child: Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 4),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Flexible(
                                              child: Text(
                                                widget.store.customization
                                                        .workbenchTitle ??
                                                    _t(context, 'Deine Werkbank',
                                                        'Your Workbench'),
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .headlineMedium
                                                    ?.copyWith(
                                                      color: Colors.white,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                    ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Container(
                                              width: 30,
                                              height: 30,
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: _ink,
                                                  width: 2,
                                                ),
                                                boxShadow: const [
                                                  BoxShadow(
                                                    color: _ink,
                                                    blurRadius: 0,
                                                    offset: Offset(0, 2),
                                                  ),
                                                ],
                                              ),
                                              child: const Icon(
                                                Icons.edit_rounded,
                                                size: 15,
                                                color: _ink,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          widget.store.customization
                                                  .workbenchSubtitle ??
                                              _t(
                                                context,
                                                'Ein ruhiger Überblick über das, woran du gerade tüftelst.',
                                                'A calm overview of what you are currently crafting.',
                                              ),
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
                                                color: Colors.white
                                                    .withValues(alpha: 0.94),
                                                fontWeight: FontWeight.w500,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            _WorkshopProgressRing(
                              progress: avgProgress,
                              onVibrantBg: true,
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: _HeroStatBox(
                                count: '${widget.projects.length}',
                                label: _t(context, 'Werkstücke', 'Craftworks'),
                                backgroundColor: Colors.white,
                                foregroundColor: _ink,
                                onTap: widget.onOpenProjects,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _HeroStatBox(
                                count: '$doneCount',
                                label: _t(context, 'Fertig', 'Done'),
                                backgroundColor: const Color(0xFFC6FFC6),
                                foregroundColor: const Color(0xFF002108),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _HeroStatBox(
                                count: '${widget.materials.length}',
                                label: _t(context, 'Im Lager', 'Stocked'),
                                backgroundColor: const Color(0xFFFFDEA8),
                                foregroundColor: const Color(0xFF271900),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        for (final id in visibleSections) _buildSection(id),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: widget.onOpenProjects,
            icon: const Icon(Icons.arrow_forward_rounded),
            label: Text(
              _t(context, 'Projektübersicht öffnen', 'Open projects'),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _projectCards(List<CraftProject> projs) {
    return projs
        .map((project) => _ProjectCard(
              project: project,
              store: widget.store,
              materials: widget.materials,
              accent: Theme.of(context).colorScheme.primary,
              onDelete: widget.onProjectDeleted != null
                  ? () => widget.onProjectDeleted!(project)
                  : null,
              onStatusChanged: (project) =>
                  widget.onProjectStatusChanged?.call(project),
              onStepToggled: (project) => widget.onStepToggled?.call(project),
              onMaterialAssigned: widget.onMaterialAssigned,
            ))
        .toList();
  }
}

class _OverviewLayoutDialog extends StatefulWidget {
  const _OverviewLayoutDialog({required this.initial});

  final OverviewLayoutConfig initial;

  @override
  State<_OverviewLayoutDialog> createState() => _OverviewLayoutDialogState();
}

class _OverviewLayoutDialogState extends State<_OverviewLayoutDialog> {
  late final List<String> _order = List<String>.from(widget.initial.order);
  late final Set<String> _hidden = Set<String>.from(widget.initial.hidden);

  String _label(String id) {
    switch (id) {
      case 'actions':
        return 'Schnellaktionen';
      case 'projects':
        return 'Gerade in Arbeit';
      case 'summary':
        return 'Zusammenfassung';
      default:
        return id;
    }
  }

  void _move(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _order.length) return;
    setState(() {
      final item = _order.removeAt(index);
      _order.insert(target, item);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ansicht anpassen'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < _order.length; i++)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Checkbox(
                value: !_hidden.contains(_order[i]),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _hidden.remove(_order[i]);
                  } else {
                    _hidden.add(_order[i]);
                  }
                }),
              ),
              title: Text(_label(_order[i])),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_upward, size: 18),
                    onPressed: i > 0 ? () => _move(i, -1) : null,
                  ),
                  IconButton(
                    icon: const Icon(Icons.arrow_downward, size: 18),
                    onPressed:
                        i < _order.length - 1 ? () => _move(i, 1) : null,
                  ),
                ],
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(
            OverviewLayoutConfig(order: _order, hidden: _hidden),
          ),
          child: const Text('Speichern'),
        ),
      ],
    );
  }
}

class ProjectsPage extends StatefulWidget {
  const ProjectsPage({
    required this.onAction,
    required this.projects,
    required this.onProjectDeleted,
    required this.onProjectStatusChanged,
    required this.onStepToggled,
    required this.materials,
    required this.onMaterialAssigned,
    required this.store,
    this.currentUserId,
    this.onSyncNow,
    this.onProjectDuplicated,
    this.onSaveAsTemplate,
    super.key,
  });

  final ValueChanged<String> onAction;
  final List<CraftProject> projects;
  final Future<bool> Function(CraftProject) onProjectDeleted;
  final void Function(CraftProject) onProjectStatusChanged;
  final void Function(CraftProject) onStepToggled;
  final List<CraftMaterial> materials;
  final Future<void> Function(CraftProject) onMaterialAssigned;
  final ProjectStore store;
  final String? currentUserId;
  final VoidCallback? onSyncNow;
  final void Function(CraftProject)? onProjectDuplicated;
  final void Function(CraftProject)? onSaveAsTemplate;

  @override
  State<ProjectsPage> createState() => _ProjectsPageState();
}

class _ProjectsPageState extends State<ProjectsPage> {
  String _searchQuery = '';
  ProjectStatus? _statusFilter;
  String? _categoryFilter;
  String? _tagFilter;
  bool _tagsHovered = false;
  bool _tagsPinned = false;

  bool _canEditProject(CraftProject project) {
    final uid = widget.currentUserId;
    if (uid == null) return true;
    final hasAnyRole =
        widget.store.cloudSync.checkProjectPermission(project.id, uid, 'view');
    if (!hasAnyRole) return true;
    return widget.store.cloudSync
        .checkProjectPermission(project.id, uid, 'edit');
  }

  List<String> get _allTags {
    final set = <String>{};
    for (final p in widget.projects) {
      set.addAll(p.tags);
    }
    return set.toList()..sort();
  }

  List<CraftProject> get _filteredProjects {
    final q = _searchQuery.trim().toLowerCase();
    return widget.projects.where((p) {
      if (_statusFilter != null && p.status != _statusFilter) return false;
      if (_categoryFilter != null &&
          (p.category ?? 'Allgemein') != _categoryFilter) {
        return false;
      }
      if (_tagFilter != null && !p.tags.contains(_tagFilter)) return false;
      if (q.isNotEmpty) {
        final inTitle = p.title.toLowerCase().contains(q);
        final inCategory = (p.category ?? '').toLowerCase().contains(q);
        final inTags = p.tags.any((t) => t.toLowerCase().contains(q));
        if (!inTitle && !inCategory && !inTags) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredProjects;
    final tags = _allTags;
    final showTags = tags.isNotEmpty && (_tagsHovered || _tagsPinned);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderStrong =
        isDark ? Colors.white.withValues(alpha: 0.26) : _ink;
    final tagPastels = isDark
        ? const [
            Color(0xFF3E1824),
            Color(0xFF3A2A05),
            Color(0xFF08381A),
            Color(0xFF1A2847),
          ]
        : const [
            Color(0xFFFFD9DC),
            Color(0xFFFFDEA8),
            Color(0xFFC6FFC6),
            Color(0xFFDAE1FF),
          ];

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 96),
      child: Column(
        children: [
          // Filter- & Hashtag-Block scrollt mit (nur Bastelbuch-AppBar bleibt oben)
          MouseRegion(
          onEnter: (_) => setState(() => _tagsHovered = true),
          onExit: (_) => setState(() => _tagsHovered = false),
          child: Material(
            color: isDark ? scheme.surface : Colors.white,
            elevation: 0,
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: borderStrong,
                    width: 2,
                  ),
                ),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 940),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final titleRow = Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    _t(context, 'Projekte', 'Projects'),
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineMedium
                                        ?.copyWith(fontWeight: FontWeight.w900),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _ink,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: borderStrong,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Text(
                                    '${filtered.length}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w900,
                                      fontFeatures: [
                                        FontFeature.tabularFigures()
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            );

                            final actionButtons = <Widget>[
                              if (widget.onSyncNow != null &&
                                  widget.store.syncEnabled &&
                                  widget.store.cloudSync.isConfigured)
                                OutlinedButton.icon(
                                  onPressed: widget.onSyncNow,
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                  ),
                                  icon: const Icon(Icons.sync_rounded, size: 18),
                                  label: Text(
                                      _t(context, 'Synchronisieren', 'Sync')),
                                ),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    widget.onAction('Per Projekt-Code'),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                ),
                                icon: const Icon(Icons.key_rounded, size: 18),
                                label: Text(
                                    _t(context, 'Code-Import', 'Code Import')),
                              ),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: const Color(0xFFFFB800),
                                  foregroundColor: _ink,
                                  side: BorderSide(color: borderStrong, width: 2),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                ),
                                onPressed: () => widget.onAction('Aus GitHub'),
                                icon: const Icon(Icons.code_rounded, size: 18),
                                label: Text(_t(
                                    context, 'GitHub Import', 'GitHub Import')),
                              ),
                            ];

                            if (constraints.maxWidth >= 640) {
                              return Row(
                                children: [
                                  Expanded(child: titleRow),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: actionButtons,
                                  ),
                                ],
                              );
                            }

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                titleRow,
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: actionButtons,
                                ),
                              ],
                            );
                          },
                        ),
                        if (widget.projects.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          // Status-Segmentierung + kompakter #Tags-Trigger
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                if (tags.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: FilterChip(
                                      avatar: Icon(
                                        Icons.tag_rounded,
                                        size: 16,
                                        color: showTags
                                            ? Colors.white
                                            : (isDark ? Colors.white70 : _ink),
                                      ),
                                      label: Text(
                                        _tagFilter != null
                                            ? '#$_tagFilter'
                                            : '# Tags (${tags.length})',
                                      ),
                                      selected: showTags,
                                      selectedColor: scheme.primary,
                                      backgroundColor: isDark
                                          ? scheme.surface
                                          : const Color(0xFFFFDEA8),
                                      side: BorderSide(
                                        color: borderStrong,
                                        width: 2,
                                      ),
                                      onSelected: (_) => setState(
                                        () => _tagsPinned = !_tagsPinned,
                                      ),
                                    ),
                                  ),
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: ChoiceChip(
                                    label: Text(_t(context, 'Alle', 'All')),
                                    selected: _statusFilter == null,
                                    selectedColor: scheme.primary,
                                    checkmarkColor: Colors.white,
                                    labelStyle: TextStyle(
                                      color: _statusFilter == null
                                          ? Colors.white
                                          : (isDark ? Colors.white : _ink),
                                      fontWeight: FontWeight.w800,
                                    ),
                                    side: BorderSide(
                                      color: borderStrong,
                                      width: 2,
                                    ),
                                    onSelected: (_) =>
                                        setState(() => _statusFilter = null),
                                  ),
                                ),
                                ...ProjectStatus.values.map(
                                  (s) {
                                    final selected = _statusFilter == s;
                                    final selBg = _statusBgColor(s);
                                    final selFg = _statusFgColor(s);
                                    return Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: ChoiceChip(
                                        label: Text(_statusLabel(context, s)),
                                        selected: selected,
                                        selectedColor: selBg,
                                        checkmarkColor: selFg,
                                        labelStyle: TextStyle(
                                          color: selected
                                              ? selFg
                                              : (isDark ? Colors.white : _ink),
                                          fontWeight: FontWeight.w800,
                                        ),
                                        side: BorderSide(
                                          color: borderStrong,
                                          width: 2,
                                        ),
                                        onSelected: (sel) => setState(
                                            () => _statusFilter = sel ? s : null),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final searchField = TextField(
                                decoration: InputDecoration(
                                  prefixIcon: const Icon(Icons.search),
                                  hintText: _t(
                                    context,
                                    'Suche nach Titel, Kategorie oder Tag…',
                                    'Search by title, category, or tag…',
                                  ),
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                ),
                                onChanged: (v) =>
                                    setState(() => _searchQuery = v),
                              );
                              final catField = DropdownButtonFormField<String?>(
                                initialValue: widget
                                        .store.customization.categories
                                        .contains(_categoryFilter)
                                    ? _categoryFilter
                                    : null,
                                decoration: InputDecoration(
                                  labelText:
                                      _t(context, 'Kategorie', 'Category'),
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: [
                                  DropdownMenuItem<String?>(
                                    value: null,
                                    child: Text(_t(context, 'Alle', 'All')),
                                  ),
                                  ...widget.store.customization.categories.map(
                                    (c) => DropdownMenuItem<String?>(
                                      value: c,
                                      child: Text(c),
                                    ),
                                  ),
                                ],
                                onChanged: (v) =>
                                    setState(() => _categoryFilter = v),
                              );
                              if (constraints.maxWidth >= 560) {
                                return Row(
                                  children: [
                                    Expanded(flex: 3, child: searchField),
                                    const SizedBox(width: 10),
                                    Expanded(flex: 2, child: catField),
                                  ],
                                );
                              }
                              return Column(
                                children: [
                                  searchField,
                                  const SizedBox(height: 8),
                                  catField,
                                ],
                              );
                            },
                          ),
                          // Auto-Hide Hashtags: blenden sich bei Maus-Hover oder Tipp ein
                          AnimatedSize(
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.topLeft,
                            child: showTags
                                ? Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: tags.asMap().entries.map(
                                        (entry) {
                                          final tag = entry.value;
                                          final sel = _tagFilter == tag;
                                          final bg = tagPastels[
                                              entry.key % tagPastels.length];
                                          return FilterChip(
                                            label: Text('#$tag'),
                                            selected: sel,
                                            backgroundColor: bg,
                                            selectedColor: scheme.primary,
                                            checkmarkColor: Colors.white,
                                            labelStyle: TextStyle(
                                              color: sel
                                                  ? Colors.white
                                                  : (isDark
                                                      ? Colors.white
                                                      : _ink),
                                              fontWeight: FontWeight.w800,
                                              fontSize: 12,
                                            ),
                                            side: BorderSide(
                                              color: borderStrong,
                                              width: 1.8,
                                            ),
                                            onSelected: (selected) => setState(
                                              () {
                                                _tagFilter =
                                                    selected ? tag : null;
                                                _tagsPinned = false;
                                                _tagsHovered = false;
                                              },
                                            ),
                                          );
                                        },
                                      ).toList(),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
          // Scrollbare Projektliste direkt darunter (im gemeinsamen Scroll)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 940),
                child: filtered.isEmpty && widget.projects.isNotEmpty
                    ? Text(
                        _t(
                          context,
                          'Keine Projekte passen zu den Filtern.',
                          'No projects match the current filters.',
                        ),
                        style: const TextStyle(color: _muted),
                      )
                    : _ResponsiveProjectGrid(cards: _projectCards(filtered)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _projectCards(List<CraftProject> projs) {
    return projs.map((project) {
      final canEdit = _canEditProject(project);
      return _ProjectCard(
        project: project,
        store: widget.store,
        materials: widget.materials,
        accent: Theme.of(context).colorScheme.primary,
        onDelete: canEdit ? () => widget.onProjectDeleted(project) : null,
        onStatusChanged: (project) => widget.onProjectStatusChanged(project),
        onStepToggled: (project) => widget.onStepToggled(project),
        onMaterialAssigned: (updated) async =>
            widget.onMaterialAssigned(updated),
        onDuplicate: widget.onProjectDuplicated != null
            ? () => widget.onProjectDuplicated!(project)
            : null,
        onSaveAsTemplate: widget.onSaveAsTemplate != null
            ? () => widget.onSaveAsTemplate!(project)
            : null,
      );
    }).toList();
  }
}

class InventoryPage extends StatefulWidget {
  const InventoryPage({
    required this.store,
    required this.projects,
    required this.materials,
    required this.onMaterialAdded,
    required this.onMaterialDeleted,
    required this.onMaterialEdited,
    this.currentUserId,
    this.categories = _craftCategories,
    this.units = _commonUnits,
    super.key,
  });

  final MaterialStore store;
  final List<CraftProject> projects;
  final List<CraftMaterial> materials;
  final void Function(CraftMaterial) onMaterialAdded;
  final void Function(CraftMaterial) onMaterialDeleted;
  final void Function(CraftMaterial) onMaterialEdited;
  final String? currentUserId;
  final List<String> categories;
  final List<String> units;

  bool get _canEdit => true;

  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> {
  String? _categoryFilter;
  bool _groupByLocation = false;

  @override
  void initState() {
    super.initState();
  }

  List<CraftMaterial> get _filteredMaterials {
    final all = widget.materials;
    if (_categoryFilter == null) return all;
    return all.where((m) => m.category == _categoryFilter).toList();
  }

  Future<void> _showAddMaterialDialog() async {
    final result = await showDialog<CraftMaterial>(
      context: context,
      builder: (_) => _MaterialEditorDialog(
        title: 'Material hinzufügen',
        buttonText: 'Hinzufügen',
        categories: widget.categories,
        units: widget.units,
      ),
    );
    if (result != null) {
      widget.onMaterialAdded(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _PageFrame(
      children: [
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                _t(context, 'Materialvorrat', 'Material inventory'),
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            OutlinedButton.icon(
              onPressed: _showAddMaterialDialog,
              icon: const Icon(Icons.add_rounded),
              label: Text(_t(context, 'Material hinzufügen', 'Add material')),
            ),
          ],
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String?>(
          initialValue: widget.categories.contains(_categoryFilter)
              ? _categoryFilter
              : null,
          decoration: InputDecoration(
            labelText: _t(context, 'Nach Kategorie filtern', 'Filter by category'),
            border: const OutlineInputBorder(),
          ),
          items: [
            DropdownMenuItem<String?>(
              value: null,
              child: Text(_t(context, 'Alle', 'All')),
            ),
            ...widget.categories.map(
              (c) => DropdownMenuItem<String?>(value: c, child: Text(c)),
            ),
          ],
          onChanged: (v) => setState(() => _categoryFilter = v),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilterChip(
            avatar: const Icon(Icons.location_on_outlined, size: 16),
            label: Text(_t(context, 'Nach Lagerort gruppieren', 'Group by location')),
            selected: _groupByLocation,
            onSelected: (v) => setState(() => _groupByLocation = v),
          ),
        ),
        const SizedBox(height: 12),
        if (_filteredMaterials.isEmpty)
          _EmptyStateCard(
            icon: Icons.inventory_2_outlined,
            title: _t(
              context,
              'Noch keine Materialien erfasst. Füge welche hinzu!',
              'No materials yet. Add some!',
            ),
          )
        else if (_groupByLocation) ...[
          for (final entry in _groupedByLocation(_filteredMaterials).entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 6),
              child: Row(
                children: [
                  const Icon(Icons.inventory_rounded, size: 16, color: _muted),
                  const SizedBox(width: 6),
                  Text(
                    entry.key,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(color: _muted),
                  ),
                ],
              ),
            ),
            ...entry.value.map((material) {
              final reserved = widget.projects.fold<double>(
                0,
                (sum, p) => sum +
                    p.materials
                        .where((u) => u.materialId == material.id)
                        .fold<double>(0, (s, u) => s + u.quantity),
              );
              return _StockRow(
                material: material,
                reserved: reserved,
                onEdit: widget._canEdit
                    ? () => _showEditMaterialDialog(material)
                    : null,
                onDelete: widget._canEdit
                    ? () => widget.onMaterialDeleted(material)
                    : null,
              );
            }),
          ],
        ] else
          ..._filteredMaterials.map((material) {
            final reserved = widget.projects.fold<double>(
              0,
              (sum, p) => sum +
                  p.materials
                      .where((u) => u.materialId == material.id)
                      .fold<double>(0, (s, u) => s + u.quantity),
            );
            return _StockRow(
              material: material,
              reserved: reserved,
              onEdit: widget._canEdit
                  ? () => _showEditMaterialDialog(material)
                  : null,
              onDelete: widget._canEdit
                  ? () => widget.onMaterialDeleted(material)
                  : null,
            );
          }),
      ],
    );
  }

  Map<String, List<CraftMaterial>> _groupedByLocation(
    List<CraftMaterial> items,
  ) {
    final grouped = <String, List<CraftMaterial>>{};
    for (final m in items) {
      final loc = m.location.trim().isEmpty || m.location.trim() == '-'
          ? _t(context, 'Ohne Lagerort', 'No location')
          : m.location.trim();
      grouped.putIfAbsent(loc, () => []).add(m);
    }
    return grouped;
  }

  Future<void> _showEditMaterialDialog(CraftMaterial material) async {
    final result = await showDialog<CraftMaterial>(
      context: context,
      builder: (_) => _MaterialEditorDialog(
        title: 'Material bearbeiten',
        buttonText: 'Speichern',
        initial: material,
        categories: widget.categories,
        units: widget.units,
      ),
    );
    if (result != null) {
      widget.onMaterialEdited(result);
    }
  }
}

/// Shared editor dialog for adding and editing materials, with category
/// dropdown and photo picker.
class _MaterialEditorDialog extends StatefulWidget {
  const _MaterialEditorDialog({
    required this.title,
    required this.buttonText,
    this.initial,
    this.categories = _craftCategories,
    this.units = _commonUnits,
  });

  final String title;
  final String buttonText;
  final CraftMaterial? initial;
  final List<String> categories;
  final List<String> units;

  @override
  State<_MaterialEditorDialog> createState() => _MaterialEditorDialogState();
}

class _MaterialEditorDialogState extends State<_MaterialEditorDialog> {
  late final nameController = TextEditingController();
  late final quantityController = TextEditingController();
  late final minStockController = TextEditingController();
  late final unitPriceController = TextEditingController();
  late final unitController = TextEditingController(text: 'Stk.');
  late final locationController = TextEditingController();
  late final colorController = TextEditingController();
  late final sizeController = TextEditingController();
  late final brandController = TextEditingController();
  late String category = 'Allgemein';
  File? photo;
  String? photoPath;

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    nameController.text = i?.name ?? '';
    quantityController.text = i?.quantity.toString() ?? '';
    minStockController.text = i?.minimumStock?.toString() ?? '';
    unitPriceController.text = i?.unitPrice?.toString() ?? '';
    unitController.text = i?.unit ?? 'Stk.';
    locationController.text = i?.location ?? '';
    colorController.text = i?.color ?? '';
    sizeController.text = i?.size ?? '';
    brandController.text = i?.brand ?? '';
    category = i?.category ?? 'Allgemein';
    photoPath = i?.photoPath;
  }

  @override
  void dispose() {
    nameController.dispose();
    quantityController.dispose();
    minStockController.dispose();
    unitPriceController.dispose();
    unitController.dispose();
    locationController.dispose();
    colorController.dispose();
    sizeController.dispose();
    brandController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked != null) {
      setState(() {
        photo = File(picked.path);
        photoPath = picked.path;
      });
    }
  }

  CraftMaterial _buildResult(String id) {
    return CraftMaterial(
      id: id,
      name: nameController.text.trim(),
      quantity: double.tryParse(quantityController.text.trim()) ?? 0,
      unit: unitController.text.trim().isEmpty ? 'Stk.' : unitController.text.trim(),
      location: locationController.text.trim().isEmpty
          ? '-'
          : locationController.text.trim(),
      category: category.isEmpty ? null : category,
      color: colorController.text.trim().isEmpty
          ? null
          : colorController.text.trim(),
      size: sizeController.text.trim().isEmpty
          ? null
          : sizeController.text.trim(),
      brand: brandController.text.trim().isEmpty
          ? null
          : brandController.text.trim(),
      photoPath: photoPath ?? widget.initial?.photoPath,
      deviceId: widget.initial?.deviceId,
      updatedAt: DateTime.now(),
      minimumStock: double.tryParse(minStockController.text.trim()),
      unitPrice: double.tryParse(
        unitPriceController.text.trim().replaceAll(',', '.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'z. B. Eichenholz, 20 mm',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: quantityController,
              decoration: const InputDecoration(
                labelText: 'Menge',
                hintText: 'z. B. 2.4',
              ),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: minStockController,
              decoration: const InputDecoration(
                labelText: 'Mindestbestand (optional)',
                hintText: 'z. B. 2',
              ),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: unitPriceController,
              decoration: const InputDecoration(
                labelText: 'Preis / Einheit (€, optional)',
                hintText: 'z. B. 4.50',
              ),
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: unitController,
              decoration: const InputDecoration(
                labelText: 'Einheit',
                hintText: 'z. B. m, Stk., kg',
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: widget.units
                  .map(
                    (u) => ChoiceChip(
                      label: Text(u, style: const TextStyle(fontSize: 11)),
                      selected: unitController.text.trim() == u,
                      onSelected: (_) =>
                          setState(() => unitController.text = u),
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: locationController,
              decoration: const InputDecoration(
                labelText: 'Aufbewahrungsort',
                hintText: 'z. B. Werkstatt · Regal 2',
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: widget.categories.contains(category)
                  ? category
                  : widget.categories.first,
              decoration: const InputDecoration(labelText: 'Kategorie'),
              items: widget.categories
                  .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                  .toList(),
              onChanged: (v) =>
                  setState(() => category = v ?? widget.categories.first),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: colorController,
              decoration: const InputDecoration(
                labelText: 'Farbe (optional)',
                hintText: 'z. B. natur, schwarz',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: sizeController,
              decoration: const InputDecoration(
                labelText: 'Größe (optional)',
                hintText: 'z. B. 20 x 40 cm',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: brandController,
              decoration: const InputDecoration(
                labelText: 'Marke (optional)',
                hintText: 'z. B. Bosch, Gütermann',
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _pickImage,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Foto auswählen'),
                ),
                const SizedBox(width: 12),
                if (photo != null)
                  Expanded(
                    child: Text(
                      photo!.path.split('/').last,
                      style: const TextStyle(fontSize: 11, color: _muted),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
            if (widget.initial?.photoPath != null)
              const SizedBox(height: 8),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        TextButton(
          onPressed: () {
            final name = nameController.text.trim();
            if (name.isEmpty) return;
            final id = widget.initial?.id ??
                DateTime.now().millisecondsSinceEpoch.toString();
            Navigator.of(context).pop(_buildResult(id));
          },
          child: Text(widget.buttonText),
        ),
      ],
    );
  }
}

class ShoppingPage extends StatefulWidget {
  const ShoppingPage({
    required this.projects,
    required this.materials,
    this.statuses = const {},
    this.onConfirmPurchase,
    this.onCancelPurchase,
    super.key,
  });

  final List<CraftProject> projects;
  final List<CraftMaterial> materials;
  final Map<String, ShoppingItemStatus> statuses;
  final Future<void> Function(ShoppingItem item, double boughtQuantity)?
      onConfirmPurchase;
  final Future<void> Function(ShoppingItem item)? onCancelPurchase;

  @override
  State<ShoppingPage> createState() => _ShoppingPageState();
}

class _ShoppingPageState extends State<ShoppingPage> {
  final Map<String, ShoppingItemStatus> _localStatusFallback = {};

  ShoppingItemStatus _statusFor(ShoppingItem item) {
    return widget.statuses[item.material.id] ??
        _localStatusFallback[item.material.id] ??
        item.status;
  }

  Future<void> _handleConfirm(ShoppingItem item) async {
    final qty = await showDialog<double>(
      context: context,
      builder: (_) => _ConfirmPurchaseDialog(item: item),
    );
    if (qty == null || qty <= 0) return;
    if (widget.onConfirmPurchase != null) {
      await widget.onConfirmPurchase!(item, qty);
    } else if (mounted) {
      setState(() {
        _localStatusFallback[item.material.id] = ShoppingItemStatus.confirmed;
      });
    }
  }

  Future<void> _handleCancel(ShoppingItem item) async {
    if (widget.onCancelPurchase != null) {
      await widget.onCancelPurchase!(item);
    } else if (mounted) {
      setState(() {
        _localStatusFallback[item.material.id] = ShoppingItemStatus.cancelled;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = MaterialStore();
    final list = store.shoppingList(
        projects: widget.projects, materials: widget.materials);
    final pendingCost = list
        .where((item) => _statusFor(item) == ShoppingItemStatus.pending)
        .fold<double>(0.0, (sum, item) => sum + (item.estimatedCost ?? 0.0));
    final pricedCount = list
        .where((item) =>
            _statusFor(item) == ShoppingItemStatus.pending &&
            item.estimatedCost != null)
        .length;

    return _PageFrame(
      children: [
        const SizedBox(height: 10),
        Text(_t(context, 'Einkaufsliste', 'Shopping list'),
            style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 6),
        Text(_t(
          context,
          'Fehlmengen aus deinen Projekten, nach Material gebündelt.',
          'Shortfalls across your projects, grouped by material.',
        )),
        if (pricedCount > 0) ...[
          const SizedBox(height: 14),
          _SummaryCard(
            icon: Icons.calculate_outlined,
            title: _t(context, 'Geschätzte Restkosten', 'Estimated remaining cost'),
            value: '${pendingCost.toStringAsFixed(2)} €',
            detail: _t(
              context,
              'Basierend auf $pricedCount Positionen mit hinterlegtem Stückpreis',
              'Based on $pricedCount items with unit price',
            ),
            tint: Theme.of(context).colorScheme.primaryContainer,
          ),
        ],
        const SizedBox(height: 18),
        if (list.isEmpty)
          _EmptyStateCard(
            icon: Icons.check_circle_outline_rounded,
            title: _t(
              context,
              'Alles da. Keine fehlenden Materialien.',
              'All stocked. No missing materials.',
            ),
          )
        else
          ...list.map((item) {
            final status = _statusFor(item);
            final costSuffix = item.estimatedCost != null
                ? ' · ~${item.estimatedCost!.toStringAsFixed(2)} €'
                : '';
            return _ShoppingRow(
              name: item.material.name.isNotEmpty
                  ? item.material.name
                  : _t(context, 'Unbekanntes Material', 'Unknown material'),
              amount:
                  '${item.missing.toStringAsFixed(0)} ${item.material.unit} ${_t(context, 'fehlen', 'missing')}$costSuffix',
              status: status,
              onConfirm: () => _handleConfirm(item),
              onCancel: () => _handleCancel(item),
            );
          }),
      ],
    );
  }
}

class _ConfirmPurchaseDialog extends StatefulWidget {
  const _ConfirmPurchaseDialog({required this.item});

  final ShoppingItem item;

  @override
  State<_ConfirmPurchaseDialog> createState() => _ConfirmPurchaseDialogState();
}

class _ConfirmPurchaseDialogState extends State<_ConfirmPurchaseDialog> {
  late final TextEditingController _qtyController;

  @override
  void initState() {
    super.initState();
    final missing = widget.item.missing;
    _qtyController = TextEditingController(
      text: missing.truncateToDouble() == missing
          ? missing.toStringAsFixed(0)
          : missing.toString(),
    );
  }

  @override
  void dispose() {
    _qtyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.item.material.name.isNotEmpty
        ? widget.item.material.name
        : 'Material';
    return AlertDialog(
      title: Text('Einkauf bestätigen: $name'),
      content: TextField(
        controller: _qtyController,
        decoration: InputDecoration(
          labelText: 'Gekaufte Menge (${widget.item.material.unit})',
          border: const OutlineInputBorder(),
        ),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        TextButton(
          onPressed: () {
            final qty = double.tryParse(
                  _qtyController.text.trim().replaceAll(',', '.'),
                ) ??
                0;
            if (qty > 0) {
              Navigator.of(context).pop(qty);
            }
          },
          child: const Text('In Vorrat übernehmen'),
        ),
      ],
    );
  }
}

class _ConflictResolutionDialog extends StatefulWidget {
  const _ConflictResolutionDialog({required this.conflicts});

  final List<ProjectConflict> conflicts;

  @override
  State<_ConflictResolutionDialog> createState() =>
      _ConflictResolutionDialogState();
}

class _ConflictResolutionDialogState extends State<_ConflictResolutionDialog> {
  late final Map<String, bool> _keepLocal = {
    for (final c in widget.conflicts) c.local.id: true,
  };

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Sync-Konflikte lösen'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Folgende Projekte wurden auf mehreren Geräten geändert. '
                'Wähle jeweils die gewünschte Version:',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              for (final c in widget.conflicts)
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.local.title,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Lokal: ${c.local.status.label} (${c.local.steps.length} Schritte)',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        Text(
                          'Cloud: ${c.cloud.status.label} (${c.cloud.steps.length} Schritte)',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 8),
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(value: true, label: Text('Lokal')),
                            ButtonSegment(value: false, label: Text('Cloud')),
                          ],
                          selected: {_keepLocal[c.local.id] ?? true},
                          onSelectionChanged: (sel) => setState(
                            () => _keepLocal[c.local.id] = sel.first,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_keepLocal),
          child: const Text('Übernehmen'),
        ),
      ],
    );
  }
}

class TemplatePage extends StatelessWidget {
  const TemplatePage({
    required this.store,
    required this.templates,
    required this.onTemplateAdded,
    required this.onTemplateDeleted,
    required this.onProjectFromTemplate,
    this.materials = const [],
    this.onTemplateEdited,
    super.key,
  });

  final TemplateStore store;
  final List<ProjectTemplate> templates;
  final List<CraftMaterial> materials;
  final void Function(ProjectTemplate) onTemplateAdded;
  final void Function(ProjectTemplate)? onTemplateEdited;
  final void Function(String) onTemplateDeleted;
  final void Function(ProjectTemplate) onProjectFromTemplate;

  @override
  Widget build(BuildContext context) {
    return _PageFrame(
      children: [
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                _t(context, 'Vorlagen', 'Templates'),
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => _showTemplateEditorDialog(context, null),
              icon: const Icon(Icons.add_rounded),
              label: Text(_t(context, 'Vorlage anlegen', 'New template')),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          _t(
            context,
            'Gespeicherte Projekt-Vorlagen mit Schritten und Materialien.',
            'Saved project templates with steps and materials.',
          ),
        ),
        const SizedBox(height: 18),
        if (templates.isEmpty)
          Text(
            _t(
              context,
              'Noch keine Vorlagen vorhanden. Lege eine an!',
              'No templates yet. Create one!',
            ),
            style: const TextStyle(color: _muted),
          )
        else
          ...templates.map((template) => _TemplateRow(
                template: template,
                onEdit: onTemplateEdited != null
                    ? () => _showTemplateEditorDialog(context, template)
                    : null,
                onDelete: () => onTemplateDeleted(template.id),
                onCreateProject: () => onProjectFromTemplate(template),
              )),
      ],
    );
  }

  Future<void> _showTemplateEditorDialog(
    BuildContext context,
    ProjectTemplate? initial,
  ) async {
    final result = await showDialog<ProjectTemplate>(
      context: context,
      builder: (_) => _TemplateEditorDialog(
        initial: initial,
        materials: materials,
        categories: _craftCategories,
      ),
    );
    if (result == null) return;
    if (initial == null) {
      onTemplateAdded(result);
    } else {
      onTemplateEdited?.call(result);
    }
  }
}

class _TemplateEditorDialog extends StatefulWidget {
  const _TemplateEditorDialog({
    required this.materials,
    this.initial,
    this.categories = _craftCategories,
  });

  final ProjectTemplate? initial;
  final List<CraftMaterial> materials;
  final List<String> categories;

  @override
  State<_TemplateEditorDialog> createState() => _TemplateEditorDialogState();
}

class _TemplateEditorDialogState extends State<_TemplateEditorDialog> {
  late final TextEditingController _nameController =
      TextEditingController(text: widget.initial?.name ?? '');
  final TextEditingController _stepController = TextEditingController();
  final TextEditingController _matQtyController =
      TextEditingController(text: '1');
  late String _category = widget.initial?.category ?? 'Allgemein';
  late final List<ProjectStep> _steps =
      List<ProjectStep>.from(widget.initial?.steps ?? const []);
  late final List<ProjectMaterialUsage> _usages =
      List<ProjectMaterialUsage>.from(widget.initial?.materials ?? const []);
  String? _selectedMaterialId;

  @override
  void dispose() {
    _nameController.dispose();
    _stepController.dispose();
    _matQtyController.dispose();
    super.dispose();
  }

  void _addStep() {
    final title = _stepController.text.trim();
    if (title.isEmpty) return;
    setState(() {
      _steps.add(ProjectStep(title: title));
      _stepController.clear();
    });
  }

  void _addMaterial() {
    final matId = _selectedMaterialId;
    final qty = double.tryParse(
          _matQtyController.text.trim().replaceAll(',', '.'),
        ) ??
        0;
    if (matId == null || qty <= 0) return;
    setState(() {
      _usages.add(ProjectMaterialUsage(materialId: matId, quantity: qty));
      _selectedMaterialId = null;
      _matQtyController.text = '1';
    });
  }

  @override
  Widget build(BuildContext context) {
    final availableMaterials = widget.materials
        .where((m) => !_usages.any((u) => u.materialId == m.id))
        .toList();
    return AlertDialog(
      title: Text(
        widget.initial == null ? 'Vorlage anlegen' : 'Vorlage bearbeiten',
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: ([
                  ...widget.categories,
                  if (!widget.categories.contains(_category)) _category,
                ]).contains(_category)
                    ? _category
                    : widget.categories.first,
                decoration: const InputDecoration(labelText: 'Kategorie'),
                items: [
                  ...widget.categories,
                  if (!widget.categories.contains(_category)) _category,
                ]
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) =>
                    setState(() => _category = v ?? widget.categories.first),
              ),
              const SizedBox(height: 14),
              Text('Arbeitsschritte',
                  style: Theme.of(context).textTheme.titleMedium),
              for (var i = 0; i < _steps.length; i++)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(_steps[i].title),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline,
                        size: 18, color: Colors.red),
                    onPressed: () => setState(() => _steps.removeAt(i)),
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _stepController,
                      decoration: const InputDecoration(
                        hintText: 'Schritt hinzufügen…',
                        isDense: true,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline),
                    onPressed: _addStep,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text('Typische Materialien',
                  style: Theme.of(context).textTheme.titleMedium),
              for (var i = 0; i < _usages.length; i++)
                Builder(builder: (_) {
                  final u = _usages[i];
                  final mat = widget.materials
                      .where((m) => m.id == u.materialId)
                      .firstOrNull;
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(mat?.name ?? u.materialId),
                    subtitle: Text('${u.quantity} ${mat?.unit ?? ''}'),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline,
                          size: 18, color: Colors.red),
                      onPressed: () => setState(() => _usages.removeAt(i)),
                    ),
                  );
                }),
              if (availableMaterials.isNotEmpty)
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<String?>(
                        initialValue: _selectedMaterialId,
                        decoration: const InputDecoration(
                          hintText: 'Material',
                          isDense: true,
                        ),
                        items: availableMaterials
                            .map((m) => DropdownMenuItem<String?>(
                                  value: m.id,
                                  child: Text(m.name),
                                ))
                            .toList(),
                        onChanged: (v) =>
                            setState(() => _selectedMaterialId = v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _matQtyController,
                        decoration: const InputDecoration(
                          labelText: 'Menge',
                          isDense: true,
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: _addMaterial,
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: () {
            final name = _nameController.text.trim();
            if (name.isEmpty) return;
            Navigator.of(context).pop(ProjectTemplate(
              id: widget.initial?.id ??
                  DateTime.now().millisecondsSinceEpoch.toString(),
              name: name,
              category: _category,
              steps: _steps,
              materials: _usages,
              deviceId: widget.initial?.deviceId,
              updatedAt: DateTime.now(),
            ));
          },
          child: Text(widget.initial == null ? 'Erstellen' : 'Speichern'),
        ),
      ],
    );
  }
}

class _TemplateRow extends StatelessWidget {
  const _TemplateRow({
    required this.template,
    required this.onDelete,
    required this.onCreateProject,
    this.onEdit,
  });

  final ProjectTemplate template;
  final VoidCallback? onEdit;
  final VoidCallback onDelete;
  final VoidCallback onCreateProject;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        title: Text(template.name, style: Theme.of(context).textTheme.titleMedium),
        subtitle: Text(
          '${template.category} · ${template.steps.length} Schritte · ${template.materials.length} Materialien',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.play_circle_outline, color: _blue),
              tooltip: 'Projekt aus Vorlage erstellen',
              onPressed: onCreateProject,
            ),
            if (onEdit != null)
              IconButton(
                icon: const Icon(Icons.edit_outlined, color: _blue),
                tooltip: 'Vorlage bearbeiten',
                onPressed: onEdit,
              ),
            IconButton(
              icon: const Icon(Icons.delete, color: Colors.red),
              tooltip: 'Vorlage löschen',
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    required this.store,
    this.projects = const [],
    this.materials = const [],
    this.templates = const [],
    this.notificationService,
    this.onSyncNow,
    this.onImportBackup,
    this.onDeleteAccount,
    this.onReencryptWithNewKey,
    super.key,
  });

  final ProjectStore store;
  final List<CraftProject> projects;
  final List<CraftMaterial> materials;
  final List<ProjectTemplate> templates;
  final NotificationService? notificationService;
  final Future<void> Function()? onSyncNow;
  final Future<void> Function(BackupBundle bundle)? onImportBackup;
  final Future<void> Function()? onDeleteAccount;
  final Future<void> Function(String newKey)? onReencryptWithNewKey;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _isSignedIn = false;
  bool _otpSent = false;
  bool _isLoading = false;
  HttpServer? _localAuthServer;
  List<Map<String, dynamic>> _collaborators = [];
  String _loginEmail = '';
  String _loginPassword = '';
  String _otpCode = '';
  String _inviteEmail = '';
  String _inviteRole = 'view';
  String? _selectedProjectId;
  bool _shareMaterialMode = false;
  String? _selectedMaterialId;

  CloudSyncService get _sync => widget.store.cloudSync;

  String? get _activeTargetId {
    if (_shareMaterialMode) {
      if (_selectedMaterialId != null &&
          widget.materials.any((m) => m.id == _selectedMaterialId)) {
        return _selectedMaterialId;
      }
      return widget.materials.isNotEmpty ? widget.materials.first.id : null;
    }
    if (_selectedProjectId != null &&
        widget.projects.any((p) => p.id == _selectedProjectId)) {
      return _selectedProjectId;
    }
    return widget.projects.isNotEmpty ? widget.projects.first.id : null;
  }

  @override
  void initState() {
    super.initState();
    _checkSignedIn();
  }

  Future<void> _checkSignedIn() async {
    await _sync.restoreSession();
    final user = _sync.currentUser;
    if (mounted) {
      setState(() => _isSignedIn = user != null);
      if (user != null) {
        _loadCollaborators();
      }
    }
  }

  Future<void> _loadCollaborators() async {
    final targetId = _activeTargetId;
    if (!mounted || targetId == null) {
      if (mounted) setState(() => _collaborators = []);
      return;
    }
    setState(() => _isLoading = true);
    try {
      final perms = _shareMaterialMode
          ? await _sync.listMaterialPermissions(targetId)
          : await _sync.listProjectPermissions(targetId);
      if (mounted) {
        setState(() => _collaborators = perms);
      }
    } catch (_) {
      // Ignoriert – Collaborators bleiben leer
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _localAuthServer?.close(force: true);
    super.dispose();
  }

  Future<void> _startLocalAuthCallbackServer(String email) async {
    await _localAuthServer?.close(force: true);
    _localAuthServer = null;
    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 3000);
      _localAuthServer = server;
      unawaited(() async {
        await for (final req in server) {
          if (req.uri.path == '/auth-callback') {
            final ok = await _sync.verifyEmailOtp(email, req.uri.toString());
            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.html
              ..write(
                ok
                    ? '<html><body style="font-family:sans-serif;padding:32px"><h2>Bastelbuch angemeldet</h2><p>Du kannst dieses Fenster jetzt schließen und zur App zurückkehren.</p></body></html>'
                    : '<html><body style="font-family:sans-serif;padding:32px"><h2>Anmeldung fehlgeschlagen</h2><p>Bitte Link in der App einfügen.</p></body></html>',
              );
            await req.response.close();
            if (ok && mounted) {
              setState(() {
                _isSignedIn = true;
                _otpSent = false;
              });
              _loadCollaborators();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(_t(context, 'Erfolgreich angemeldet.', 'Signed in successfully.')),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
            await server.close(force: true);
            break;
          } else {
            // Supabase leitet auf http://localhost:3000/#access_token=... um;
            // Hash-Fragment per JS an /auth-callback weiterreichen.
            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.html
              ..write(
                '<html><body><script>if(location.hash){location.replace("/auth-callback?"+location.hash.substring(1));}else if(location.search){location.replace("/auth-callback"+location.search);}else{document.body.innerText="Kein Token gefunden.";}</script></body></html>',
              );
            await req.response.close();
          }
        }
      }());
    } catch (_) {
      // Port 3000 belegt – Nutzer kann den Link weiterhin manuell einfügen.
    }
  }

  Future<void> _signInWithPassword({required bool register}) async {
    final email = _loginEmail.trim();
    final password = _loginPassword;
    if (email.isEmpty || password.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _t(
              context,
              'Bitte E-Mail und Passwort (mind. 6 Zeichen) eingeben.',
              'Please enter email and password (min. 6 characters).',
            ),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    setState(() => _isLoading = true);
    final ok = register
        ? await _sync.signUpWithPassword(email, password)
        : await _sync.signInWithPassword(email, password);
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _isSignedIn = ok && _sync.currentUser != null;
      if (_isSignedIn) _otpSent = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _isSignedIn
              ? _t(context, 'Erfolgreich angemeldet.', 'Signed in successfully.')
              : _t(
                  context,
                  'Anmeldung fehlgeschlagen${_sync.lastAuthError != null ? ': ${_sync.lastAuthError}' : '.'}',
                  'Sign-in failed${_sync.lastAuthError != null ? ': ${_sync.lastAuthError}' : '.'}',
                ),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
    if (_isSignedIn) _loadCollaborators();
  }

  Future<void> _signIn() async {
    final email = _loginEmail.trim();
    if (email.isEmpty) return;
    setState(() => _isLoading = true);
    await _startLocalAuthCallbackServer(email);
    final ok = await _sync.signInWithMagicLink(email);
    if (mounted) {
      setState(() {
        _isLoading = false;
        if (ok) _otpSent = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? _t(
                    context,
                    'Code an $email gesendet. Bitte 6-stelligen Code unten eingeben.',
                    'Code sent to $email. Enter the 6-digit code below.',
                  )
                : _t(
                    context,
                    'Anmeldung fehlgeschlagen${_sync.lastAuthError != null ? ': ${_sync.lastAuthError}' : '.'}',
                    'Sign-in failed${_sync.lastAuthError != null ? ': ${_sync.lastAuthError}' : '.'}',
                  ),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _verifyOtp() async {
    final email = _loginEmail.trim();
    final code = _otpCode.trim();
    if (email.isEmpty || code.isEmpty) return;
    setState(() => _isLoading = true);
    final ok = await _sync.verifyEmailOtp(email, code);
    if (mounted) {
      setState(() {
        _isLoading = false;
        _isSignedIn = ok && _sync.currentUser != null;
        if (_isSignedIn) _otpSent = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isSignedIn
                ? _t(context, 'Erfolgreich angemeldet.', 'Signed in successfully.')
                : _t(
                    context,
                    'Ungültiger oder abgelaufener Code${_sync.lastAuthError != null ? ': ${_sync.lastAuthError}' : '.'}',
                    'Invalid or expired code${_sync.lastAuthError != null ? ': ${_sync.lastAuthError}' : '.'}',
                  ),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      if (_isSignedIn) _loadCollaborators();
    }
  }

  Future<void> _inviteCollaborator() async {
    final email = _inviteEmail.trim();
    final targetId = _activeTargetId;
    if (email.isEmpty || targetId == null) return;
    setState(() => _isLoading = true);
    if (_shareMaterialMode) {
      final role = _inviteRole == 'edit' ? 'edit' : 'view';
      await _sync.grantMaterialPermission(targetId, email, role);
    } else {
      await _sync.grantProjectPermission(targetId, email, _inviteRole);
    }
    if (mounted) {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Freigabe für $email gespeichert.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _loadCollaborators();
    }
  }

  Future<void> _signOut() async {
    await _sync.signOut();
    if (mounted) {
      setState(() {
        _isSignedIn = false;
        _collaborators = [];
      });
    }
  }

  Future<void> _revoke(String userId) async {
    final targetId = _activeTargetId;
    if (targetId == null) return;
    if (_shareMaterialMode) {
      await _sync.revokeMaterialPermission(targetId, userId);
    } else {
      await _sync.revokeProjectPermission(targetId, userId);
    }
    await _loadCollaborators();
  }

  String _roleLabel(String role) {
    switch (role) {
      case 'view':
        return 'Ansehen';
      case 'comment':
        return 'Kommentieren';
      case 'edit':
        return 'Bearbeiten';
      default:
        return role;
    }
  }

  bool get configured => _sync.isConfigured;

  @override
  Widget build(BuildContext context) {
    final sync = widget.store.syncEnabled;
    final theme = widget.store.themeMode;
    final language = widget.store.getLanguageCode();
    final languageLabel = language == 'en' ? 'English' : 'Deutsch';
    final notifications = widget.store.getNotificationsEnabled();

    return _PageFrame(
      children: [
        const SizedBox(height: 10),
        Text(
          _t(context, 'Einstellungen', 'Settings'),
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<ThemeMode>(
          decoration: InputDecoration(
            labelText: _t(context, 'Erscheinungsbild', 'Appearance'),
            border: const OutlineInputBorder(),
          ),
          initialValue: theme,
          items: ThemeMode.values
              .map((m) => DropdownMenuItem(
                    value: m,
                    child: Text(_themeLabel(context, m)),
                  ))
              .toList(),
          onChanged: (m) async {
            if (m == null) return;
            await widget.store.setThemeMode(m);
            setState(() {});
          },
        ),
        const SizedBox(height: 12),
        _PalettePickerCard(
          store: widget.store,
          onChanged: () {
            if (mounted) setState(() {});
          },
        ),
        const SizedBox(height: 12),
        _WorkspaceCustomizationCard(
          store: widget.store,
          onChanged: () {
            if (mounted) setState(() {});
          },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          decoration: InputDecoration(
            labelText: _t(context, 'Sprache', 'Language'),
            border: const OutlineInputBorder(),
          ),
          initialValue: language,
          items: const [
            'Deutsch',
            'English',
          ].map((l) => DropdownMenuItem(
                value: l == 'Deutsch' ? 'de' : 'en',
                child: Text(l),
              ))
              .toList(),
          onChanged: (code) async {
            if (code == null) return;
            await widget.store.setLanguageCode(code);
            setState(() {});
          },
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          title: Text(_t(
            context,
            'Erinnerungen & Benachrichtigungen',
            'Reminders & notifications',
          )),
          subtitle: Text(_t(
            context,
            'Fällige Schritte, überfällige Projekte und Material unter Minimum',
            'Due steps, overdue projects, and low inventory alerts',
          )),
          value: notifications,
          onChanged: (enabled) async {
            await widget.store.setNotificationsEnabled(enabled);
            if (widget.notificationService != null) {
              if (enabled) {
                await widget.notificationService!.requestPermissions();
                await widget.notificationService!.checkAndNotifyTriggers(
                  projects: widget.projects,
                  materials: widget.materials,
                );
                await widget.notificationService!.scheduleDailyReminder();
              } else {
                await widget.notificationService!.cancelAll();
              }
            }
            if (mounted) setState(() {});
          },
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          title: Text(_t(context, 'Cloud-Synchronisation', 'Cloud sync')),
          subtitle: Text(sync
              ? _t(
                  context,
                  'Aktiv (Supabase) – Projekte werden synchronisiert.',
                  'Active (Supabase) – projects are synchronized.',
                )
              : _t(
                  context,
                  'Aus – lokale Speicherung nur.',
                  'Off – local storage only.',
                )),
          value: sync,
          onChanged: (enabled) async {
            await widget.store.setSyncEnabled(enabled);
            setState(() {});
          },
        ),
        if (sync && widget.onSyncNow != null && configured) ...[
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: widget.onSyncNow,
              icon: const Icon(Icons.sync_rounded),
              label: Text(
                'Jetzt synchronisieren (${widget.store.changeHistory.length} Journal-Einträge)',
              ),
            ),
          ),
        ],
        const SizedBox(height: 8),
        RecoveryKeyManager(
          store: widget.store,
          onReencryptWithNewKey: widget.onReencryptWithNewKey,
        ),
        const SizedBox(height: 16),
        // ── Freigaben & Berechtigungen ──────────────────────────────
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.share_outlined, color: _blue),
                    const SizedBox(width: 8),
                    Text(
                      _t(context, 'Cloud-Konto & Freigaben', 'Cloud account & sharing'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (!configured)
                  _SettingRow(
                    icon: Icons.cloud_off_outlined,
                    title: 'Cloud-Sync nicht konfiguriert',
                    detail: 'Supabase URL und Anon-Key beim Start übergeben.',
                  ),
                if (configured) ...[
                  if (!_isSignedIn)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Angemeldet als: niemand',
                          style: TextStyle(fontSize: 12, color: _muted),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          decoration: InputDecoration(
                            labelText: _t(context, 'E-Mail-Adresse', 'Email address'),
                            border: const OutlineInputBorder(),
                          ),
                          onChanged: (v) => _loginEmail = v,
                          keyboardType: TextInputType.emailAddress,
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          decoration: InputDecoration(
                            labelText: _t(context, 'Passwort (mind. 6 Zeichen)', 'Password (min. 6 chars)'),
                            border: const OutlineInputBorder(),
                          ),
                          obscureText: true,
                          onChanged: (v) => _loginPassword = v,
                        ),
                        const SizedBox(height: 10),
                        if (_isLoading)
                          const Center(
                            child: Padding(
                              padding: EdgeInsets.all(6),
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        else
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilledButton.icon(
                                onPressed: () =>
                                    _signInWithPassword(register: false),
                                icon: const Icon(Icons.login_rounded, size: 18),
                                label: Text(_t(context, 'Anmelden', 'Sign in')),
                              ),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    _signInWithPassword(register: true),
                                icon: const Icon(Icons.person_add_outlined,
                                    size: 18),
                                label: Text(
                                    _t(context, 'Registrieren', 'Register')),
                              ),
                              TextButton.icon(
                                onPressed: _signIn,
                                icon: const Icon(Icons.mail_outline, size: 18),
                                label: Text(_t(context, 'Code senden', 'Send code')),
                              ),
                            ],
                          ),
                        if (_otpSent) ...[
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  decoration: InputDecoration(
                                    labelText: _t(
                                      context,
                                      'Code oder Link aus E-Mail / Browser',
                                      'Code or link from email / browser',
                                    ),
                                    border: const OutlineInputBorder(),
                                  ),
                                  onChanged: (v) => _otpCode = v,
                                  keyboardType: TextInputType.text,
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                onPressed: _isLoading ? null : _verifyOtp,
                                child: Text(_t(context, 'Bestätigen', 'Verify')),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  if (_isSignedIn) ...[
                    Row(
                      children: [
                        const Icon(Icons.person, color: _blue),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _sync.currentUser?.email ?? 'Angemeldet',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _signOut,
                          icon: const Icon(Icons.logout),
                          label: const Text('Abmelden'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Projekt')),
                        ButtonSegment(value: true, label: Text('Vorrat')),
                      ],
                      selected: {_shareMaterialMode},
                      onSelectionChanged: (sel) {
                        setState(() {
                          _shareMaterialMode = sel.first;
                          if (_shareMaterialMode && _inviteRole == 'comment') {
                            _inviteRole = 'view';
                          }
                        });
                        _loadCollaborators();
                      },
                    ),
                    const SizedBox(height: 8),
                    if (!_shareMaterialMode && widget.projects.isNotEmpty)
                      DropdownButtonFormField<String>(
                        initialValue: _activeTargetId,
                        decoration: const InputDecoration(
                          labelText: 'Projekt auswählen',
                          border: OutlineInputBorder(),
                        ),
                        items: widget.projects
                            .map((p) => DropdownMenuItem(
                                  value: p.id,
                                  child: Text(p.title),
                                ))
                            .toList(),
                        onChanged: (v) {
                          setState(() => _selectedProjectId = v);
                          _loadCollaborators();
                        },
                      )
                    else if (_shareMaterialMode && widget.materials.isNotEmpty)
                      DropdownButtonFormField<String>(
                        initialValue: _activeTargetId,
                        decoration: const InputDecoration(
                          labelText: 'Material auswählen',
                          border: OutlineInputBorder(),
                        ),
                        items: widget.materials
                            .map((m) => DropdownMenuItem(
                                  value: m.id,
                                  child: Text(m.name),
                                ))
                            .toList(),
                        onChanged: (v) {
                          setState(() => _selectedMaterialId = v);
                          _loadCollaborators();
                        },
                      )
                    else
                      Text(
                        _shareMaterialMode
                            ? 'Keine Materialien vorhanden.'
                            : 'Keine Projekte vorhanden.',
                        style: const TextStyle(fontSize: 12, color: _muted),
                      ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            decoration: const InputDecoration(
                              labelText: 'E-Mail oder User-ID einladen',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (v) => _inviteEmail = v,
                            keyboardType: TextInputType.emailAddress,
                          ),
                        ),
                        const SizedBox(width: 8),
                        DropdownButton<String>(
                          value: _inviteRole,
                          items: (_shareMaterialMode
                                  ? const ['Ansehen', 'Bearbeiten']
                                  : const ['Ansehen', 'Kommentieren', 'Bearbeiten'])
                              .map((r) => DropdownMenuItem(
                                    value: r == 'Ansehen'
                                        ? 'view'
                                        : r == 'Kommentieren'
                                            ? 'comment'
                                            : 'edit',
                                    child: Text(r),
                                  ))
                              .toList(),
                          onChanged: (v) =>
                              setState(() => _inviteRole = v ?? 'view'),
                        ),
                        const SizedBox(width: 8),
                        if (!_isLoading)
                          OutlinedButton.icon(
                            onPressed: _activeTargetId != null
                                ? _inviteCollaborator
                                : null,
                            icon: const Icon(Icons.person_add),
                            label: const Text('Einladen'),
                          )
                        else
                          const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_collaborators.isNotEmpty) ...[
                      const Text(
                        'Eingeladene Personen',
                        style: TextStyle(fontSize: 12, color: _muted, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      ..._collaborators.map((perm) => _CollaboratorRow(
                            userId: perm['user_id'] as String? ?? 'Unbekannt',
                            role: _roleLabel(perm['role'] as String? ?? 'view'),
                            createdAt: perm['created_at'] as String? ?? '',
                            onRevoke: () => _revoke(perm['user_id'] as String? ?? ''),
                          )),
                    ]
                    else
                      const Text(
                        'Noch keine eingeladenen Personen.',
                        style: TextStyle(fontSize: 12, color: _muted),
                      ),
                  ],
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.backup_outlined, color: _blue),
                    const SizedBox(width: 8),
                    Text(
                      _t(context, 'Sicherung & Backup', 'Backup & Restore'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  sync
                      ? 'Cloud-Sync aktiv – zusätzlich lokaler JSON-Export/Import möglich.'
                      : 'Lokale Speicherung – exportiere oder importiere ein JSON-Backup.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _exportBackup,
                      icon: const Icon(Icons.upload_file_outlined, size: 18),
                      label: Text(_t(context, 'Backup exportieren', 'Export backup')),
                    ),
                    OutlinedButton.icon(
                      onPressed: widget.onImportBackup != null
                          ? _importBackup
                          : null,
                      icon: const Icon(Icons.download_outlined, size: 18),
                      label: Text(_t(context, 'Backup importieren', 'Import backup')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (widget.onDeleteAccount != null)
          Card(
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: const Icon(Icons.delete_forever_outlined, color: Colors.red),
              title: Text(
                _t(
                  context,
                  'Konto & alle Daten löschen',
                  'Delete account & all data',
                ),
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(color: Colors.red),
              ),
              subtitle: Text(
                _t(
                  context,
                  'Entfernt Cloud-Konto (falls angemeldet) und alle lokalen Daten unwiderruflich.',
                  'Permanently deletes your cloud account (if signed in) and all local data.',
                ),
              ),
              trailing: TextButton(
                onPressed: _confirmDeleteAccount,
                child: Text(
                  _t(context, 'Löschen', 'Delete'),
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
        _SettingRow(
          icon: Icons.info_outline_rounded,
          title: _t(context, 'Info', 'About'),
          detail: 'Bastelbuch · Version 0.1.0 · $languageLabel',
        ),
      ],
    );
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(_t(
          context,
          'Konto & alle Daten löschen?',
          'Delete account & all data?',
        )),
        content: Text(_t(
          context,
          'Alle Projekte, Materialien, Vorlagen, der Wiederherstellungsschlüssel '
              'und (falls angemeldet) dein Supabase-Konto werden dauerhaft gelöscht.',
          'All projects, materials, templates, your recovery key, and (if signed in) '
              'your Supabase account will be permanently deleted.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(_t(context, 'Abbrechen', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(_t(context, 'Endgültig löschen', 'Delete permanently')),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.onDeleteAccount?.call();
    }
  }

  Future<void> _exportBackup() async {
    final json = widget.store.exportBackupJson(
      projects: widget.projects,
      materials: widget.materials,
      templates: widget.templates,
    );
    await Clipboard.setData(ClipboardData(text: json));
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('JSON-Backup exportiert'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: SelectableText(
              json,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Schließen'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Backup-JSON in die Zwischenablage kopiert.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _importBackup() async {
    final raw = await showDialog<String>(
      context: context,
      builder: (_) => const _ImportBackupDialog(),
    );
    if (raw == null || raw.trim().isEmpty || widget.onImportBackup == null) {
      return;
    }
    try {
      final bundle = widget.store.importBackupJson(raw.trim());
      await widget.onImportBackup!(bundle);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Backup importiert: ${bundle.projects.length} Projekte, '
            '${bundle.materials.length} Materialien, '
            '${bundle.templates.length} Vorlagen.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Ungültiges Backup-JSON: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  static String _themeLabel(BuildContext context, ThemeMode mode) {
    switch (mode) {
      case ThemeMode.system:
        return _t(context, 'Systemweit', 'System');
      case ThemeMode.light:
        return _t(context, 'Hell', 'Light');
      case ThemeMode.dark:
        return _t(context, 'Dunkel', 'Dark');
    }
  }
}

class _CollaboratorRow extends StatelessWidget {
  const _CollaboratorRow({
    required this.userId,
    required this.role,
    required this.createdAt,
    required this.onRevoke,
  });

  final String userId;
  final String role;
  final String createdAt;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        leading: const Icon(Icons.person_outline, color: _blue),
        title: Text(userId, style: Theme.of(context).textTheme.titleMedium),
        subtitle: Text(
          '$role${createdAt.isNotEmpty ? ' · $createdAt' : ''}',
        ),
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline, color: Colors.red),
          onPressed: onRevoke,
          tooltip: 'Zugriff widerrufen',
        ),
      ),
    );
  }
}

class RecoveryKeyManager extends StatefulWidget {
  const RecoveryKeyManager({
    super.key,
    required this.store,
    this.onReencryptWithNewKey,
  });

  final ProjectStore store;
  final Future<void> Function(String newKey)? onReencryptWithNewKey;

  @override
  State<RecoveryKeyManager> createState() => RecoveryKeyManagerState();
}

class RecoveryKeyManagerState extends State<RecoveryKeyManager> {
  bool _showKey = false;

  Future<void> _copyToClipboard(String key) async {
    await Clipboard.setData(ClipboardData(text: key));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Wiederherstellungsschlüssel in die Zwischenablage kopiert.'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 3),
      ),
    );
  }

  Future<void> _generateNewKey() async {
    final existingKey = widget.store.getRecoveryKey();
    if (existingKey.isNotEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Neuen Schlüssel generieren?'),
          content: const Text(
            'Der bisherige Wiederherstellungsschlüssel wird ungültig. '
            'Bereits damit verschlüsselte Daten können danach nicht mehr '
            'entschlüsselt werden.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Abbrechen'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Neu generieren'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    final newKey = '${DateTime.now().millisecondsSinceEpoch}-${_randomKey(16)}';
    if (widget.onReencryptWithNewKey != null) {
      await widget.onReencryptWithNewKey!(newKey);
    } else {
      await widget.store.setRecoveryKey(newKey);
    }
    if (!mounted) return;
    setState(() => _showKey = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          widget.onReencryptWithNewKey != null
              ? 'Neuer Schlüssel erstellt und lokale Daten neu verschlüsselt. Bitte sicher hinterlegen!'
              : 'Neuer Wiederherstellungsschlüssel erstellt. Bitte sicher hinterlegen!',
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  Future<void> _enterExistingKey() async {
    final entered = await showDialog<String>(
      context: context,
      builder: (_) => const _EnterRecoveryKeyDialog(),
    );
    if (entered == null || entered.isEmpty) return;
    await widget.store.setRecoveryKey(entered);
    if (!mounted) return;
    setState(() => _showKey = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Wiederherstellungsschlüssel übernommen.'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 3),
      ),
    );
  }

  String _randomKey(int len) {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    final result = StringBuffer();
    for (var i = 0; i < len; i++) {
      result.write(chars[random.nextInt(chars.length)]);
    }
    return result.toString();
  }

  String _maskKey(String key) {
    if (key.isEmpty) return '';
    if (key.length <= 4) return '•' * key.length;
    return '${'•' * (key.length - 4)}${key.substring(key.length - 4)}';
  }

  @override
  Widget build(BuildContext context) {
    final currentKey = widget.store.getRecoveryKey();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SettingRow(
          icon: Icons.key_outlined,
          title: 'Wiederherstellungsschlüssel',
          detail: 'Zum Wiederherstellen des Zugangs bei Geräteverlust oder Neuinstallation',
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        currentKey.isEmpty
                            ? 'Kein Schlüssel gesetzt'
                            : (_showKey ? currentKey : _maskKey(currentKey)),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                          color: _blue,
                        ),
                      ),
                    ),
                    if (currentKey.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.copy, size: 20),
                        onPressed: () => _copyToClipboard(currentKey),
                        tooltip: 'In Zwischenablage kopieren',
                      ),
                  ],
                ),
                if (currentKey.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Text(
                        'QR-Code',
                        style: TextStyle(fontSize: 12, color: _muted, fontWeight: FontWeight.w600),
                      ),
                      const Spacer(),
                      const Text(
                        'Zum Scannen bei der Wiederherstellung',
                        style: TextStyle(fontSize: 10, color: _muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  QrImageView(
                    data: currentKey,
                    version: QrVersions.auto,
                    size: 180,
                    gapless: false,
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (currentKey.isEmpty)
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _generateNewKey,
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Schlüssel erstellen'),
                        ),
                      )
                    else
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => setState(() => _showKey = !_showKey),
                          icon: Icon(_showKey ? Icons.visibility_off : Icons.visibility, size: 18),
                          label: Text(_showKey ? 'Schlüssel verbergen' : 'Schlüssel anzeigen'),
                        ),
                      ),
                    const SizedBox(width: 8),
                    if (currentKey.isNotEmpty)
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _generateNewKey,
                          icon: const Icon(Icons.refresh, size: 18),
                          label: const Text('Neu generieren'),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: TextButton.icon(
                    onPressed: _enterExistingKey,
                    icon: const Icon(Icons.input, size: 18),
                    label: const Text('Vorhandenen Schlüssel eingeben'),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Ohne Wiederherstellungsschlüssel sind verschlüsselte Daten bei Verlust des Geräts unwiederbringlich.',
                  style: TextStyle(fontSize: 10, color: _muted),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _GitHubImportDialog extends StatefulWidget {
  const _GitHubImportDialog();

  @override
  State<_GitHubImportDialog> createState() => _GitHubImportDialogState();
}

class _GitHubImportDialogState extends State<_GitHubImportDialog> {
  final _urlController = TextEditingController();
  final _titleController = TextEditingController();
  final _markdownController = TextEditingController();
  bool _loading = false;
  bool _manualMode = false;
  String? _error;
  GitHubImportResult? _preview;
  String _category = 'Allgemein';

  @override
  void dispose() {
    _urlController.dispose();
    _titleController.dispose();
    _markdownController.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    final raw = _urlController.text.trim();
    if (raw.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await GitHubProjectImporter().fetchProject(raw);
      if (!mounted) return;
      setState(() {
        _preview = res;
        _titleController.text = res.title;
        _category = _craftCategories.contains(res.category)
            ? res.category
            : 'Allgemein';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _parseManual() {
    final ref = GitHubRepoRef.parse(_urlController.text.trim()) ??
        const GitHubRepoRef(owner: 'github', repo: 'import');
    final md = _markdownController.text;
    if (md.trim().isEmpty) return;
    final res = GitHubProjectImporter.parseMarkdownAndBom(
      repoRef: ref,
      repoName: ref.repo,
      readmeMarkdown: md,
    );
    setState(() {
      _preview = res;
      _titleController.text = res.title;
      _category = _craftCategories.contains(res.category)
          ? res.category
          : 'Allgemein';
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    return AlertDialog(
      title: const Text('Projekt aus GitHub importieren'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _urlController,
                      decoration: const InputDecoration(
                        labelText: 'GitHub URL oder owner/repo',
                        hintText: 'https://github.com/owner/repo',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onSubmitted: (_) => _fetch(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _loading ? null : _fetch,
                    child: _loading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Laden'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              TextButton.icon(
                onPressed: () => setState(() => _manualMode = !_manualMode),
                icon: Icon(
                  _manualMode ? Icons.expand_less : Icons.edit_note_outlined,
                  size: 18,
                ),
                label: Text(
                  _manualMode
                      ? 'README-Text ausblenden'
                      : 'Oder README / Teileliste direkt einfügen',
                ),
              ),
              if (_manualMode) ...[
                TextField(
                  controller: _markdownController,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    hintText: '# Projektname\n\n## BOM\n- 4x M3 Schraube\n\n## Steps\n- [ ] Rahmen drucken',
                    border: OutlineInputBorder(),
                  ),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton(
                    onPressed: _parseManual,
                    child: const Text('Auslesen'),
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              ],
              if (preview != null) ...[
                const Divider(height: 20),
                TextField(
                  controller: _titleController,
                  decoration: const InputDecoration(
                    labelText: 'Projekttitel',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _category,
                  decoration: const InputDecoration(
                    labelText: 'Kategorie',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: _craftCategories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) =>
                      setState(() => _category = v ?? 'Allgemein'),
                ),
                const SizedBox(height: 12),
                Text(
                  'Erkannte Teileliste (${preview.parts.length})'
                  '${preview.bomSource != null ? ' · ${preview.bomSource}' : ''}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (preview.parts.isEmpty)
                  const Text(
                    'Keine Teileliste erkannt.',
                    style: TextStyle(color: _muted, fontSize: 12),
                  )
                else
                  for (final part in preview.parts)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: part.selected,
                      onChanged: (v) =>
                          setState(() => part.selected = v ?? false),
                      title: Text(part.name),
                      subtitle: Text('${part.quantity} ${part.unit}'),
                    ),
                const SizedBox(height: 10),
                Text(
                  'Erkannte Arbeitsschritte (${preview.steps.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (preview.steps.isEmpty)
                  const Text(
                    'Keine Arbeitsschritte erkannt.',
                    style: TextStyle(color: _muted, fontSize: 12),
                  )
                else
                  for (final step in preview.steps)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: step.selected,
                      onChanged: (v) =>
                          setState(() => step.selected = v ?? false),
                      title: Text(step.title),
                    ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: preview == null
              ? null
              : () {
                  final title = _titleController.text.trim();
                  if (title.isEmpty) return;
                  Navigator.of(context).pop(
                    GitHubImportResult(
                      repoRef: preview.repoRef,
                      title: title,
                      description: preview.description,
                      category: _category,
                      tags: preview.tags,
                      parts: preview.parts,
                      steps: preview.steps,
                      bomSource: preview.bomSource,
                    ),
                  );
                },
          child: const Text('Projekt importieren'),
        ),
      ],
    );
  }
}

class _EnterRecoveryKeyDialog extends StatefulWidget {
  const _EnterRecoveryKeyDialog();

  @override
  State<_EnterRecoveryKeyDialog> createState() =>
      _EnterRecoveryKeyDialogState();
}

class _EnterRecoveryKeyDialogState extends State<_EnterRecoveryKeyDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Vorhandenen Schlüssel eingeben'),
      content: TextField(
        controller: _controller,
        decoration: const InputDecoration(
          labelText: 'Wiederherstellungsschlüssel',
          border: OutlineInputBorder(),
        ),
        autocorrect: false,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        TextButton(
          onPressed: () {
            final value = _controller.text.trim();
            if (value.isNotEmpty) {
              Navigator.of(context).pop(value);
            }
          },
          child: const Text('Übernehmen'),
        ),
      ],
    );
  }
}

class _PageFrame extends StatelessWidget {
  const _PageFrame({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 30),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        ),
      ),
    );
  }
}

class _ImportBackupDialog extends StatefulWidget {
  const _ImportBackupDialog();

  @override
  State<_ImportBackupDialog> createState() => _ImportBackupDialogState();
}

class _ImportBackupDialogState extends State<_ImportBackupDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Backup importieren (JSON)'),
      content: SizedBox(
        width: 440,
        child: TextField(
          controller: _controller,
          decoration: const InputDecoration(
            labelText: 'JSON-Backup hier einfügen',
            border: OutlineInputBorder(),
          ),
          maxLines: 10,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Importieren'),
        ),
      ],
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.title,
    required this.action,
    this.onAction,
  });

  final String title;
  final String action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
        TextButton(onPressed: onAction ?? () {}, child: Text(action)),
      ],
    );
  }
}

class _ProjectEditorDialog extends StatefulWidget {
  const _ProjectEditorDialog({
    this.initial,
    this.isCreate = false,
    this.categories = _craftCategories,
  });

  final CraftProject? initial;
  final bool isCreate;
  final List<String> categories;

  @override
  State<_ProjectEditorDialog> createState() => _ProjectEditorDialogState();
}

class _ProjectEditorDialogState extends State<_ProjectEditorDialog> {
  late final TextEditingController _titleController =
      TextEditingController(text: widget.initial?.title ?? '');
  late final TextEditingController _tagsController = TextEditingController(
    text: (widget.initial?.tags ?? const []).join(', '),
  );
  late final TextEditingController _costController = TextEditingController(
    text: widget.initial?.cost?.toString() ?? '',
  );
  late final TextEditingController _timeController = TextEditingController(
    text: widget.initial?.timeSpentHours?.toString() ?? '',
  );
  late ProjectStatus _status = widget.initial?.status ?? ProjectStatus.planned;
  late String _category = widget.initial?.category ?? 'Allgemein';
  late DateTime? _targetDate = widget.initial?.targetDate;
  late final List<String> _photoPaths =
      List<String>.from(widget.initial?.photoPaths ?? const []);

  @override
  void dispose() {
    _titleController.dispose();
    _tagsController.dispose();
    _costController.dispose();
    _timeController.dispose();
    super.dispose();
  }

  Future<void> _pickTargetDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _targetDate ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null && mounted) {
      setState(() => _targetDate = picked);
    }
  }

  Future<void> _addPhoto() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked != null && mounted) {
      setState(() => _photoPaths.add(picked.path));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.isCreate ? 'Neues Projekt' : 'Projekt bearbeiten',
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _titleController,
                decoration: const InputDecoration(labelText: 'Titel'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<ProjectStatus>(
                initialValue: _status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: ProjectStatus.values
                    .map((s) =>
                        DropdownMenuItem(value: s, child: Text(s.label)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _status = v);
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: ([
                  ...widget.categories,
                  if (!widget.categories.contains(_category)) _category,
                ]).contains(_category)
                    ? _category
                    : widget.categories.first,
                decoration: const InputDecoration(labelText: 'Kategorie'),
                items: [
                  ...widget.categories,
                  if (!widget.categories.contains(_category)) _category,
                ]
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) =>
                    setState(() => _category = v ?? widget.categories.first),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _tagsController,
                decoration: const InputDecoration(
                  labelText: 'Tags (kommagetrennt)',
                  hintText: 'z. B. Geschenk, Eiche, Wohnzimmer',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _costController,
                      decoration: const InputDecoration(
                        labelText: 'Kosten (€)',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _timeController,
                      decoration: const InputDecoration(
                        labelText: 'Zeitaufwand (Std.)',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _targetDate == null
                          ? 'Kein Zieldatum'
                          : 'Zieldatum: ${_formatDate(_targetDate!)}',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _pickTargetDate,
                    icon: const Icon(Icons.calendar_today, size: 16),
                    label: const Text('Datum'),
                  ),
                  if (_targetDate != null)
                    IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () => setState(() => _targetDate = null),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _addPhoto,
                    icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                    label: const Text('Foto hinzufügen'),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${_photoPaths.length} Foto(s)',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              if (_photoPaths.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < _photoPaths.length; i++)
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.file(
                              File(_photoPaths[i]),
                              width: 56,
                              height: 56,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stack) => Container(
                                width: 56,
                                height: 56,
                                color: _blueWash,
                                child: const Icon(Icons.broken_image_outlined,
                                    color: _blue),
                              ),
                            ),
                          ),
                          Positioned(
                            top: -6,
                            right: -6,
                            child: IconButton(
                              icon: const Icon(Icons.cancel,
                                  size: 18, color: Colors.red),
                              onPressed: () =>
                                  setState(() => _photoPaths.removeAt(i)),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: () {
            final title = _titleController.text.trim();
            if (title.isEmpty) return;
            final tags = _tagsController.text
                .split(',')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList();
            final cost = double.tryParse(
              _costController.text.trim().replaceAll(',', '.'),
            );
            final hours = double.tryParse(
              _timeController.text.trim().replaceAll(',', '.'),
            );
            final base = widget.initial;
            final result = CraftProject(
              id: base?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
              title: title,
              status: _status,
              steps: base?.steps ?? const [],
              materials: base?.materials ?? const [],
              deviceId: base?.deviceId,
              updatedAt: DateTime.now(),
              targetDate: _targetDate,
              category: _category,
              tags: tags,
              cost: cost,
              timeSpentHours: hours,
              photoPaths: _photoPaths,
            );
            Navigator.of(context).pop(result);
          },
          child: Text(widget.isCreate ? 'Erstellen' : 'Speichern'),
        ),
      ],
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({
    required this.project,
    required this.store,
    required this.materials,
    required this.accent,
    required this.onDelete,
    required this.onStatusChanged,
    required this.onStepToggled,
    required this.onMaterialAssigned,
    this.onDuplicate,
    this.onSaveAsTemplate,
  });

  final CraftProject project;
  final ProjectStore store;
  final List<CraftMaterial> materials;
  final Color accent;
  final Future<bool> Function()? onDelete;
  final void Function(CraftProject) onStatusChanged;
  final void Function(CraftProject) onStepToggled;
  final Future<void> Function(CraftProject) onMaterialAssigned;
  final VoidCallback? onDuplicate;
  final VoidCallback? onSaveAsTemplate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final title = project.title;
    final metaParts = <String>[
      _statusLabel(context, project.status),
      '${project.steps.length} ${_t(context, 'Schritte', 'steps')}',
      if (project.cost != null) '${project.cost!.toStringAsFixed(2)} €',
      if (project.timeSpentHours != null) '${project.timeSpentHours} Std.',
      if (project.targetDate != null) 'Ziel: ${_formatDate(project.targetDate!)}',
    ];
    final detail = metaParts.join(' · ');
    final category = project.category ?? 'Allgemein';
    final progress = project.progress;
    final percent = (progress * 100).round();
    final doneSteps = project.steps.where((s) => s.isDone).length;
    final hasPhoto = project.photoPaths.isNotEmpty;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderStrong =
        isDark ? Colors.white.withValues(alpha: 0.26) : _ink;
    final barColor = percent >= 80 ? const Color(0xFF00C853) : accent;

    return _InteractiveLiftCard(
      accent: accent,
      child: InkWell(
        onTap: () async {
          await _openProjectDetailPage(context);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Neo-Tactile Cover-Streifen mit 2px Unterkante
            Container(
              height: hasPhoto ? 140 : 86,
              width: double.infinity,
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: borderStrong, width: 2),
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (hasPhoto)
                    Image.file(
                      File(project.photoPaths.first),
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stack) => Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              accent,
                              Color.lerp(accent, scheme.secondary, 0.35)!,
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            accent,
                            Color.lerp(accent, scheme.secondary, 0.42)!,
                          ],
                        ),
                      ),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 18),
                          child: Icon(
                            Icons.handyman_outlined,
                            size: 40,
                            color: Colors.white.withValues(alpha: 0.26),
                          ),
                        ),
                      ),
                    ),
                  if (hasPhoto)
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.48),
                          ],
                        ),
                      ),
                    ),
                  Positioned(
                    top: 10,
                    left: 12,
                    right: 76,
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: _ink, width: 2),
                            boxShadow: const [
                              BoxShadow(
                                color: _ink,
                                blurRadius: 0,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Text(
                            category,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _statusBgColor(project.status),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: _ink, width: 2),
                            boxShadow: const [
                              BoxShadow(
                                color: _ink,
                                blurRadius: 0,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Text(
                            _statusLabel(context, project.status),
                            style: TextStyle(
                              color: _statusFgColor(project.status),
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    top: 10,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: percent >= 80
                            ? const Color(0xFF00C853)
                            : const Color(0xFFFFB800),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: _ink, width: 2),
                        boxShadow: const [
                          BoxShadow(
                            color: _ink,
                            blurRadius: 0,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Text(
                        '$percent%',
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Inhaltsbereich
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w900,
                                  ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              detail,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: borderStrong, width: 2),
                          boxShadow: isDark
                              ? null
                              : const [
                                  BoxShadow(
                                    color: _ink,
                                    blurRadius: 0,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                        ),
                        child: const Icon(
                          Icons.arrow_forward_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                  if (project.whereILeftOff != null &&
                      project.whereILeftOff!.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF3A2A05)
                            : const Color(0xFFFFDEA8),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderStrong, width: 2),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.bookmark_rounded,
                            size: 16,
                            color: isDark
                                ? const Color(0xFFFFB800)
                                : const Color(0xFF271900),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              project.whereILeftOff!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark
                                    ? const Color(0xFFFFDEA8)
                                    : const Color(0xFF271900),
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (project.tags.isNotEmpty) ...[
                    const SizedBox(height: 9),
                    Wrap(
                      spacing: 5,
                      runSpacing: 5,
                      children:
                          project.tags.map((t) => _Tag(label: '#$t')).toList(),
                    ),
                  ],
                  const SizedBox(height: 12),
                  // Chunky 14px bordered progress track
                  TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0, end: progress),
                    duration: const Duration(milliseconds: 500),
                    curve: Curves.easeOutCubic,
                    builder: (context, animatedProgress, _) => Container(
                      height: 14,
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.12)
                            : const Color(0xFFEEF0FF),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: borderStrong, width: 2),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: animatedProgress,
                          minHeight: 10,
                          semanticsLabel:
                              _t(context, 'Fortschritt', 'Progress'),
                          semanticsValue: '$percent%',
                          backgroundColor: Colors.transparent,
                          color: barColor,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.only(top: 8),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.14)
                              : _line,
                          width: 1.5,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            '$doneSteps/${project.steps.length} ${_t(context, 'erledigt', 'done')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures()
                                      ],
                                    ),
                          ),
                        ),
                        if (project.counterValue > 0) ...[
                          const SizedBox(width: 6),
                          _Tag(label: '# ${project.counterValue}'),
                        ],
                        const Spacer(),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(
                            minWidth: 34,
                            minHeight: 34,
                          ),
                          icon: Icon(
                            Icons.refresh_rounded,
                            size: 18,
                            color: isDark ? Colors.white70 : _ink,
                          ),
                          tooltip: 'Status wechseln',
                          onPressed: () => onStatusChanged(project),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(
                            minWidth: 34,
                            minHeight: 34,
                          ),
                          icon: Icon(
                            Icons.check_circle_outline_rounded,
                            size: 18,
                            color: isDark ? Colors.white70 : _ink,
                          ),
                          tooltip: 'Schritt umschalten',
                          onPressed: () => onStepToggled(project),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(
                            minWidth: 34,
                            minHeight: 34,
                          ),
                          icon: Icon(
                            Icons.edit_outlined,
                            color: scheme.primary,
                            size: 18,
                          ),
                          tooltip: 'Projekt bearbeiten',
                          onPressed: () async {
                            final edited = await showDialog<CraftProject>(
                              context: context,
                              builder: (_) => _ProjectEditorDialog(
                                initial: project,
                                categories: store.customization.categories,
                              ),
                            );
                            if (edited != null) {
                              await onMaterialAssigned(edited);
                            }
                          },
                        ),
                        if (onDuplicate != null || onSaveAsTemplate != null)
                          PopupMenuButton<String>(
                            tooltip: _t(context, 'Mehr Aktionen', 'More actions'),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 34,
                              minHeight: 34,
                            ),
                            icon: Icon(
                              Icons.more_vert_rounded,
                              size: 18,
                              color: isDark ? Colors.white70 : _ink,
                            ),
                            onSelected: (value) {
                              if (value == 'duplicate') {
                                onDuplicate?.call();
                              } else if (value == 'template') {
                                onSaveAsTemplate?.call();
                              }
                            },
                            itemBuilder: (_) => [
                              if (onDuplicate != null)
                                PopupMenuItem<String>(
                                  value: 'duplicate',
                                  child: Row(
                                    children: [
                                      const Icon(Icons.copy_rounded, size: 18),
                                      const SizedBox(width: 8),
                                      Text(_t(
                                        context,
                                        'Projekt duplizieren',
                                        'Duplicate project',
                                      )),
                                    ],
                                  ),
                                ),
                              if (onSaveAsTemplate != null)
                                PopupMenuItem<String>(
                                  value: 'template',
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.bookmark_add_outlined,
                                        size: 18,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(_t(
                                        context,
                                        'Als Vorlage speichern',
                                        'Save as template',
                                      )),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(
                            minWidth: 34,
                            minHeight: 34,
                          ),
                          icon: const Icon(
                            Icons.delete,
                            color: Color(0xFFFF2E63),
                            size: 18,
                          ),
                          tooltip:
                              _t(context, 'Projekt löschen', 'Delete project'),
                          onPressed: onDelete,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openProjectDetailPage(BuildContext context) async {
    await Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 260),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (context, animation, secondaryAnimation) =>
            ProjectDetailPage(
          initialProject: project,
          store: store,
          materials: materials,
          onProjectChanged: onMaterialAssigned,
          onEditProject: (current) => showDialog<CraftProject>(
            context: context,
            builder: (_) => _ProjectEditorDialog(
              initial: current,
              categories: store.customization.categories,
            ),
          ),
          onDeleteProject: onDelete != null ? (_) => onDelete!() : null,
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.03, 0),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.detail,
    required this.tint,
  });

  final IconData icon;
  final String title;
  final String value;
  final String detail;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderStrong =
        isDark ? Colors.white.withValues(alpha: 0.26) : _ink;
    final iconBg = isDark ? Color.lerp(tint, const Color(0xFF111827), 0.72)! : tint;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? Theme.of(context).colorScheme.surface : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderStrong, width: 2),
        boxShadow: isDark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.55),
                  blurRadius: 0,
                  offset: const Offset(0, 4),
                ),
              ]
            : const [
                BoxShadow(
                  color: _ink,
                  blurRadius: 0,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: borderStrong, width: 2),
              ),
              child: Icon(icon, color: isDark ? Colors.white : _ink),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    value,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w900),
                  ),
                  Text(detail, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StockRow extends StatelessWidget {
  const _StockRow({
    required this.material,
    required this.reserved,
    required this.onEdit,
    required this.onDelete,
  });

  final CraftMaterial material;
  final double reserved;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Row(
          children: [
            if (material.photoPath != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(
                  File(material.photoPath!),
                  width: 44,
                  height: 44,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.inventory_2_outlined, color: _blue),
                ),
              )
            else
              const Icon(Icons.inventory_2_outlined, color: _blue),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(material.name,
                      style: Theme.of(context).textTheme.titleMedium),
                  Text(
                    '${material.location}${material.brand != null ? ' · ${material.brand}' : ''}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('${material.quantity} ${material.unit}',
                    style: Theme.of(context).textTheme.titleMedium),
                Text(
                  '${(material.quantity - reserved).clamp(0, double.infinity).toStringAsFixed(0)} ${material.unit} ${_t(context, 'verfügbar', 'available')}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(width: 8),
            IconButton(
              icon: const Icon(Icons.edit, color: _blue),
              tooltip: 'Bearbeiten',
              onPressed: onEdit,
            ),
            IconButton(
              icon: const Icon(Icons.delete, color: Colors.red),
              tooltip: 'Löschen',
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

class _ShoppingRow extends StatelessWidget {
  const _ShoppingRow({
    required this.name,
    required this.amount,
    required this.status,
    required this.onConfirm,
    required this.onCancel,
  });

  final String name;
  final String amount;
  final ShoppingItemStatus status;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final confirmed = status == ShoppingItemStatus.confirmed;
    final cancelled = status == ShoppingItemStatus.cancelled;

    return Card(
      child: ListTile(
        title: Text(
          name,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            decoration: confirmed || cancelled ? TextDecoration.lineThrough : null,
            color: cancelled ? _muted : null,
          ),
        ),
        subtitle: Text(amount),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!confirmed && !cancelled)
              IconButton(
                icon: const Icon(Icons.check_circle, color: Colors.green),
                onPressed: onConfirm,
                tooltip: 'Als gekauft markieren',
              ),
            if (!confirmed && !cancelled)
              IconButton(
                icon: const Icon(Icons.cancel, color: Colors.red),
                onPressed: onCancel,
                tooltip: 'Abbrechen',
              ),
          ],
        ),
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({required this.icon, required this.title, required this.detail});

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        leading: Icon(icon, color: _blue),
        title: Text(title, style: Theme.of(context).textTheme.titleMedium),
        subtitle: Text(detail),
        trailing: const Icon(Icons.chevron_right_rounded, color: _muted),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderStrong =
        isDark ? Colors.white.withValues(alpha: 0.26) : _ink;
    final pastels = isDark
        ? const [
            Color(0xFF1A2847),
            Color(0xFF3E1824),
            Color(0xFF3A2A05),
            Color(0xFF08381A),
          ]
        : const [
            Color(0xFFDAE1FF),
            Color(0xFFFFD9DC),
            Color(0xFFFFDEA8),
            Color(0xFFC6FFC6),
          ];
    final bg = pastels[label.hashCode.abs() % pastels.length];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderStrong, width: 1.5),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: isDark ? Colors.white : _ink,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _PalettePickerCard extends StatelessWidget {
  const _PalettePickerCard({
    required this.store,
    required this.onChanged,
  });

  final ProjectStore store;
  final VoidCallback onChanged;

  static const _primarySwatches = [
    0xFF0077FF, // Elektro-Blau
    0xFFFF2E63, // Hot-Pink
    0xFFFF5722, // Knall-Orange
    0xFF00C853, // Neon-Smaragd
    0xFF7C4DFF, // Knall-Violett
    0xFF00B0FF, // Elektro-Cyan
    0xFFE53935, // Signal-Rot
    0xFF315D6E, // Petrol
    0xFF2F6652, // Tanne
    0xFF9C4F3B, // Terrakotta
  ];

  static const _accentSwatches = [
    0xFFFF5E3A, // Korall-Orange
    0xFFFFC400, // Sonnengelb
    0xFFFF4081, // Magenta-Pop
    0xFF00BFA5, // Türkis-Pop
    0xFFAA00FF, // Neon-Lila
    0xFF76FF03, // Limette
    0xFFFFD600, // Knall-Gold
    0xFFD2A94F, // Messing
  ];

  static const _canvasSwatches = [
    0xFFF3F6F5, // Nebel
    0xFFF2F6F4, // Mooslicht
    0xFFFAF5F1, // Pergament
    0xFFF3F4F8, // Kreideblau
    0xFFF7F4FA, // Lavendelweiß
    0xFFF1F7F9, // Eisblau
    0xFFF8F6F1, // Leinen
    0xFFFFFFFF, // Reinweiß
  ];

  Future<void> _apply(AppPalette palette) async {
    await store.setPalette(palette);
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final current = store.palette;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.palette_outlined,
                    color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _t(context, 'Farbpalette', 'Color palette'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                TextButton(
                  onPressed: () => _apply(AppPalette.werkstatt),
                  child: Text(_t(context, 'Standard', 'Reset')),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Preset-Paletten
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: AppPalette.presets.map((preset) {
                final selected =
                    current.primaryValue == preset.primaryValue &&
                        current.accentValue == preset.accentValue &&
                        current.canvasValue == preset.canvasValue;
                return ChoiceChip(
                  selected: selected,
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _dot(preset.primary),
                      const SizedBox(width: 3),
                      _dot(preset.accent),
                      const SizedBox(width: 3),
                      _dot(preset.canvas, border: true),
                      const SizedBox(width: 6),
                      Text(preset.name),
                    ],
                  ),
                  onSelected: (_) => _apply(preset),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            _swatchRow(
              context,
              label: _t(context, 'Primärfarbe', 'Primary color'),
              colors: _primarySwatches,
              selectedValue: current.primaryValue,
              onSelect: (v) => _apply(
                current.copyWith(name: 'Benutzerdefiniert', primaryValue: v),
              ),
            ),
            const SizedBox(height: 10),
            _swatchRow(
              context,
              label: _t(context, 'Akzentfarbe', 'Accent color'),
              colors: _accentSwatches,
              selectedValue: current.accentValue,
              onSelect: (v) => _apply(
                current.copyWith(name: 'Benutzerdefiniert', accentValue: v),
              ),
            ),
            const SizedBox(height: 10),
            _swatchRow(
              context,
              label: _t(context, 'Hintergrund (hell)', 'Background (light)'),
              colors: _canvasSwatches,
              selectedValue: current.canvasValue,
              onSelect: (v) => _apply(
                current.copyWith(name: 'Benutzerdefiniert', canvasValue: v),
              ),
              showBorder: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _dot(Color color, {bool border = false}) {
    return Container(
      width: 11,
      height: 11,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: border ? Border.all(color: Colors.black26) : null,
      ),
    );
  }

  Widget _swatchRow(
    BuildContext context, {
    required String label,
    required List<int> colors,
    required int selectedValue,
    required ValueChanged<int> onSelect,
    bool showBorder = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 6),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: colors.map((value) {
            final selected = value == selectedValue;
            final hex = '#${(value & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
            return Semantics(
              button: true,
              selected: selected,
              label: '$label $hex',
              child: Tooltip(
                message: hex,
                child: InkWell(
                  onTap: () => onSelect(value),
                  customBorder: const CircleBorder(),
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Color(value),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected
                                ? Theme.of(context).colorScheme.onSurface
                                : (showBorder
                                    ? Colors.black26
                                    : Colors.transparent),
                            width: selected ? 2.5 : 1,
                          ),
                        ),
                        child: selected
                            ? Icon(
                                Icons.check,
                                size: 16,
                                color: Color(value).computeLuminance() > 0.55
                                    ? Colors.black87
                                    : Colors.white,
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _HeroStatBox extends StatelessWidget {
  const _HeroStatBox({
    required this.count,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.onTap,
  });

  final String count;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _ink, width: 2),
        boxShadow: const [
          BoxShadow(
            color: _ink,
            blurRadius: 0,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            count,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: foregroundColor,
              fontSize: 19,
              fontWeight: FontWeight.w900,
              height: 1.1,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: foregroundColor.withValues(alpha: 0.85),
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: content,
      ),
    );
  }
}

class _TactileActionTile extends StatefulWidget {
  const _TactileActionTile({
    required this.backgroundColor,
    required this.foregroundColor,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Color backgroundColor;
  final Color foregroundColor;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  State<_TactileActionTile> createState() => _TactileActionTileState();
}

class _TactileActionTileState extends State<_TactileActionTile> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderStrong =
        isDark ? Colors.white.withValues(alpha: 0.26) : _ink;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: Listener(
        onPointerDown: (_) => setState(() => _pressed = true),
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            widget.onTap();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(
              0,
              _pressed ? 2 : (_hovered ? -2 : 0),
              0,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            decoration: BoxDecoration(
              color: widget.backgroundColor,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: borderStrong, width: 2),
              boxShadow: [
                BoxShadow(
                  color: isDark ? Colors.black.withValues(alpha: 0.55) : _ink,
                  blurRadius: 0,
                  offset: Offset(0, _pressed ? 1 : (_hovered ? 5 : 3)),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _ink, width: 2),
                  ),
                  child: Icon(widget.icon, color: _ink, size: 21),
                ),
                const SizedBox(height: 8),
                Text(
                  widget.label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.foregroundColor,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    height: 1.15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyStateCard extends StatelessWidget {
  const _EmptyStateCard({
    required this.icon,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: scheme.primary, size: 26),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: _muted,
                  ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 14),
              FilledButton.tonalIcon(
                onPressed: onAction,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WorkspaceCustomizationCard extends StatelessWidget {
  const _WorkspaceCustomizationCard({
    required this.store,
    required this.onChanged,
  });

  final ProjectStore store;
  final VoidCallback onChanged;

  Future<void> _promptAdd(
    BuildContext context, {
    required String title,
    required String hint,
    required Future<void> Function(String) onAdd,
  }) async {
    var input = '';
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextFormField(
          autofocus: true,
          onChanged: (v) => input = v,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(_t(context, 'Abbrechen', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(input.trim()),
            child: Text(_t(context, 'Hinzufügen', 'Add')),
          ),
        ],
      ),
    );
    if (value != null && value.isNotEmpty) {
      await onAdd(value);
      onChanged();
    }
  }

  Future<void> _editTabLabels(BuildContext context) async {
    final current = store.customization.tabLabels;
    var overviewVal = current['overview'] ?? _t(context, 'Übersicht', 'Overview');
    var projectsVal = current['projects'] ?? _t(context, 'Projekte', 'Projects');
    var inventoryVal = current['inventory'] ?? _t(context, 'Vorrat', 'Inventory');
    var shoppingVal = current['shopping'] ?? _t(context, 'Einkauf', 'Shopping');
    var templatesVal = current['templates'] ?? _t(context, 'Vorlagen', 'Templates');

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_t(context, 'Tab-Namen anpassen', 'Customize tab names')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: overviewVal,
                onChanged: (v) => overviewVal = v,
                decoration: InputDecoration(
                  labelText: _t(context, 'Start-Tab', 'Overview tab'),
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                initialValue: projectsVal,
                onChanged: (v) => projectsVal = v,
                decoration: InputDecoration(
                  labelText: _t(context, 'Projekte-Tab', 'Projects tab'),
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                initialValue: inventoryVal,
                onChanged: (v) => inventoryVal = v,
                decoration: InputDecoration(
                  labelText: _t(context, 'Vorrat-Tab', 'Inventory tab'),
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                initialValue: shoppingVal,
                onChanged: (v) => shoppingVal = v,
                decoration: InputDecoration(
                  labelText: _t(context, 'Einkauf-Tab', 'Shopping tab'),
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                initialValue: templatesVal,
                onChanged: (v) => templatesVal = v,
                decoration: InputDecoration(
                  labelText: _t(context, 'Vorlagen-Tab', 'Templates tab'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await store.saveWorkspaceCustomization(
                store.customization.copyWith(tabLabels: const {}),
              );
              if (dialogContext.mounted) Navigator.of(dialogContext).pop(true);
            },
            child: Text(_t(context, 'Standard', 'Reset')),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(_t(context, 'Abbrechen', 'Cancel')),
          ),
          FilledButton(
            onPressed: () async {
              await store.saveWorkspaceCustomization(
                store.customization.copyWith(
                  tabLabels: {
                    if (overviewVal.trim().isNotEmpty)
                      'overview': overviewVal.trim(),
                    if (projectsVal.trim().isNotEmpty)
                      'projects': projectsVal.trim(),
                    if (inventoryVal.trim().isNotEmpty)
                      'inventory': inventoryVal.trim(),
                    if (shoppingVal.trim().isNotEmpty)
                      'shopping': shoppingVal.trim(),
                    if (templatesVal.trim().isNotEmpty)
                      'templates': templatesVal.trim(),
                  },
                ),
              );
              if (dialogContext.mounted) Navigator.of(dialogContext).pop(true);
            },
            child: Text(_t(context, 'Speichern', 'Save')),
          ),
        ],
      ),
    );
    if (saved == true) onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final c = store.customization;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.tune_rounded,
                    color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _t(context, 'Arbeitsbereich & Kategorien', 'Workspace & categories'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                OutlinedButton(
                  onPressed: () => _editTabLabels(context),
                  child: Text(_t(context, 'Tab-Namen', 'Tab names')),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              _t(context, 'Kategorien', 'Categories'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ...c.categories.map(
                  (cat) => InputChip(
                    label: Text(cat),
                    onDeleted: c.categories.length > 1
                        ? () async {
                            await store.removeCategory(cat);
                            onChanged();
                          }
                        : null,
                  ),
                ),
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 16),
                  label: Text(_t(context, 'Kategorie', 'Category')),
                  onPressed: () => _promptAdd(
                    context,
                    title: _t(context, 'Neue Kategorie', 'New category'),
                    hint: _t(context, 'z. B. 3D-Druck', 'e.g. 3D Printing'),
                    onAdd: store.addCategory,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              _t(context, 'Einheiten', 'Units'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ...c.units.map(
                  (u) => InputChip(
                    label: Text(u),
                    onDeleted: c.units.length > 1
                        ? () async {
                            await store.removeUnit(u);
                            onChanged();
                          }
                        : null,
                  ),
                ),
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 16),
                  label: Text(_t(context, 'Einheit', 'Unit')),
                  onPressed: () => _promptAdd(
                    context,
                    title: _t(context, 'Neue Einheit', 'New unit'),
                    hint: _t(context, 'z. B. Spule', 'e.g. Spool'),
                    onAdd: store.addUnit,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _WorkshopProgressRing extends StatelessWidget {
  const _WorkshopProgressRing({
    required this.progress,
    this.onVibrantBg = false,
  });

  final double progress;
  final bool onVibrantBg;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final clamped = progress.clamp(0.0, 1.0);
    final pct = (clamped * 100).round();
    return Semantics(
      label: _t(context, 'Gesamtfortschritt', 'Overall progress'),
      value: '$pct%',
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: clamped),
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) {
          if (onVibrantBg) {
            return Container(
              width: 86,
              height: 86,
              decoration: BoxDecoration(
                color: _ink,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.24),
                  width: 2,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black38,
                    blurRadius: 0,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 70,
                    height: 70,
                    child: CircularProgressIndicator(
                      value: value,
                      strokeWidth: 7.5,
                      backgroundColor: const Color(0xFF404758),
                      color: const Color(0xFFFFB800),
                      strokeCap: StrokeCap.round,
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$pct%',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          height: 1.05,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        _t(context, 'GESAMT', 'TOTAL'),
                        style: const TextStyle(
                          color: Color(0xFFFFB800),
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }
          return SizedBox(
            width: 58,
            height: 58,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  value: value,
                  strokeWidth: 6,
                  backgroundColor: scheme.surface.withValues(alpha: 0.65),
                  color: scheme.primary,
                  strokeCap: StrokeCap.round,
                ),
                Text(
                  '$pct%',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Adaptives 2-Spalten-Grid auf Desktop/Tablet (>= 680 px) und 1-Spalten-Liste
/// auf Smartphones (nach `flutter-build-responsive-layout`).
class _ResponsiveProjectGrid extends StatelessWidget {
  const _ResponsiveProjectGrid({required this.cards});

  final List<Widget> cards;

  @override
  Widget build(BuildContext context) {
    if (cards.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 680 || cards.length == 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: cards,
          );
        }
        final left = <Widget>[];
        final right = <Widget>[];
        for (var i = 0; i < cards.length; i++) {
          if (i.isEven) {
            left.add(cards[i]);
          } else {
            right.add(cards[i]);
          }
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: left,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: right,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Taktile Projektkarte mit sanftem Einblenden, Hover-Lift und Press-Scale.
class _InteractiveLiftCard extends StatefulWidget {
  const _InteractiveLiftCard({
    required this.accent,
    required this.child,
  });

  final Color accent;
  final Widget child;

  @override
  State<_InteractiveLiftCard> createState() => _InteractiveLiftCardState();
}

class _InteractiveLiftCardState extends State<_InteractiveLiftCard> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scale = _pressed ? 0.985 : (_hovered ? 1.01 : 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 10),
          child: child,
        ),
      ),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: Listener(
          onPointerDown: (_) => setState(() => _pressed = true),
          onPointerUp: (_) => setState(() => _pressed = false),
          onPointerCancel: (_) => setState(() => _pressed = false),
          child: AnimatedScale(
            scale: scale,
            duration: const Duration(milliseconds: 110),
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              transform: Matrix4.translationValues(
                0,
                _pressed ? 2 : (_hovered ? -2 : 0),
                0,
              ),
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                boxShadow: isDark
                    ? [
                        BoxShadow(
                          color: _hovered
                              ? widget.accent.withValues(alpha: 0.35)
                              : Colors.black.withValues(alpha: 0.55),
                          blurRadius: _hovered ? 12 : 0,
                          offset: Offset(0, _pressed ? 1 : 4),
                        ),
                      ]
                    : [
                        BoxShadow(
                          color: _ink,
                          blurRadius: 0,
                          offset: Offset(0, _pressed ? 1 : (_hovered ? 6 : 4)),
                        ),
                      ],
              ),
              child: Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(
                    color: isDark
                        ? (_hovered
                            ? widget.accent
                            : Colors.white.withValues(alpha: 0.26))
                        : _ink,
                    width: 2,
                  ),
                ),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
