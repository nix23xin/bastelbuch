import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:bastelprojekt_app/project_store.dart';

/// Notification service for Erinnerungen (Reminder).
/// Triggers:
/// - Schritt fällig: A step in a project is due (within 2 days)
/// - Material unter Minimum: A material's stock is at or below minimum
/// - Projekt überfällig: A project is overdue (due within 3 days)
class NotificationService {
  final FlutterLocalNotificationsPlugin _notifications;
  bool _initialized = false;

  NotificationService(this._notifications);

  /// Initialisiert das Plugin für Android, iOS und macOS.
  Future<void> initialize() async {
    if (_initialized) return;
    try {
      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        macOS: darwinSettings,
      );
      await _notifications.initialize(settings);
      _initialized = true;
    } catch (_) {
      // In Testumgebungen oder ohne Plattform-Plugin ignorieren
    }
  }

  /// Fragt Plattform-Benachrichtigungsberechtigungen an (Android 13+, iOS, macOS).
  Future<bool> requestPermissions() async {
    try {
      await initialize();
      final android = _notifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      final ios = _notifications
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>();
      final macos = _notifications
          .resolvePlatformSpecificImplementation<
              MacOSFlutterLocalNotificationsPlugin>();

      bool granted = true;
      if (android != null) {
        final res = await android.requestNotificationsPermission();
        if (res != null) granted = granted && res;
      }
      if (ios != null) {
        final res = await ios.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        if (res != null) granted = granted && res;
      }
      if (macos != null) {
        final res = await macos.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        if (res != null) granted = granted && res;
      }
      return granted;
    } catch (_) {
      return false;
    }
  }

  NotificationDetails _details({
    required String channelId,
    required String channelName,
    required String description,
    Importance importance = Importance.high,
  }) {
    final android = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: description,
      importance: importance,
    );
    const darwin = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    return NotificationDetails(android: android, iOS: darwin, macOS: darwin);
  }

  /// Prüft alle konkreten Auslöser und sendet passende Benachrichtigungen.
  /// Gibt die Anzahl ausgelöster Erinnerungen zurück.
  Future<int> checkAndNotifyTriggers({
    required List<CraftProject> projects,
    required List<CraftMaterial> materials,
    DateTime? now,
  }) async {
    final current = now ?? DateTime.now();
    var count = 0;

    // 1. Schritt fällig (innerhalb der nächsten 2 Tage) & Projekt überfällig (<= 3 Tage)
    final stepCutoff = current.add(const Duration(days: 2));
    final projectCutoff = current.add(const Duration(days: 3));
    for (final project in projects) {
      if (project.status == ProjectStatus.completed) continue;

      for (final step in project.steps) {
        if (!step.isDone &&
            step.dueDate != null &&
            !step.dueDate!.isAfter(stepCutoff)) {
          await stepDue(
            projectName: project.title,
            stepTitle: step.title,
            stepId: '${project.id}:${step.title}',
          );
          count++;
        }
      }

      if (project.targetDate != null &&
          !project.targetDate!.isAfter(projectCutoff)) {
        await projectOverdue(
          projectName: project.title,
          projectId: project.id,
        );
        count++;
      }
    }

    // 2. Material unter Minimum (verfügbare Menge <= minimumStock)
    for (final material in materials) {
      final minStock = material.minimumStock;
      if (minStock == null) continue;
      final reserved = projects.fold<double>(
        0,
        (sum, p) =>
            sum +
            p.materials
                .where((u) => u.materialId == material.id)
                .fold<double>(0, (s, u) => s + u.quantity),
      );
      final available = material.quantity - reserved;
      if (available <= minStock) {
        await materialUnderMinimum(
          materialName: material.name,
          currentStock: available.round(),
          minimumStock: minStock.round(),
          materialId: material.id,
        );
        count++;
      }
    }

    return count;
  }

  /// Plant eine tägliche Erinnerung (ohne Zusatzpaket `timezone`).
  Future<void> scheduleDailyReminder({
    String title = 'Bastelbuch Erinnerung',
    String body = 'Prüfe offene Arbeitsschritte und deinen Materialvorrat.',
  }) async {
    final details = _details(
      channelId: 'daily_channel',
      channelName: 'Tägliche Erinnerung',
      description: 'Tägliche Übersicht über offene Projekte und Vorrat',
      importance: Importance.defaultImportance,
    );
    try {
      await _notifications.periodicallyShow(
        9001,
        title,
        body,
        RepeatInterval.daily,
        details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (_) {}
  }

  /// Bricht geplante Benachrichtigungen ab.
  Future<void> cancelAll() async {
    try {
      await _notifications.cancelAll();
    } catch (_) {}
  }

  /// Trigger a notification when a step becomes due
  Future<void> stepDue({
    required String projectName,
    required String stepTitle,
    required String stepId,
  }) async {
    final details = _details(
      channelId: 'step_channel',
      channelName: 'Schritt Erinnerungen',
      description: 'Erinnerungen an fällige Projektschritte',
    );
    try {
      await _notifications.show(
        stepId.hashCode & 0x7fffffff,
        'Schritt fällig: $stepTitle',
        'Im Projekt "$projectName" ist der Schritt "$stepTitle" fällig.',
        details,
        payload: stepId,
      );
    } catch (_) {}
  }

  /// Trigger a notification when a material is at or below minimum stock
  Future<void> materialUnderMinimum({
    required String materialName,
    required int currentStock,
    required int minimumStock,
    required String materialId,
  }) async {
    final details = _details(
      channelId: 'material_channel',
      channelName: 'Material Erinnerungen',
      description: 'Erinnerungen bei Material unter Minimum',
    );
    try {
      await _notifications.show(
        ('mat:$materialId').hashCode & 0x7fffffff,
        'Material unter Minimum: $materialName',
        'Bestand: $currentStock von $minimumStock erforderlich.',
        details,
        payload: materialId,
      );
    } catch (_) {}
  }

  /// Trigger a notification when a project is overdue
  Future<void> projectOverdue({
    required String projectName,
    required String projectId,
  }) async {
    final details = _details(
      channelId: 'project_channel',
      channelName: 'Projekt Erinnerungen',
      description: 'Erinnerungen bei überfälligen Projekten',
    );
    try {
      await _notifications.show(
        ('proj:$projectId').hashCode & 0x7fffffff,
        'Projekt überfällig: $projectName',
        'Das Projekt "$projectName" ist überfällig und benötigt Aufmerksamkeit.',
        details,
        payload: projectId,
      );
    } catch (_) {}
  }

  /// Trigger a notification when a project step completion reminder is due
  Future<void> projectStepReminder({
    required String projectName,
    required int completedSteps,
    required int totalSteps,
    required String projectId,
  }) async {
    final details = _details(
      channelId: 'progress_channel',
      channelName: 'Projekt Fortschritt',
      description: 'Erinnerungen an Projektfortschritt',
      importance: Importance.low,
    );
    try {
      await _notifications.show(
        ('prog:$projectId').hashCode & 0x7fffffff,
        'Projektfortschritt: $projectName',
        'Fortschritt: $completedSteps von $totalSteps fertiggestellt.',
        details,
        payload: projectId,
      );
    } catch (_) {}
  }
}