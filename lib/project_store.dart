import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase/supabase.dart';

/// Gemeinsamer Krypto-Helfer für PBKDF2-HMAC-SHA256 (`ENC2:`) mit
/// Abwärtskompatibilität für bestehende `ENC:`-Daten.
class RecoveryCryptoHelper {
  static const legacyPrefix = 'ENC:';
  static const v2Prefix = 'ENC2:';
  static const v3Prefix = 'ENC3:';
  static const _pbkdf2Iterations = 10000;

  /// Deutlich teurere Schlüsselableitung für einmalig erzeugte Pakete
  /// (z. B. Projekt-Teilen mit kurzem Projekt-Code).
  static const strongPbkdf2Iterations = 200000;

  static bool isEncrypted(String data) =>
      data.startsWith(v3Prefix) ||
      data.startsWith(v2Prefix) ||
      data.startsWith(legacyPrefix);

  /// Verschlüsselt Text. Mit `strong: true` (`ENC3:`) wird PBKDF2 mit
  /// [strongPbkdf2Iterations] genutzt, sonst `ENC2:` mit 10.000 Iterationen
  /// (kompatibel mit bestehenden lokalen Daten).
  static String encryptText(
    String plaintext,
    String recoveryKey, {
    bool strong = false,
  }) {
    final random = Random.secure();
    final salt = Uint8List.fromList(
      List<int>.generate(16, (_) => random.nextInt(256)),
    );
    final key = _derivePbkdf2Key(
      recoveryKey,
      salt,
      strong ? strongPbkdf2Iterations : _pbkdf2Iterations,
    );
    final iv = enc.IV.fromSecureRandom(16);
    final encrypted = enc.Encrypter(enc.AES(key)).encrypt(plaintext, iv: iv);
    final combined = Uint8List.fromList([
      ...salt,
      ...iv.bytes,
      ...encrypted.bytes,
    ]);
    return '${strong ? v3Prefix : v2Prefix}${base64Encode(combined)}';
  }

  static String decryptText(String stored, String recoveryKey) {
    if (stored.startsWith(v3Prefix)) {
      final combined = base64Decode(stored.substring(v3Prefix.length));
      if (combined.length <= 32) {
        throw const FormatException('Invalid ENC3 payload');
      }
      final salt = Uint8List.sublistView(combined, 0, 16);
      final iv = enc.IV(Uint8List.sublistView(combined, 16, 32));
      final cipher = enc.Encrypted(Uint8List.sublistView(combined, 32));
      final key = _derivePbkdf2Key(recoveryKey, salt, strongPbkdf2Iterations);
      return enc.Encrypter(enc.AES(key)).decrypt(cipher, iv: iv);
    }
    if (stored.startsWith(v2Prefix)) {
      final combined = base64Decode(stored.substring(v2Prefix.length));
      if (combined.length <= 32) {
        throw const FormatException('Invalid ENC2 payload');
      }
      final salt = Uint8List.sublistView(combined, 0, 16);
      final iv = enc.IV(Uint8List.sublistView(combined, 16, 32));
      final cipher = enc.Encrypted(Uint8List.sublistView(combined, 32));
      final key = _derivePbkdf2Key(recoveryKey, salt);
      return enc.Encrypter(enc.AES(key)).decrypt(cipher, iv: iv);
    }
    if (stored.startsWith(legacyPrefix)) {
      final combined = base64Decode(stored.substring(legacyPrefix.length));
      final iv = enc.IV(combined.sublist(0, 16));
      final cipher = enc.Encrypted(combined.sublist(16));
      final key = _deriveLegacyKey(recoveryKey);
      return enc.Encrypter(enc.AES(key)).decrypt(cipher, iv: iv);
    }
    return stored;
  }

  static final List<int> _binaryMagic = utf8.encode('BBE2');

  /// Verschlüsselt binäre Foto-Daten client-seitig mit PBKDF2-HMAC-SHA256 + AES-256.
  static Uint8List encryptBytes(Uint8List plainBytes, String recoveryKey) {
    if (recoveryKey.isEmpty) return plainBytes;
    final random = Random.secure();
    final salt = Uint8List.fromList(
      List<int>.generate(16, (_) => random.nextInt(256)),
    );
    final key = _derivePbkdf2Key(recoveryKey, salt);
    final iv = enc.IV.fromSecureRandom(16);
    final encrypted =
        enc.Encrypter(enc.AES(key)).encryptBytes(plainBytes, iv: iv);
    return Uint8List.fromList([
      ..._binaryMagic,
      ...salt,
      ...iv.bytes,
      ...encrypted.bytes,
    ]);
  }

  /// Entschlüsselt binäre Foto-Daten (`BBE2`-Header). Unverschlüsselte Bytes
  /// werden unverändert zurückgegeben.
  static Uint8List decryptBytes(Uint8List storedBytes, String recoveryKey) {
    if (storedBytes.length > 36 &&
        storedBytes[0] == _binaryMagic[0] &&
        storedBytes[1] == _binaryMagic[1] &&
        storedBytes[2] == _binaryMagic[2] &&
        storedBytes[3] == _binaryMagic[3]) {
      final salt = Uint8List.sublistView(storedBytes, 4, 20);
      final iv = enc.IV(Uint8List.sublistView(storedBytes, 20, 36));
      final cipher = enc.Encrypted(Uint8List.sublistView(storedBytes, 36));
      final key = _derivePbkdf2Key(recoveryKey, salt);
      return Uint8List.fromList(
        enc.Encrypter(enc.AES(key)).decryptBytes(cipher, iv: iv),
      );
    }
    return storedBytes;
  }

  static enc.Key _derivePbkdf2Key(
    String recoveryKey,
    Uint8List salt, [
    int iterations = _pbkdf2Iterations,
  ]) {
    final passwordBytes = utf8.encode(recoveryKey);
    final hmac = Hmac(sha256, passwordBytes);
    final blockInput = Uint8List(salt.length + 4)..setAll(0, salt);
    blockInput[salt.length + 3] = 1; // Block-Index 1 (32 Byte = 1 SHA-256-Block)

    var u = Uint8List.fromList(hmac.convert(blockInput).bytes);
    final result = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = Uint8List.fromList(hmac.convert(u).bytes);
      for (var j = 0; j < 32; j++) {
        result[j] ^= u[j];
      }
    }
    return enc.Key(result);
  }

  static enc.Key _deriveLegacyKey(String recoveryKey) {
    final bytes = utf8.encode(recoveryKey);
    final keyBytes = Uint8List(32);
    for (var i = 0; i < 32; i++) {
      keyBytes[i] = bytes.isEmpty ? 0 : bytes[i % bytes.length];
    }
    return enc.Key(keyBytes);
  }
}

/// Sichere Ablage für den Wiederherstellungsschlüssel (macOS Keychain / Android Keystore)
/// mit Fallback für Testumgebungen ohne Plattform-Channel.
class SecureKeyVault {
  static const _keyName = 'bastelprojekt_recovery_key';
  static const _storage = FlutterSecureStorage();
  static const _authTokenName = 'bastelprojekt_auth_refresh_token';
  static const _shareCodesName = 'bastelprojekt_project_share_codes';
  static String? _memoryFallback;
  static String? _authTokenFallback;
  static Map<String, String> _shareCodesFallback = {};

  /// Projekt-Freigabe-Codes im sicheren Speicher (statt Klartext-SharedPreferences).
  static Future<Map<String, String>> readShareCodes() async {
    try {
      final raw = await _storage.read(key: _shareCodesName);
      if (raw == null || raw.isEmpty) {
        _shareCodesFallback = {};
        return {};
      }
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final mapped = decoded.map((k, v) => MapEntry(k, v.toString()));
      _shareCodesFallback = mapped;
      return mapped;
    } catch (_) {
      return Map<String, String>.from(_shareCodesFallback);
    }
  }

  static Future<void> writeShareCodes(Map<String, String> codes) async {
    _shareCodesFallback = Map<String, String>.from(codes);
    try {
      if (codes.isEmpty) {
        await _storage.delete(key: _shareCodesName);
      } else {
        await _storage.write(key: _shareCodesName, value: jsonEncode(codes));
      }
    } catch (_) {
      // Testumgebungen ohne Plattform-Channel: Memory-Fallback genügt
    }
  }

  /// Refresh-Token der Cloud-Anmeldung, damit der Login Neustarts überlebt.
  static Future<String?> readAuthToken() async {
    try {
      final value = await _storage.read(key: _authTokenName);
      if (value != null) _authTokenFallback = value;
      return value;
    } catch (_) {
      return _authTokenFallback;
    }
  }

  static Future<void> writeAuthToken(String token) async {
    _authTokenFallback = token;
    try {
      if (token.isEmpty) {
        await _storage.delete(key: _authTokenName);
      } else {
        await _storage.write(key: _authTokenName, value: token);
      }
    } catch (_) {
      // Testumgebungen ohne Plattform-Channel: Memory-Fallback genügt
    }
  }

  static Future<String?> readRecoveryKey() async {
    try {
      final value = await _storage.read(key: _keyName);
      if (value != null) _memoryFallback = value;
      return value;
    } catch (_) {
      return _memoryFallback;
    }
  }

  static Future<void> writeRecoveryKey(String key) async {
    _memoryFallback = key;
    try {
      if (key.isEmpty) {
        await _storage.delete(key: _keyName);
      } else {
        await _storage.write(key: _keyName, value: key);
      }
    } catch (_) {
      // In Testumgebungen ohne Plattform-Channel über _memoryFallback abgedeckt
    }
  }
}

enum ProjectStatus {
  planned,
  inWork,
  paused,
  completed,
}

extension ProjectStatusExtension on ProjectStatus {
  String get label {
    switch (this) {
      case ProjectStatus.planned:
        return 'Geplant';
      case ProjectStatus.inWork:
        return 'In Arbeit';
      case ProjectStatus.paused:
        return 'Pausiert';
      case ProjectStatus.completed:
        return 'Abgeschlossen';
    }
  }
}

class ProjectStep {
  final String title;
  final bool isDone;
  final DateTime? dueDate;

  const ProjectStep({
    required this.title,
    this.isDone = false,
    this.dueDate,
  });

  ProjectStep copyWith({
    String? title,
    bool? isDone,
    DateTime? dueDate,
    bool clearDueDate = false,
  }) {
    return ProjectStep(
      title: title ?? this.title,
      isDone: isDone ?? this.isDone,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
    );
  }

  factory ProjectStep.fromJson(Map<String, dynamic> json) {
    return ProjectStep(
      title: json['title'] as String,
      isDone: json['isDone'] as bool? ?? false,
      dueDate: json['dueDate'] != null
          ? DateTime.tryParse(json['dueDate'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'isDone': isDone,
      if (dueDate != null) 'dueDate': dueDate!.toIso8601String(),
    };
  }
}

class ProjectMaterialUsage {
  final String materialId;
  final double quantity;

  const ProjectMaterialUsage({
    required this.materialId,
    required this.quantity,
  });

  Map<String, dynamic> toMap() {
    return {
      'materialId': materialId,
      'quantity': quantity,
    };
  }

  factory ProjectMaterialUsage.fromMap(Map<String, dynamic> map) {
    return ProjectMaterialUsage(
      materialId: map['materialId'] as String,
      quantity: (map['quantity'] as num).toDouble(),
    );
  }
}

class CraftProject {
  final String id;
  final String title;
  final ProjectStatus status;
  final List<ProjectStep> steps;
  final List<ProjectMaterialUsage> materials;
  final String? deviceId;
  final DateTime? updatedAt;
  final DateTime? targetDate;
  final String? category;
  final List<String> tags;
  final double? cost;
  final double? timeSpentHours;
  final List<String> photoPaths;
  final String? whereILeftOff;
  final int counterValue;
  final Map<String, String> remotePhotoKeys;

  CraftProject({
    required this.id,
    required this.title,
    required this.status,
    required this.steps,
    this.materials = const [],
    this.deviceId,
    this.updatedAt,
    this.targetDate,
    this.category,
    this.tags = const [],
    this.cost,
    this.timeSpentHours,
    this.photoPaths = const [],
    this.whereILeftOff,
    this.counterValue = 0,
    this.remotePhotoKeys = const {},
  });

  CraftProject copyWith({
    String? id,
    String? title,
    ProjectStatus? status,
    List<ProjectStep>? steps,
    List<ProjectMaterialUsage>? materials,
    String? deviceId,
    DateTime? updatedAt,
    DateTime? targetDate,
    bool clearTargetDate = false,
    String? category,
    List<String>? tags,
    double? cost,
    bool clearCost = false,
    double? timeSpentHours,
    bool clearTimeSpentHours = false,
    List<String>? photoPaths,
    String? whereILeftOff,
    bool clearWhereILeftOff = false,
    int? counterValue,
    Map<String, String>? remotePhotoKeys,
  }) {
    return CraftProject(
      id: id ?? this.id,
      title: title ?? this.title,
      status: status ?? this.status,
      steps: steps ?? this.steps,
      materials: materials ?? this.materials,
      deviceId: deviceId ?? this.deviceId,
      updatedAt: updatedAt ?? this.updatedAt,
      targetDate: clearTargetDate ? null : (targetDate ?? this.targetDate),
      category: category ?? this.category,
      tags: tags ?? this.tags,
      cost: clearCost ? null : (cost ?? this.cost),
      timeSpentHours: clearTimeSpentHours
          ? null
          : (timeSpentHours ?? this.timeSpentHours),
      photoPaths: photoPaths ?? this.photoPaths,
      whereILeftOff:
          clearWhereILeftOff ? null : (whereILeftOff ?? this.whereILeftOff),
      counterValue: counterValue ?? this.counterValue,
      remotePhotoKeys: remotePhotoKeys ?? this.remotePhotoKeys,
    );
  }

  double get progress {
    if (steps.isEmpty) return 0;
    final completed = steps.where((step) => step.isDone).length;
    return completed / steps.length;
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'status': status.label,
      'steps': steps.map((step) => step.toJson()).toList(),
      'materials': materials.map((m) => m.toMap()).toList(),
      'deviceId': deviceId,
      'updatedAt': updatedAt?.toIso8601String(),
      if (targetDate != null) 'targetDate': targetDate!.toIso8601String(),
      if (category != null) 'category': category,
      if (tags.isNotEmpty) 'tags': tags,
      if (cost != null) 'cost': cost,
      if (timeSpentHours != null) 'timeSpentHours': timeSpentHours,
      if (photoPaths.isNotEmpty) 'photoPaths': photoPaths,
      if (whereILeftOff != null && whereILeftOff!.isNotEmpty)
        'whereILeftOff': whereILeftOff,
      if (counterValue != 0) 'counterValue': counterValue,
      if (remotePhotoKeys.isNotEmpty) 'remotePhotoKeys': remotePhotoKeys,
    };
  }

  factory CraftProject.fromMap(Map<String, dynamic> map) {
    final status = ProjectStatus.values
        .firstWhere(
          (e) => e.label == map['status'],
          orElse: () => ProjectStatus.planned,
        );
    final steps = (map['steps'] as List?)
            ?.map((json) => ProjectStep.fromJson(json as Map<String, dynamic>))
            .toList() ??
        [];
    final materials = (map['materials'] as List?)
            ?.map((json) => ProjectMaterialUsage.fromMap(json as Map<String, dynamic>))
            .toList() ??
        [];
    final tags = (map['tags'] as List?)?.map((e) => e.toString()).toList() ??
        const [];
    final photoPaths =
        (map['photoPaths'] as List?)?.map((e) => e.toString()).toList() ??
            const [];

    final remotePhotoKeys =
        (map['remotePhotoKeys'] as Map?)?.map(
              (k, v) => MapEntry(k.toString(), v.toString()),
            ) ??
            const <String, String>{};

    return CraftProject(
      id: map['id'] as String,
      title: map['title'] as String,
      status: status,
      steps: steps,
      materials: materials,
      deviceId: map['deviceId'] as String?,
      updatedAt: map['updatedAt'] != null
          ? DateTime.tryParse(map['updatedAt'] as String)
          : null,
      targetDate: map['targetDate'] != null
          ? DateTime.tryParse(map['targetDate'] as String)
          : null,
      category: map['category'] as String?,
      tags: tags,
      cost: (map['cost'] as num?)?.toDouble(),
      timeSpentHours: (map['timeSpentHours'] as num?)?.toDouble(),
      photoPaths: photoPaths,
      whereILeftOff: map['whereILeftOff'] as String?,
      counterValue: (map['counterValue'] as num?)?.toInt() ?? 0,
      remotePhotoKeys: remotePhotoKeys,
    );
  }
}

/// Gebündeltes Backup für JSON-Export und -Import.
class BackupBundle {
  final List<CraftProject> projects;
  final List<CraftMaterial> materials;
  final List<ProjectTemplate> templates;

  const BackupBundle({
    required this.projects,
    required this.materials,
    required this.templates,
  });
}

/// Gespeicherte Anordnung und Sichtbarkeit der Karten auf der Übersichtsseite.
class OverviewLayoutConfig {
  static const defaultOrder = ['actions', 'projects', 'summary'];

  final List<String> order;
  final Set<String> hidden;

  const OverviewLayoutConfig({
    this.order = defaultOrder,
    this.hidden = const {},
  });

  Map<String, dynamic> toMap() => {
        'order': order,
        'hidden': hidden.toList(),
      };

  factory OverviewLayoutConfig.fromMap(Map<String, dynamic> map) {
    final rawOrder = (map['order'] as List?)?.map((e) => e.toString()).toList();
    final order = (rawOrder != null && rawOrder.isNotEmpty)
        ? rawOrder
        : List<String>.from(defaultOrder);
    for (final id in defaultOrder) {
      if (!order.contains(id)) order.add(id);
    }
    final hidden =
        ((map['hidden'] as List?)?.map((e) => e.toString()) ?? const <String>[])
            .toSet();
    return OverviewLayoutConfig(order: order, hidden: hidden);
  }
}

/// Beschreibt einen Konflikt zwischen lokaler und Cloud-Version eines Projekts.
class ProjectConflict {
  final CraftProject local;
  final CraftProject cloud;

  const ProjectConflict({required this.local, required this.cloud});
}

/// Ergebnis eines Cloud-Abgleichs inklusive erkannter Konflikte.
class SyncResult {
  final List<CraftProject> merged;
  final List<ProjectConflict> conflicts;

  const SyncResult({required this.merged, required this.conflicts});
}

/// Konfigurierbare Farbpalette für die gesamte App (Primär, Akzent, Hintergrund).
class AppPalette {
  final String name;
  final int primaryValue;
  final int accentValue;
  final int canvasValue;

  const AppPalette({
    required this.name,
    required this.primaryValue,
    required this.accentValue,
    required this.canvasValue,
  });

  Color get primary => Color(primaryValue);
  Color get accent => Color(accentValue);
  Color get canvas => Color(canvasValue);

  /// Helle Flächen-Tönung passend zur Primärfarbe.
  Color get primaryWash => Color.lerp(Colors.white, primary, 0.14)!;

  /// Standard-Palette („Werkstatt“ – Neo-Tactile Electric Blue & Coral Pink).
  static const AppPalette werkstatt = AppPalette(
    name: 'Werkstatt',
    primaryValue: 0xFF0066FF,
    accentValue: 0xFFFF2E63,
    canvasValue: 0xFFF5F7FF,
  );

  static const AppPalette popKoralle = AppPalette(
    name: 'Pop-Koralle',
    primaryValue: 0xFFFF2E63,
    accentValue: 0xFFFFC400,
    canvasValue: 0xFFFFF5F7,
  );

  static const AppPalette mangoKnall = AppPalette(
    name: 'Mango-Knall',
    primaryValue: 0xFFFF5722,
    accentValue: 0xFF00BFA5,
    canvasValue: 0xFFFFF8F2,
  );

  static const AppPalette neonSmaragd = AppPalette(
    name: 'Neon-Smaragd',
    primaryValue: 0xFF00C853,
    accentValue: 0xFFAA00FF,
    canvasValue: 0xFFF2FFF7,
  );

  static const AppPalette beerenPop = AppPalette(
    name: 'Beeren-Pop',
    primaryValue: 0xFF7C4DFF,
    accentValue: 0xFFFF4081,
    canvasValue: 0xFFF8F4FF,
  );

  static const AppPalette elektroCyan = AppPalette(
    name: 'Elektro-Cyan',
    primaryValue: 0xFF00B0FF,
    accentValue: 0xFFFFD600,
    canvasValue: 0xFFF0FAFF,
  );

  static const AppPalette wald = AppPalette(
    name: 'Wald',
    primaryValue: 0xFF2F6652,
    accentValue: 0xFFC68B59,
    canvasValue: 0xFFF2F6F4,
  );

  static const AppPalette terrakotta = AppPalette(
    name: 'Terrakotta',
    primaryValue: 0xFF9C4F3B,
    accentValue: 0xFFD4A351,
    canvasValue: 0xFFFAF5F1,
  );

  static const AppPalette schiefer = AppPalette(
    name: 'Schiefer',
    primaryValue: 0xFF475577,
    accentValue: 0xFFE09F5A,
    canvasValue: 0xFFF3F4F8,
  );

  static const AppPalette lavendel = AppPalette(
    name: 'Lavendel',
    primaryValue: 0xFF6A4F84,
    accentValue: 0xFFD99B66,
    canvasValue: 0xFFF7F4FA,
  );

  static const AppPalette meer = AppPalette(
    name: 'Meer',
    primaryValue: 0xFF1F6E8C,
    accentValue: 0xFFE8B86D,
    canvasValue: 0xFFF1F7F9,
  );

  static const List<AppPalette> presets = [
    werkstatt,
    popKoralle,
    mangoKnall,
    neonSmaragd,
    beerenPop,
    elektroCyan,
    wald,
    terrakotta,
    schiefer,
    lavendel,
    meer,
  ];

  AppPalette copyWith({
    String? name,
    int? primaryValue,
    int? accentValue,
    int? canvasValue,
  }) {
    return AppPalette(
      name: name ?? this.name,
      primaryValue: primaryValue ?? this.primaryValue,
      accentValue: accentValue ?? this.accentValue,
      canvasValue: canvasValue ?? this.canvasValue,
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'primaryValue': primaryValue,
        'accentValue': accentValue,
        'canvasValue': canvasValue,
      };

  factory AppPalette.fromMap(Map<String, dynamic> map) {
    return AppPalette(
      name: map['name'] as String? ?? 'Benutzerdefiniert',
      primaryValue:
          (map['primaryValue'] as num?)?.toInt() ?? werkstatt.primaryValue,
      accentValue:
          (map['accentValue'] as num?)?.toInt() ?? werkstatt.accentValue,
      canvasValue:
          (map['canvasValue'] as num?)?.toInt() ?? werkstatt.canvasValue,
    );
  }
}

class WorkspaceCustomization {
  static const defaultCategories = [
    'Allgemein',
    'Holz',
    'Nähen',
    'Werkstatt',
    'Elektronik',
  ];

  static const defaultUnits = [
    'Stk.',
    'm',
    'cm',
    'g',
    'kg',
    'l',
    'Rolle',
    'Set',
  ];

  const WorkspaceCustomization({
    this.workbenchTitle,
    this.workbenchSubtitle,
    this.tabLabels = const {},
    this.categories = defaultCategories,
    this.units = defaultUnits,
    this.projectShareCodes = const {},
  });

  final String? workbenchTitle;
  final String? workbenchSubtitle;
  final Map<String, String> tabLabels;
  final List<String> categories;
  final List<String> units;
  final Map<String, String> projectShareCodes;

  WorkspaceCustomization copyWith({
    String? workbenchTitle,
    bool clearWorkbenchTitle = false,
    String? workbenchSubtitle,
    bool clearWorkbenchSubtitle = false,
    Map<String, String>? tabLabels,
    List<String>? categories,
    List<String>? units,
    Map<String, String>? projectShareCodes,
  }) {
    return WorkspaceCustomization(
      workbenchTitle: clearWorkbenchTitle
          ? null
          : (workbenchTitle ?? this.workbenchTitle),
      workbenchSubtitle: clearWorkbenchSubtitle
          ? null
          : (workbenchSubtitle ?? this.workbenchSubtitle),
      tabLabels: tabLabels ?? this.tabLabels,
      categories: categories ?? this.categories,
      units: units ?? this.units,
      projectShareCodes: projectShareCodes ?? this.projectShareCodes,
    );
  }

  Map<String, dynamic> toMap() => {
        if (workbenchTitle != null && workbenchTitle!.isNotEmpty)
          'workbenchTitle': workbenchTitle,
        if (workbenchSubtitle != null && workbenchSubtitle!.isNotEmpty)
          'workbenchSubtitle': workbenchSubtitle,
        if (tabLabels.isNotEmpty) 'tabLabels': tabLabels,
        'categories': categories,
        'units': units,
        if (projectShareCodes.isNotEmpty) 'projectShareCodes': projectShareCodes,
      };

  factory WorkspaceCustomization.fromMap(Map<String, dynamic> map) {
    final rawTabs = map['tabLabels'] as Map<String, dynamic>?;
    final rawCodes = map['projectShareCodes'] as Map<String, dynamic>?;
    final rawCats = (map['categories'] as List<dynamic>?)
            ?.map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList() ??
        defaultCategories;
    final rawUnits = (map['units'] as List<dynamic>?)
            ?.map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList() ??
        defaultUnits;
    return WorkspaceCustomization(
      workbenchTitle: map['workbenchTitle'] as String?,
      workbenchSubtitle: map['workbenchSubtitle'] as String?,
      tabLabels: rawTabs == null
          ? const {}
          : rawTabs.map((k, v) => MapEntry(k, v.toString())),
      categories: rawCats.isEmpty ? defaultCategories : rawCats,
      units: rawUnits.isEmpty ? defaultUnits : rawUnits,
      projectShareCodes: rawCodes == null
          ? const {}
          : rawCodes.map((k, v) => MapEntry(k, v.toString())),
    );
  }
}

class ProjectStore extends ChangeNotifier {
  ProjectStore({
    this.useCloudSync = false,
    this.recoveryKey = '',
    this.themeMode = ThemeMode.system,
    this.palette = AppPalette.werkstatt,
    this.languageCode = 'de',
    this.notificationsEnabled = true,
    CloudSyncService? cloudSync,
  }) : _cloudSync = cloudSync ?? CloudSyncService(),
       _changeJournal = ChangeJournal(changeType: 'store_init', targetId: '', oldValues: {}, newValues: {});

  bool useCloudSync;
  String recoveryKey;
  ThemeMode themeMode;
  AppPalette palette;
  String languageCode;
  bool notificationsEnabled;
  final CloudSyncService _cloudSync;
  ChangeJournal _changeJournal;

  CloudSyncService get cloudSync => _cloudSync;

  Locale get locale => Locale(languageCode);

  static const _localKey = 'projects_v1';
  static const _syncServiceKey = '_syncService';
  static const _recoveryKeyKey = '_recoveryKey';
  static const _themeModeKey = '_themeMode';
  static const _paletteKey = '_appPalette';
  static const _languageCodeKey = '_languageCode';
  static const _notificationsKey = '_notifications';
  static const _commentsKey = 'comments_v1';
  static const _notesKey = 'notes_v1';
  static const _changeJournalKey = 'change_journal_v1';
  static const _shoppingStatusKey = 'shopping_status_v1';
  static const _overviewLayoutKey = 'overview_layout_v1';
  static const _workspaceCustomizationKey = 'workspace_customization_v1';
  static const _maxJournalEntries = 200;

  final List<ChangeJournal> _changeHistory = [];
  OverviewLayoutConfig _overviewLayout = const OverviewLayoutConfig();
  WorkspaceCustomization _customization = const WorkspaceCustomization();

  /// Zuletzt gespeicherter Projektstand (Klartext-JSON) – verhindert, dass
  /// unveränderte Auto-Saves das Änderungsjournal fluten.
  String? _lastProjectsSnapshot;

  /// Ob in dieser Sitzung schon Cloud-Daten abgerufen wurden. Solange das nicht
  /// der Fall ist, wird eine leere lokale Liste nicht in die Cloud hochgeladen.
  bool _cloudPulled = false;

  OverviewLayoutConfig get overviewLayout => _overviewLayout;
  WorkspaceCustomization get customization => _customization;

  // Simple local persistence fallback (primary)
  late final Future<SharedPreferences> _localPrefs = SharedPreferences.getInstance();

  String _encrypt(String plaintext) =>
      RecoveryCryptoHelper.encryptText(plaintext, recoveryKey);

  String _decrypt(String stored) =>
      RecoveryCryptoHelper.decryptText(stored, recoveryKey);

  Future<List<CraftProject>> loadProjects() async {
    final prefs = await _localPrefs;

    // Try cloud sync first if enabled
    if (useCloudSync && _cloudSync.isConfigured) {
      final cloudData = await _cloudSync.downloadProjects();
      if (cloudData != null) _cloudPulled = true;
      if (cloudData != null && cloudData.isNotEmpty) {
        // Decrypt if recovery key is set and data is marked encrypted
        var decrypted = cloudData;
        if (recoveryKey.isNotEmpty &&
            RecoveryCryptoHelper.isEncrypted(decrypted)) {
          decrypted = _decrypt(decrypted);
        }
        try {
          final List<dynamic> list = jsonDecode(decrypted);
          final cloudProjects =
              list.map((json) => CraftProject.fromMap(json as Map<String, dynamic>)).toList();

          // Lokale Daten laden für Konflikt-Vergleich
          final localJson = prefs.getString(_localKey);
          List<CraftProject> localProjects = [];
          if (localJson != null) {
            var localDecrypted = localJson;
            if (recoveryKey.isNotEmpty &&
                RecoveryCryptoHelper.isEncrypted(localDecrypted)) {
              localDecrypted = _decrypt(localDecrypted);
            }
            try {
              final List<dynamic> localList = jsonDecode(localDecrypted);
              localProjects =
                  localList.map((json) => CraftProject.fromMap(json as Map<String, dynamic>)).toList();
            } catch (_) {
              // Lokale Daten ungültig – Cloud-Daten nehmen
            }
          }

          // Konfliktlösung: Letzter-schreibt-gewinnt basierend auf updatedAt
          final merged = mergeProjects(localProjects, cloudProjects);

          // Ergebnis lokal speichern für Offline-Nutzung
          await _saveProjectsLocally(merged);

          return merged;
        } catch (_) {
          // Cloud-Daten ungültig – auf lokale Daten fallen
        }
      }
    }

    // Local storage (primary)
    var jsonString = prefs.getString(_localKey);

    if (jsonString == null) {
      return [];
    }

    // Decrypt if recovery key is set and data is marked encrypted
    if (recoveryKey.isNotEmpty &&
        RecoveryCryptoHelper.isEncrypted(jsonString)) {
      jsonString = _decrypt(jsonString);
    }

    try {
      final List<dynamic> list = jsonDecode(jsonString);
      return list
          .map((json) => CraftProject.fromMap(json as Map<String, dynamic>))
          .toList();
    } catch (_) {
      // If JSON is invalid, throw FormatException without replacing the data
      throw FormatException('Invalid project storage data');
    }
  }

  /// Konfliktlösung für Projekte: "Letzter-schreibt-gewinnt" basierend auf
  /// `updatedAt`. Wenn ein Projekt in beiden Listen vorkommt (gleiche ID),
  /// gewinnt die neuere Version. Projekte, die nur in einer Liste vorkommen,
  /// werden beibehalten.
  /// Öffentlich für Testbarkeit der Cloud-Sync-Konfliktlösung.
  List<CraftProject> mergeProjects(
    List<CraftProject> local,
    List<CraftProject> cloud,
  ) {
    final merged = <CraftProject>[];
    final cloudById = <String, CraftProject>{};
    for (final c in cloud) {
      cloudById[c.id] = c;
    }

    for (final l in local) {
      final c = cloudById[l.id];
      if (c == null) {
        merged.add(l);
      } else {
        // Letzter-schreibt-gewinnt: vergleiche updatedAt
        final lTime = l.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final cTime = c.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        merged.add(lTime.isAfter(cTime) ? l : c);
      }
    }

    // Cloud-Projekte, die nicht lokal existieren, hinzufügen
    final localIds = local.map((p) => p.id).toSet();
    for (final c in cloud) {
      if (!localIds.contains(c.id)) {
        merged.add(c);
      }
    }

    return merged;
  }

  /// Speichert Projekte lokal (ohne Cloud-Upload).
  Future<void> _saveProjectsLocally(List<CraftProject> projects) async {
    final prefs = await _localPrefs;
    final plainJson = jsonEncode(
      projects.map((project) => project.toMap()).toList(),
    );
    var jsonString = plainJson;

    // Encrypt if recovery key is set
    if (recoveryKey.isNotEmpty) {
      jsonString = _encrypt(jsonString);
    }

    await prefs.setString(_localKey, jsonString);
    await prefs.setString(_syncServiceKey, useCloudSync ? 'supabase' : 'none');

    // Nur echte Änderungen protokollieren (nicht jeden unveränderten Auto-Save).
    final changed = _lastProjectsSnapshot != null &&
        _lastProjectsSnapshot != plainJson;
    final firstWithData = _lastProjectsSnapshot == null && projects.isNotEmpty;
    _lastProjectsSnapshot = plainJson;
    if (changed || firstWithData) {
      _logChange(ChangeJournal(
        changeType: 'projects_save',
        targetId: '',
        oldValues: {},
        newValues: {'count': projects.length},
      ));
    }
  }

  Future<void> saveProjects(List<CraftProject> projects) async {
    // Lokale Speicherung
    await _saveProjectsLocally(projects);

    // Cloud-Upload wenn aktiviert und konfiguriert. Eine leere lokale Liste
    // darf Cloud-Daten nicht überschreiben, solange nie synchronisiert wurde.
    final skipEmptyUpload = projects.isEmpty && !_cloudPulled;
    if (useCloudSync && _cloudSync.isConfigured && !skipEmptyUpload) {
      var jsonString = jsonEncode(
        projects.map((project) => project.toMap()).toList(),
      );
      if (recoveryKey.isNotEmpty) {
        jsonString = _encrypt(jsonString);
      }
      await _cloudSync.uploadProjects(jsonString);
    }
  }

  // --- Kommentare ---

  Future<List<Comment>> _loadAllComments() async {
    final prefs = await _localPrefs;
    final json = prefs.getString(_commentsKey);
    if (json == null) return [];
    try {
      final list = jsonDecode(json) as List;
      return list
          .map((e) => Comment.fromMap(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<Comment>> loadComments(String projectId) async {
    final all = await _loadAllComments();
    return all.where((c) => c.projectId == projectId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  Future<void> saveComment(String projectId, Comment comment) async {
    final prefs = await _localPrefs;
    final existing = await _loadAllComments();
    existing.add(comment);
    final jsonString = jsonEncode(
      existing.map((c) => c.toMap()).toList(),
    );
    await prefs.setString(_commentsKey, jsonString);
    notifyListeners();
  }

  Future<void> deleteComment(String commentId) async {
    final prefs = await _localPrefs;
    final existing = await _loadAllComments();
    if (existing.isEmpty) return;
    final comments = existing.where((c) => c.id != commentId).toList();
    await prefs.setString(
      _commentsKey,
      jsonEncode(comments.map((c) => c.toMap()).toList()),
    );
    notifyListeners();
  }

  // --- Notizen ---

  Future<List<ProjectNote>> _loadAllNotes() async {
    final prefs = await _localPrefs;
    final json = prefs.getString(_notesKey);
    if (json == null) return [];
    try {
      final list = jsonDecode(json) as List;
      return list
          .map((e) => ProjectNote.fromMap(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<ProjectNote>> loadNotes(String projectId) async {
    final all = await _loadAllNotes();
    return all.where((n) => n.projectId == projectId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  Future<void> saveNote(String projectId, ProjectNote note) async {
    final prefs = await _localPrefs;
    final existing = await _loadAllNotes();
    final updated = <ProjectNote>[...existing, note];
    await prefs.setString(
      _notesKey,
      jsonEncode(updated.map((n) => n.toMap()).toList()),
    );
    notifyListeners();
  }

  Future<void> deleteNote(String noteId) async {
    final prefs = await _localPrefs;
    final existing = await _loadAllNotes();
    if (existing.isEmpty) return;
    final notes = existing.where((n) => n.id != noteId).toList();
    await prefs.setString(
      _notesKey,
      jsonEncode(notes.map((n) => n.toMap()).toList()),
    );
    notifyListeners();
  }

  Future<void> updateNote(String noteId, String newContent) async {
    final prefs = await _localPrefs;
    final existing = await _loadAllNotes();
    if (existing.isEmpty) return;
    final updated = existing.map((n) {
      if (n.id != noteId) return n;
      return ProjectNote(
        id: n.id,
        projectId: n.projectId,
        content: newContent,
        createdAt: n.createdAt,
        updatedAt: DateTime.now(),
      );
    }).toList();
    await prefs.setString(
      _notesKey,
      jsonEncode(updated.map((n) => n.toMap()).toList()),
    );
    notifyListeners();
  }

  /// Chronologische Timeline eines Projekts: Notizen und Kommentare,
  /// sortiert nach Zeitstempel (neueste zuerst).
  Future<List<ProjectTimelineEntry>> getProjectTimeline(String projectId) async {
    final notes = await loadNotes(projectId);
    final comments = await loadComments(projectId);
    final entries = <ProjectTimelineEntry>[
      for (final n in notes)
        ProjectTimelineEntry(
          type: 'note',
          timestamp: n.createdAt,
          title: 'Notiz',
          subtitle: n.updatedAt != null ? 'Bearbeitet' : 'Erstellt',
          content: n.content,
        ),
      for (final c in comments)
        ProjectTimelineEntry(
          type: 'comment',
          timestamp: c.createdAt,
          title: 'Kommentar von ${c.authorName}',
          subtitle: '',
          content: c.text,
        ),
    ];
    entries.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return entries;
  }

  /// Erkennt echte Konflikte: gleiche Projekt-ID in beiden Listen mit
  /// unterschiedlichem Inhalt (Titel, Status, Schritte oder Materialien).
  List<ProjectConflict> detectProjectConflicts(
    List<CraftProject> local,
    List<CraftProject> cloud,
  ) {
    final cloudById = {for (final c in cloud) c.id: c};
    final conflicts = <ProjectConflict>[];
    for (final l in local) {
      final c = cloudById[l.id];
      if (c == null) continue;
      if (!_projectsContentEqual(l, c)) {
        conflicts.add(ProjectConflict(local: l, cloud: c));
      }
    }
    return conflicts;
  }

  bool _projectsContentEqual(CraftProject a, CraftProject b) {
    if (a.title != b.title ||
        a.status != b.status ||
        a.targetDate != b.targetDate ||
        a.category != b.category ||
        a.cost != b.cost ||
        a.timeSpentHours != b.timeSpentHours ||
        a.tags.length != b.tags.length ||
        a.photoPaths.length != b.photoPaths.length ||
        a.steps.length != b.steps.length ||
        a.materials.length != b.materials.length) {
      return false;
    }
    for (var i = 0; i < a.tags.length; i++) {
      if (a.tags[i] != b.tags[i]) return false;
    }
    for (var i = 0; i < a.photoPaths.length; i++) {
      if (a.photoPaths[i] != b.photoPaths[i]) return false;
    }
    for (var i = 0; i < a.steps.length; i++) {
      if (a.steps[i].title != b.steps[i].title ||
          a.steps[i].isDone != b.steps[i].isDone ||
          a.steps[i].dueDate != b.steps[i].dueDate) {
        return false;
      }
    }
    for (var i = 0; i < a.materials.length; i++) {
      if (a.materials[i].materialId != b.materials[i].materialId ||
          a.materials[i].quantity != b.materials[i].quantity) {
        return false;
      }
    }
    return true;
  }

  /// Entschlüsselt eine Cloud-Nutzlast (`encrypted_data`) und gibt die
  /// enthaltenen Projekte zurück. Ungültige Zeilen werden übersprungen.
  List<CraftProject> decodeCloudProjectsPayload(String rawPayload) {
    var decrypted = rawPayload;
    if (recoveryKey.isNotEmpty &&
        RecoveryCryptoHelper.isEncrypted(decrypted)) {
      decrypted = _decrypt(decrypted);
    }
    final decoded = jsonDecode(decrypted);
    if (decoded is List) {
      return decoded
          .map((json) => CraftProject.fromMap(json as Map<String, dynamic>))
          .toList();
    }
    if (decoded is Map<String, dynamic>) {
      return [CraftProject.fromMap(decoded)];
    }
    return [];
  }

  /// Synchronisiert Projekte aus der Cloud (über alle Geräte hinweg) und
  /// liefert neben der zusammengeführten Liste auch erkannte Konflikte.
  Future<SyncResult> syncProjectsWithConflicts() async {
    final localProjects = await _loadLocalProjectsOnly();
    if (!useCloudSync || !_cloudSync.isConfigured) {
      return SyncResult(merged: localProjects, conflicts: const []);
    }

    final cloudRows = await _cloudSync.downloadAllProjects();
    _cloudPulled = true;
    if (cloudRows.isEmpty) {
      return SyncResult(merged: localProjects, conflicts: const []);
    }

    // Neueste Version pro Projekt-ID über alle Geräte sammeln
    final cloudById = <String, CraftProject>{};
    var undecryptable = 0;
    for (final row in cloudRows) {
      final raw = row['encrypted_data'];
      if (raw is! String || raw.isEmpty) continue;
      try {
        final decoded = decodeCloudProjectsPayload(raw);
        for (final proj in decoded) {
          final existing = cloudById[proj.id];
          if (existing == null) {
            cloudById[proj.id] = proj;
          } else {
            final newTime =
                proj.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
            final oldTime =
                existing.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
            if (newTime.isAfter(oldTime)) {
              cloudById[proj.id] = proj;
            }
          }
        }
      } catch (_) {
        undecryptable++;
      }
    }

    final cloudProjects = cloudById.values.toList();
    if (cloudProjects.isEmpty) {
      if (undecryptable > 0) {
        _cloudSync.lastError =
            'Cloud-Daten konnten nicht entschlüsselt werden – prüfe deinen Wiederherstellungsschlüssel.';
      }
      return SyncResult(merged: localProjects, conflicts: const []);
    }

    final conflicts = detectProjectConflicts(localProjects, cloudProjects);
    final merged = mergeProjects(localProjects, cloudProjects);

    await _saveProjectsLocally(merged);

    _logChange(ChangeJournal(
      changeType: 'projects_sync_from_cloud',
      targetId: '',
      oldValues: {'count': localProjects.length},
      newValues: {
        'count': merged.length,
        'conflicts': conflicts.length,
        'source': 'cloud',
      },
    ));

    return SyncResult(merged: merged, conflicts: conflicts);
  }

  Future<List<CraftProject>> _loadLocalProjectsOnly() async {
    final prefs = await _localPrefs;
    var jsonString = prefs.getString(_localKey);
    if (jsonString == null) return [];
    if (recoveryKey.isNotEmpty &&
        RecoveryCryptoHelper.isEncrypted(jsonString)) {
      jsonString = _decrypt(jsonString);
    }
    try {
      final List<dynamic> list = jsonDecode(jsonString);
      return list
          .map((json) => CraftProject.fromMap(json as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Lade die neuesten Projektdaten aus der Cloud und merge with lokal.
  /// Gibt die zusammengeführten Projekte zurück.
  Future<List<CraftProject>> syncProjectsFromCloud() async {
    final result = await syncProjectsWithConflicts();
    return result.merged;
  }

  // --- Einkaufslisten-Status (persistent) ---

  Future<Map<String, ShoppingItemStatus>> loadShoppingStatuses() async {
    final prefs = await _localPrefs;
    final raw = prefs.getString(_shoppingStatusKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final result = <String, ShoppingItemStatus>{};
      for (final entry in map.entries) {
        final name = entry.value as String?;
        final status = ShoppingItemStatus.values.firstWhere(
          (s) => s.name == name,
          orElse: () => ShoppingItemStatus.pending,
        );
        result[entry.key] = status;
      }
      return result;
    } catch (_) {
      return {};
    }
  }

  Future<void> saveShoppingStatus(
    String materialId,
    ShoppingItemStatus status,
  ) async {
    final prefs = await _localPrefs;
    final current = await loadShoppingStatuses();
    current[materialId] = status;
    await prefs.setString(
      _shoppingStatusKey,
      jsonEncode({for (final e in current.entries) e.key: e.value.name}),
    );
    notifyListeners();
  }

  Future<void> clearShoppingStatuses() async {
    final prefs = await _localPrefs;
    await prefs.remove(_shoppingStatusKey);
    notifyListeners();
  }

  // --- Übersicht-Layout (persistent) ---

  Future<OverviewLayoutConfig> loadOverviewLayout() async {
    final prefs = await _localPrefs;
    final raw = prefs.getString(_overviewLayoutKey);
    if (raw == null || raw.isEmpty) {
      _overviewLayout = const OverviewLayoutConfig();
      return _overviewLayout;
    }
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      _overviewLayout = OverviewLayoutConfig.fromMap(map);
      return _overviewLayout;
    } catch (_) {
      _overviewLayout = const OverviewLayoutConfig();
      return _overviewLayout;
    }
  }

  Future<void> saveOverviewLayout(OverviewLayoutConfig config) async {
    _overviewLayout = config;
    final prefs = await _localPrefs;
    await prefs.setString(_overviewLayoutKey, jsonEncode(config.toMap()));
    notifyListeners();
  }

  // --- Arbeitsbereich-Personalisierung (Titel, Tabs, Kategorien, Einheiten, Projekt-Codes) ---

  Future<WorkspaceCustomization> loadWorkspaceCustomization() async {
    final prefs = await _localPrefs;
    final raw = prefs.getString(_workspaceCustomizationKey);
    final vaultCodes = await SecureKeyVault.readShareCodes();
    if (raw == null || raw.isEmpty) {
      _customization = WorkspaceCustomization(projectShareCodes: vaultCodes);
      return _customization;
    }
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final parsed = WorkspaceCustomization.fromMap(map);
      // Legacy-Migration: Klartext-Codes aus SharedPreferences in SecureKeyVault verschieben
      final mergedCodes = <String, String>{
        ...parsed.projectShareCodes,
        ...vaultCodes,
      };
      if (parsed.projectShareCodes.isNotEmpty) {
        await SecureKeyVault.writeShareCodes(mergedCodes);
        final sanitizedMap = Map<String, dynamic>.from(map)
          ..remove('projectShareCodes');
        await prefs.setString(
          _workspaceCustomizationKey,
          jsonEncode(sanitizedMap),
        );
      }
      _customization = parsed.copyWith(projectShareCodes: mergedCodes);
      return _customization;
    } catch (_) {
      _customization = WorkspaceCustomization(projectShareCodes: vaultCodes);
      return _customization;
    }
  }

  Future<void> saveWorkspaceCustomization(WorkspaceCustomization config) async {
    _customization = config;
    final prefs = await _localPrefs;
    final publicMap = Map<String, dynamic>.from(config.toMap())
      ..remove('projectShareCodes');
    await prefs.setString(
      _workspaceCustomizationKey,
      jsonEncode(publicMap),
    );
    await SecureKeyVault.writeShareCodes(config.projectShareCodes);
    notifyListeners();
  }

  Future<void> addCategory(String category) async {
    final trimmed = category.trim();
    if (trimmed.isEmpty || _customization.categories.contains(trimmed)) return;
    await saveWorkspaceCustomization(
      _customization.copyWith(
        categories: [..._customization.categories, trimmed],
      ),
    );
  }

  Future<void> removeCategory(String category) async {
    if (_customization.categories.length <= 1) return;
    final updated =
        _customization.categories.where((c) => c != category).toList();
    await saveWorkspaceCustomization(
      _customization.copyWith(categories: updated),
    );
  }

  Future<void> addUnit(String unit) async {
    final trimmed = unit.trim();
    if (trimmed.isEmpty || _customization.units.contains(trimmed)) return;
    await saveWorkspaceCustomization(
      _customization.copyWith(units: [..._customization.units, trimmed]),
    );
  }

  Future<void> removeUnit(String unit) async {
    if (_customization.units.length <= 1) return;
    final updated = _customization.units.where((u) => u != unit).toList();
    await saveWorkspaceCustomization(_customization.copyWith(units: updated));
  }

  Future<void> setProjectShareCode(String projectId, String? code) async {
    final updated = Map<String, String>.from(_customization.projectShareCodes);
    final trimmed = code?.trim() ?? '';
    if (trimmed.isEmpty) {
      updated.remove(projectId);
    } else {
      updated[projectId] = trimmed;
    }
    await saveWorkspaceCustomization(
      _customization.copyWith(projectShareCodes: updated),
    );
  }

  /// Synchronisiert ein einzelnes geteiltes Projekt live über seinen
  /// Projekt-Code in die `shared_projects`-Tabelle (Ende-zu-Ende verschlüsselt).
  Future<bool> pushSharedProjectLive(CraftProject project) async {
    final code = customization.projectShareCodes[project.id]?.trim() ?? '';
    if (code.isEmpty || !_cloudSync.isConfigured || _cloudSync.currentUserId == null) {
      return false;
    }
    final bundle = exportEncryptedProjectBundle(project, code);
    return _cloudSync.publishSharedProject(
      shareCode: code,
      encryptedBlob: bundle,
    );
  }

  /// Lädt die neueste Live-Version eines geteilten Projekts per Projekt-Code
  /// und behält dabei die lokale Projekt-ID bei.
  Future<CraftProject?> pullSharedProjectLive(String projectId) async {
    final code = customization.projectShareCodes[projectId]?.trim() ?? '';
    if (code.isEmpty || !_cloudSync.isConfigured || _cloudSync.currentUserId == null) {
      return null;
    }
    final blob = await _cloudSync.fetchSharedProject(shareCode: code);
    if (blob == null || blob.isEmpty) return null;
    final remote = importEncryptedProjectBundle(blob, code);
    return remote.copyWith(id: projectId);
  }

  /// Exportiert ein einzelnes Projekt mit einem eigenen Projekt-Code (`shareCode`),
  /// sodass der persönliche Haupt-Wiederherstellungsschlüssel geheim bleibt.
  static String exportEncryptedProjectBundle(
    CraftProject project,
    String shareCode,
  ) {
    final cleanCode = shareCode.trim();
    if (cleanCode.isEmpty) {
      throw ArgumentError('Projekt-Code darf nicht leer sein.');
    }
    final payload = jsonEncode(project.toMap());
    final encrypted = RecoveryCryptoHelper.encryptText(
      payload,
      cleanCode,
      strong: true,
    );
    return 'BASTELBUCH_SHARE_V1:$encrypted';
  }

  /// Entschlüsselt ein geteiltes Projekt-Bundle mit dem zugehörigen Projekt-Code
  /// und erzeugt eine neue lokale Projekt-ID, damit nichts überschrieben wird.
  static CraftProject importEncryptedProjectBundle(
    String bundleText,
    String shareCode,
  ) {
    const prefix = 'BASTELBUCH_SHARE_V1:';
    final raw = bundleText.trim();
    if (!raw.startsWith(prefix)) {
      throw const FormatException('Ungültiges Projekt-Teilen-Format.');
    }
    final cleanCode = shareCode.trim();
    if (cleanCode.isEmpty) {
      throw const FormatException('Projekt-Code fehlt.');
    }
    final decrypted = RecoveryCryptoHelper.decryptText(
      raw.substring(prefix.length),
      cleanCode,
    );
    final map = jsonDecode(decrypted) as Map<String, dynamic>;
    final parsed = CraftProject.fromMap(map);
    return parsed.copyWith(
      id: 'shared_${DateTime.now().microsecondsSinceEpoch}',
      updatedAt: DateTime.now(),
    );
  }

  // --- JSON-Backup Export & Import ---

  String exportBackupJson({
    required List<CraftProject> projects,
    required List<CraftMaterial> materials,
    required List<ProjectTemplate> templates,
  }) {
    final payload = {
      'version': 1,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'projects': projects.map((p) => p.toMap()).toList(),
      'materials': materials.map((m) => m.toMap()).toList(),
      'templates': templates.map((t) => t.toMap()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  BackupBundle importBackupJson(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Backup JSON muss ein Objekt sein.');
    }
    final projectsRaw = decoded['projects'];
    final materialsRaw = decoded['materials'];
    final templatesRaw = decoded['templates'];
    if (projectsRaw is! List || materialsRaw is! List || templatesRaw is! List) {
      throw const FormatException(
        'Backup JSON benötigt die Felder projects, materials und templates.',
      );
    }
    return BackupBundle(
      projects: projectsRaw
          .map((e) => CraftProject.fromMap(e as Map<String, dynamic>))
          .toList(),
      materials: materialsRaw
          .map((e) => CraftMaterial.fromMap(e as Map<String, dynamic>))
          .toList(),
      templates: templatesRaw
          .map((e) => ProjectTemplate.fromMap(e as Map<String, dynamic>))
          .toList(),
    );
  }

  // Credentials & encryption state
  String getRecoveryKey() => recoveryKey;
  Future<void> setRecoveryKey(String key) async {
    recoveryKey = key;
    await SecureKeyVault.writeRecoveryKey(key);
    final prefs = await _localPrefs;
    await prefs.remove(_recoveryKeyKey);
    notifyListeners();
  }

  Future<void> setSyncEnabled(bool enabled) async {
    useCloudSync = enabled;
    final prefs = await _localPrefs;
    await prefs.setString(_syncServiceKey, enabled ? 'supabase' : 'none');
    notifyListeners();
  }

  /// Letzter Eintrag des Veränderungs-Journals (für Offline-Sync & Konflikt-Erkennung).
  ChangeJournal get changeJournal => _changeJournal;

  /// In-Memory-Historie des Veränderungs-Journals (neueste am Ende).
  List<ChangeJournal> get changeHistory => List.unmodifiable(_changeHistory);

  /// Lädt das persistierte Veränderungs-Journal aus `shared_preferences`.
  Future<List<ChangeJournal>> loadChangeJournal() async {
    final prefs = await _localPrefs;
    final raw = prefs.getString(_changeJournalKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      final loaded = <ChangeJournal>[];
      for (final raw in list) {
        final entry = ChangeJournal.fromMap(raw as Map<String, dynamic>);
        // Altlasten: Dauer-Auto-Save-Einträge ohne Informationsgehalt überspringen
        if (entry.changeType == 'projects_save_full') continue;
        if (loaded.isNotEmpty &&
            loaded.last.changeType == entry.changeType &&
            jsonEncode(loaded.last.newValues) == jsonEncode(entry.newValues)) {
          continue;
        }
        loaded.add(entry);
      }
      _changeHistory
        ..clear()
        ..addAll(loaded);
      return loaded;
    } catch (_) {
      return [];
    }
  }

  /// Leert das persistierte Veränderungs-Journal.
  Future<void> clearChangeJournal() async {
    _changeHistory.clear();
    final prefs = await _localPrefs;
    await prefs.remove(_changeJournalKey);
    notifyListeners();
  }

  /// Einen Änderungseintrag im Journal protokollieren, persistieren und notifyListeners().
  void _logChange(ChangeJournal entry) {
    _changeJournal = entry;
    _changeHistory.add(entry);
    if (_changeHistory.length > _maxJournalEntries) {
      _changeHistory.removeRange(0, _changeHistory.length - _maxJournalEntries);
    }
    _persistJournal();
    notifyListeners();
  }

  Future<void> _persistJournal() async {
    try {
      final prefs = await _localPrefs;
      final encoded = jsonEncode(_changeHistory.map((e) => e.toMap()).toList());
      await prefs.setString(_changeJournalKey, encoded);
    } catch (_) {
      // Persistenzfehler blockiert keine Hauptoperation
    }
  }
  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    final prefs = await _localPrefs;
    await prefs.setString(_themeModeKey, mode.index.toString());
    notifyListeners();
  }

  Future<void> setPalette(AppPalette newPalette) async {
    palette = newPalette;
    final prefs = await _localPrefs;
    await prefs.setString(_paletteKey, jsonEncode(newPalette.toMap()));
    notifyListeners();
  }

  /// Sprachcode, z. B. 'de' oder 'en'.
  String getLanguageCode() => languageCode;
  Future<void> setLanguageCode(String code) async {
    languageCode = code;
    final prefs = await _localPrefs;
    await prefs.setString(_languageCodeKey, code);
    notifyListeners();
  }

  /// Ob Erinnerungen/Benachrichtigungen generell aktiv sind.
  bool getNotificationsEnabled() => notificationsEnabled;
  Future<void> setNotificationsEnabled(bool enabled) async {
    notificationsEnabled = enabled;
    final prefs = await _localPrefs;
    await prefs.setString(_notificationsKey, enabled ? '1' : '0');
    notifyListeners();
  }

  Future<void> deleteAccountAndLocalData() async {
    final uid = _cloudSync.currentUserId;
    if (uid != null) {
      await _cloudSync.deleteAccountData(userId: uid);
    }
    final prefs = await _localPrefs;
    for (final key in [
      _localKey,
      'materials_v1',
      'templates_v1',
      _commentsKey,
      _notesKey,
      _changeJournalKey,
      _shoppingStatusKey,
      _overviewLayoutKey,
      _workspaceCustomizationKey,
      _recoveryKeyKey,
      _syncServiceKey,
    ]) {
      await prefs.remove(key);
    }
    recoveryKey = '';
    useCloudSync = false;
    _lastProjectsSnapshot = null;
    _cloudPulled = false;
    _changeHistory.clear();
    _overviewLayout = const OverviewLayoutConfig();
    _customization = const WorkspaceCustomization();
    await SecureKeyVault.writeRecoveryKey('');
    await SecureKeyVault.writeAuthToken('');
    await SecureKeyVault.writeShareCodes(const {});
    notifyListeners();
  }

  /// Lädt gespeicherte Konfiguration (Wiederherstellungsschlüssel,
  /// Sync-Einstellung, Erscheinungsbild, Sprache, Benachrichtigungen)
  /// und wendet sie auf den Store an.
  Future<void> loadConfig() async {
    final prefs = await _localPrefs;
    final vaultKey = await SecureKeyVault.readRecoveryKey();
    final legacyKey = prefs.getString(_recoveryKeyKey) ?? '';
    if (vaultKey != null && vaultKey.isNotEmpty) {
      recoveryKey = vaultKey;
      if (legacyKey.isNotEmpty) {
        await prefs.remove(_recoveryKeyKey);
      }
    } else if (legacyKey.isNotEmpty) {
      recoveryKey = legacyKey;
      await SecureKeyVault.writeRecoveryKey(legacyKey);
      await prefs.remove(_recoveryKeyKey);
    } else {
      recoveryKey = '';
    }
    useCloudSync = prefs.getString(_syncServiceKey) == 'supabase';
    final savedTheme = prefs.getString(_themeModeKey);
    if (savedTheme != null) {
      themeMode = ThemeMode.values
          .firstWhere((e) => e.index.toString() == savedTheme, orElse: () => ThemeMode.system);
    }
    final savedPalette = prefs.getString(_paletteKey);
    if (savedPalette != null && savedPalette.isNotEmpty) {
      try {
        palette = AppPalette.fromMap(
          jsonDecode(savedPalette) as Map<String, dynamic>,
        );
      } catch (_) {
        palette = AppPalette.werkstatt;
      }
    }
    languageCode = prefs.getString(_languageCodeKey) ?? 'de';
    notificationsEnabled = prefs.getString(_notificationsKey) != '0';
    await loadWorkspaceCustomization();
    await loadOverviewLayout();
  }

  // Sync service status
  bool get syncEnabled => useCloudSync;
  String get syncService => useCloudSync ? 'supabase' : 'local-only';
}

// --- Shared material inventory ---

class CraftMaterial {
  final String id;
  final String name;
  final double quantity;
  final String unit;
  final String location;
  final String? category;
  final String? color;
  final String? size;
  final String? brand;
  final String? photoPath;
  final String? deviceId;
  final DateTime? updatedAt;
  final double? minimumStock;
  final double? unitPrice;

  CraftMaterial({
    required this.id,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.location,
    this.category,
    this.color,
    this.size,
    this.brand,
    this.photoPath,
    this.deviceId,
    this.updatedAt,
    this.minimumStock,
    this.unitPrice,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'quantity': quantity,
      'unit': unit,
      'location': location,
      'category': category,
      'color': color,
      'size': size,
      'brand': brand,
      'photoPath': photoPath,
      'deviceId': deviceId,
      'updatedAt': updatedAt?.toIso8601String(),
      if (minimumStock != null) 'minimumStock': minimumStock,
      if (unitPrice != null) 'unitPrice': unitPrice,
    };
  }

  factory CraftMaterial.fromMap(Map<String, dynamic> map) {
    return CraftMaterial(
      id: map['id'] as String,
      name: map['name'] as String,
      quantity: (map['quantity'] as num).toDouble(),
      unit: map['unit'] as String,
      location: map['location'] as String,
      category: map['category'] as String?,
      color: map['color'] as String?,
      size: map['size'] as String?,
      brand: map['brand'] as String?,
      photoPath: map['photoPath'] as String?,
      deviceId: map['deviceId'] as String?,
      updatedAt: map['updatedAt'] != null
          ? DateTime.tryParse(map['updatedAt'] as String)
          : null,
      minimumStock: (map['minimumStock'] as num?)?.toDouble(),
      unitPrice: (map['unitPrice'] as num?)?.toDouble(),
    );
  }
}

class MaterialStore {
  MaterialStore({this.recoveryKey = '', CloudSyncService? cloudSync})
      : _cloudSync = cloudSync ?? CloudSyncService();

  String recoveryKey;
  final CloudSyncService _cloudSync;

  static const _materialKey = 'materials_v1';

  late final Future<SharedPreferences> _localPrefs = SharedPreferences.getInstance();

  Future<List<CraftMaterial>> loadMaterials() async {
    final prefs = await _localPrefs;

    // Try cloud sync first if configured
    if (_cloudSync.isConfigured) {
      final cloudData = await _cloudSync.downloadMaterials();
      if (cloudData != null && cloudData.isNotEmpty) {
        var decrypted = cloudData;
        if (recoveryKey.isNotEmpty &&
            RecoveryCryptoHelper.isEncrypted(decrypted)) {
          decrypted = RecoveryCryptoHelper.decryptText(decrypted, recoveryKey);
        }
        try {
          final List<dynamic> list = jsonDecode(decrypted);
          return list
              .map((json) => CraftMaterial.fromMap(json as Map<String, dynamic>))
              .toList();
        } catch (_) {
          // Cloud-Daten ungültig – auf lokale Daten fallen
        }
      }
    }

    var jsonString = prefs.getString(_materialKey);

    if (jsonString == null) {
      return [];
    }

    if (recoveryKey.isNotEmpty &&
        RecoveryCryptoHelper.isEncrypted(jsonString)) {
      jsonString = RecoveryCryptoHelper.decryptText(jsonString, recoveryKey);
    }

    try {
      final List<dynamic> list = jsonDecode(jsonString);
      return list
          .map((json) => CraftMaterial.fromMap(json as Map<String, dynamic>))
          .toList();
    } catch (_) {
      throw FormatException('Invalid material storage data');
    }
  }

  Future<void> saveMaterials(List<CraftMaterial> materials) async {
    // Lokale Speicherung
    final prefs = await _localPrefs;
    var jsonString = jsonEncode(
      materials.map((m) => m.toMap()).toList(),
    );

    if (recoveryKey.isNotEmpty) {
      jsonString = RecoveryCryptoHelper.encryptText(jsonString, recoveryKey);
    }

    await prefs.setString(_materialKey, jsonString);

    // Cloud-Upload wenn konfiguriert
    if (_cloudSync.isConfigured) {
      var uploadJson = jsonEncode(
        materials.map((m) => m.toMap()).toList(),
      );
      if (recoveryKey.isNotEmpty) {
        uploadJson = RecoveryCryptoHelper.encryptText(uploadJson, recoveryKey);
      }
      await _cloudSync.uploadMaterials(uploadJson);
    }
  }

  /// Synchronisiert Materialien geräteübergreifend (Last-Write-Wins nach
  /// `updatedAt`), speichert lokal und lädt den zusammengeführten Stand hoch.
  Future<List<CraftMaterial>> syncMaterials(
    List<CraftMaterial> localMaterials,
  ) async {
    if (!_cloudSync.isConfigured) return localMaterials;
    final cloudRows = await _cloudSync.downloadAllMaterials();
    final byId = <String, CraftMaterial>{
      for (final m in localMaterials) m.id: m,
    };
    var undecryptable = 0;

    for (final row in cloudRows) {
      final raw = row['encrypted_data'];
      if (raw is! String || raw.isEmpty) continue;
      try {
        var decrypted = raw;
        if (recoveryKey.isNotEmpty &&
            RecoveryCryptoHelper.isEncrypted(decrypted)) {
          decrypted = RecoveryCryptoHelper.decryptText(decrypted, recoveryKey);
        }
        final decoded = jsonDecode(decrypted);
        final list = decoded is List ? decoded : <dynamic>[];
        for (final item in list) {
          final mat = CraftMaterial.fromMap(item as Map<String, dynamic>);
          final existing = byId[mat.id];
          if (existing == null) {
            byId[mat.id] = mat;
          } else {
            final newTime =
                mat.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
            final oldTime =
                existing.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
            if (newTime.isAfter(oldTime)) {
              byId[mat.id] = mat;
            }
          }
        }
      } catch (_) {
        undecryptable++;
      }
    }

    if (undecryptable > 0 && byId.length == localMaterials.length) {
      _cloudSync.lastError ??=
          'Materialien aus der Cloud konnten nicht entschlüsselt werden – prüfe deinen Wiederherstellungsschlüssel.';
    }

    final merged = byId.values.toList();
    if (merged.isNotEmpty) {
      await saveMaterials(merged);
    }
    return merged;
  }

  String getRecoveryKey() => recoveryKey;
  Future<void> setRecoveryKey(String key) async {
    recoveryKey = key;
    await SecureKeyVault.writeRecoveryKey(key);
  }

  Future<void> deductMaterials(List<ProjectMaterialUsage> usages) async {
    final materials = await loadMaterials();
    final updated = <CraftMaterial>[];
    for (final m in materials) {
      final usage = usages.where((u) => u.materialId == m.id).firstOrNull;
      if (usage != null) {
        updated.add(CraftMaterial(
          id: m.id,
          name: m.name,
          quantity: (m.quantity - usage.quantity).clamp(0, double.infinity),
          unit: m.unit,
          location: m.location,
          category: m.category,
          color: m.color,
          size: m.size,
          brand: m.brand,
          photoPath: m.photoPath,
          deviceId: m.deviceId,
          updatedAt: DateTime.now(),
          minimumStock: m.minimumStock,
        ));
      } else {
        updated.add(m);
      }
    }
    await saveMaterials(updated);
  }

  /// Erhöht den Bestand eines vorhandenen Materials nach bestätigtem Einkauf.
  Future<void> addMaterialStock(String materialId, double quantity) async {
    if (quantity <= 0) return;
    final materials = await loadMaterials();
    final updated = materials.map((m) {
      if (m.id != materialId) return m;
      return CraftMaterial(
        id: m.id,
        name: m.name,
        quantity: m.quantity + quantity,
        unit: m.unit,
        location: m.location,
        category: m.category,
        color: m.color,
        size: m.size,
        brand: m.brand,
        photoPath: m.photoPath,
        deviceId: m.deviceId,
        updatedAt: DateTime.now(),
        minimumStock: m.minimumStock,
      );
    }).toList();
    await saveMaterials(updated);
  }

  /// Aggregates the materials needed across all projects and compares them
  /// against the on-hand inventory. Returns only materials with a shortfall,
  /// one entry per material, bundled across projects.
  List<ShoppingItem> shoppingList({
    required List<CraftProject> projects,
    required List<CraftMaterial> materials,
  }) {
    final needed = <String, double>{};
    for (final project in projects) {
      for (final usage in project.materials) {
        needed[usage.materialId] =
            (needed[usage.materialId] ?? 0) + usage.quantity;
      }
    }

    final items = <ShoppingItem>[];
    for (final entry in needed.entries) {
      CraftMaterial? material;
      for (final m in materials) {
        if (m.id == entry.key) {
          material = m;
          break;
        }
      }
      final onHand = material?.quantity ?? 0;
      final missing = (entry.value - onHand).clamp(0, double.infinity).toDouble();
      if (missing > 0) {
        items.add(ShoppingItem(
          material: material ??
              CraftMaterial(
                id: entry.key,
                name: '',
                quantity: 0,
                unit: '',
                location: '',
              ),
          needed: entry.value.toDouble(),
          onHand: onHand,
          missing: missing,
        ));
      }
    }
    return items;
  }
}

enum ShoppingItemStatus { pending, confirmed, cancelled }

class ShoppingItem {
  final CraftMaterial material;
  final double needed;
  final double onHand;
  final double missing;
  final ShoppingItemStatus status;

  const ShoppingItem({
    required this.material,
    required this.needed,
    required this.onHand,
    required this.missing,
    this.status = ShoppingItemStatus.pending,
  });

  double? get estimatedCost =>
      material.unitPrice == null ? null : missing * material.unitPrice!;
}

// --- Kommentare ---

class Comment {
  final String id;
  final String projectId;
  final String? stepId;
  final String authorId;
  final String authorName;
  final String text;
  final DateTime createdAt;

  const Comment({
    required this.id,
    required this.projectId,
    this.stepId,
    required this.authorId,
    required this.authorName,
    required this.text,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'project_id': projectId,
      'step_id': stepId,
      'author_id': authorId,
      'author_name': authorName,
      'text': text,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory Comment.fromMap(Map<String, dynamic> map) {
    return Comment(
      id: map['id'] as String,
      projectId: map['project_id'] as String,
      stepId: map['step_id'] as String?,
      authorId: map['author_id'] as String,
      authorName: map['author_name'] as String,
      text: map['text'] as String,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}

/// Eine Notiz zu einem Projekt.
class ProjectNote {
  final String id;
  final String projectId;
  final String content;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const ProjectNote({
    required this.id,
    required this.projectId,
    required this.content,
    required this.createdAt,
    this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'project_id': projectId,
      'content': content,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
    };
  }

  factory ProjectNote.fromMap(Map<String, dynamic> map) {
    return ProjectNote(
      id: map['id'] as String,
      projectId: map['project_id'] as String,
      content: map['content'] as String,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'] as String)
          : null,
    );
  }
}

/// Ein Eintrag in der Projekt-Timeline (Notiz oder Kommentar).
class ProjectTimelineEntry {
  final String type; // 'note' | 'comment'
  final DateTime timestamp;
  final String title;
  final String subtitle;
  final String content;

  const ProjectTimelineEntry({
    required this.type,
    required this.timestamp,
    required this.title,
    required this.subtitle,
    required this.content,
  });
}

// --- Projekt-Vorlagen ---

class ProjectTemplate {
  final String id;
  final String name;
  final String category;
  final List<ProjectStep> steps;
  final List<ProjectMaterialUsage> materials;
  final String? deviceId;
  final DateTime? updatedAt;

  const ProjectTemplate({
    required this.id,
    required this.name,
    required this.category,
    this.steps = const [],
    this.materials = const [],
    this.deviceId,
    this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'category': category,
      'steps': steps.map((step) => step.toJson()).toList(),
      'materials': materials.map((m) => m.toMap()).toList(),
      'deviceId': deviceId,
      'updatedAt': updatedAt?.toIso8601String(),
    };
  }

  factory ProjectTemplate.fromMap(Map<String, dynamic> map) {
    return ProjectTemplate(
      id: map['id'] as String,
      name: map['name'] as String,
      category: map['category'] as String? ?? 'Allgemein',
      steps: (map['steps'] as List?)
              ?.map((json) => ProjectStep.fromJson(json as Map<String, dynamic>))
              .toList() ??
          [],
      materials: (map['materials'] as List?)
              ?.map((json) => ProjectMaterialUsage.fromMap(json as Map<String, dynamic>))
              .toList() ??
          [],
      deviceId: map['deviceId'] as String?,
      updatedAt: map['updatedAt'] != null
          ? DateTime.tryParse(map['updatedAt'] as String)
          : null,
    );
  }

  CraftProject toProject(String projectId) {
    return CraftProject(
      id: projectId,
      title: name,
      status: ProjectStatus.planned,
      category: category,
      steps: steps.map((s) => s.copyWith(isDone: false)).toList(),
      materials: materials,
      updatedAt: DateTime.now(),
    );
  }
}

/// Persistenz für Projekt-Vorlagen (Key: templates_v1).
class TemplateStore {
  TemplateStore({this.recoveryKey = '', CloudSyncService? cloudSync})
      : _cloudSync = cloudSync ?? CloudSyncService();

  String recoveryKey;
  final CloudSyncService _cloudSync;

  static const _templateKey = 'templates_v1';

  late final Future<SharedPreferences> _localPrefs = SharedPreferences.getInstance();

  Future<List<ProjectTemplate>> loadTemplates() async {
    final prefs = await _localPrefs;

    // Try cloud sync first if configured
    if (_cloudSync.isConfigured) {
      final cloudData = await _cloudSync.downloadTemplates();
      if (cloudData != null && cloudData.isNotEmpty) {
        var decrypted = cloudData;
        if (recoveryKey.isNotEmpty &&
            RecoveryCryptoHelper.isEncrypted(decrypted)) {
          decrypted = RecoveryCryptoHelper.decryptText(decrypted, recoveryKey);
        }
        try {
          final List<dynamic> list = jsonDecode(decrypted);
          return list
              .map((json) => ProjectTemplate.fromMap(json as Map<String, dynamic>))
              .toList();
        } catch (_) {
          // Cloud-Daten ungültig – auf lokale Daten fallen
        }
      }
    }

    var jsonString = prefs.getString(_templateKey);

    if (jsonString == null) {
      return [];
    }

    if (recoveryKey.isNotEmpty &&
        RecoveryCryptoHelper.isEncrypted(jsonString)) {
      jsonString = RecoveryCryptoHelper.decryptText(jsonString, recoveryKey);
    }

    try {
      final List<dynamic> list = jsonDecode(jsonString);
      return list
          .map((json) => ProjectTemplate.fromMap(json as Map<String, dynamic>))
          .toList();
    } catch (_) {
      throw FormatException('Invalid template storage data');
    }
  }

  Future<void> saveTemplates(List<ProjectTemplate> templates) async {
    // Lokale Speicherung
    final prefs = await _localPrefs;
    var jsonString = jsonEncode(
      templates.map((t) => t.toMap()).toList(),
    );

    if (recoveryKey.isNotEmpty) {
      jsonString = RecoveryCryptoHelper.encryptText(jsonString, recoveryKey);
    }

    await prefs.setString(_templateKey, jsonString);

    // Cloud-Upload wenn konfiguriert
    if (_cloudSync.isConfigured) {
      var uploadJson = jsonEncode(
        templates.map((t) => t.toMap()).toList(),
      );
      if (recoveryKey.isNotEmpty) {
        uploadJson = RecoveryCryptoHelper.encryptText(uploadJson, recoveryKey);
      }
      await _cloudSync.uploadTemplates(uploadJson);
    }
  }

  /// Synchronisiert Vorlagen geräteübergreifend (Last-Write-Wins nach
  /// `updatedAt`), speichert lokal und lädt den zusammengeführten Stand hoch.
  Future<List<ProjectTemplate>> syncTemplates(
    List<ProjectTemplate> localTemplates,
  ) async {
    if (!_cloudSync.isConfigured) return localTemplates;
    final cloudRows = await _cloudSync.downloadAllTemplates();
    final byId = <String, ProjectTemplate>{
      for (final t in localTemplates) t.id: t,
    };
    var undecryptable = 0;

    for (final row in cloudRows) {
      final raw = row['encrypted_data'];
      if (raw is! String || raw.isEmpty) continue;
      try {
        var decrypted = raw;
        if (recoveryKey.isNotEmpty &&
            RecoveryCryptoHelper.isEncrypted(decrypted)) {
          decrypted = RecoveryCryptoHelper.decryptText(decrypted, recoveryKey);
        }
        final decoded = jsonDecode(decrypted);
        final list = decoded is List ? decoded : <dynamic>[];
        for (final item in list) {
          final tpl = ProjectTemplate.fromMap(item as Map<String, dynamic>);
          final existing = byId[tpl.id];
          if (existing == null) {
            byId[tpl.id] = tpl;
          } else {
            final newTime =
                tpl.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
            final oldTime =
                existing.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
            if (newTime.isAfter(oldTime)) {
              byId[tpl.id] = tpl;
            }
          }
        }
      } catch (_) {
        undecryptable++;
      }
    }

    if (undecryptable > 0 && byId.length == localTemplates.length) {
      _cloudSync.lastError ??=
          'Vorlagen aus der Cloud konnten nicht entschlüsselt werden – prüfe deinen Wiederherstellungsschlüssel.';
    }

    final merged = byId.values.toList();
    if (merged.isNotEmpty) {
      await saveTemplates(merged);
    }
    return merged;
  }

  Future<void> addTemplate(ProjectTemplate template) async {
    final templates = await loadTemplates();
    templates.add(template);
    await saveTemplates(templates);
  }

  Future<void> deleteTemplate(String id) async {
    final templates = await loadTemplates();
    templates.removeWhere((t) => t.id == id);
    await saveTemplates(templates);
  }
}

/// Cloud-Synchronisation via Supabase.
///
/// Die API-Klell müssen über `--dart-define=SUPABASE_URL=...`
/// und `--dart-define=SUPABASE_ANON_KEY=...` beim Kompilieren übergeben
/// werden. Ohne konfigurierte Keys wird Cloud-Sync deaktiviert und
/// sämtliche Operationen fallen auf lokalen `shared_preferences`-Speicher zurück.
///
/// Veränderungs-Journal für Offline-Synchronisation.
/// Jede lokale Änderung wird mit Timestamp, Geräte-ID und Veränderungstyp
/// protokolliert, damit beim Wiederverbinden Konflikte erkannt werden können.
class ChangeJournal {
  final String changeType;
  final String targetId;
  final Map<String, dynamic> oldValues;
  final Map<String, dynamic> newValues;
  final DateTime timestamp;
  final String deviceId;

  ChangeJournal({
    required this.changeType,
    required this.targetId,
    required this.oldValues,
    required this.newValues,
    DateTime? timestamp,
    String? deviceId,
  })  : timestamp = timestamp ?? DateTime.now(),
        deviceId = deviceId ?? _generateDeviceId();

  Map<String, dynamic> toMap() {
    return {
      'changeType': changeType,
      'targetId': targetId,
      'oldValues': oldValues,
      'newValues': newValues,
      'timestamp': timestamp.toIso8601String(),
      'deviceId': deviceId,
    };
  }

  static ChangeJournal fromMap(Map<String, dynamic> map) {
    return ChangeJournal(
      changeType: map['changeType'] as String,
      targetId: map['targetId'] as String,
      oldValues: Map<String, dynamic>.from(map['oldValues'] as Map),
      newValues: Map<String, dynamic>.from(map['newValues'] as Map),
      timestamp: DateTime.parse(map['timestamp'] as String),
      deviceId: map['deviceId'] as String?,
    );
  }

  static String _generateDeviceId() {
    // Generiere eine neue Geräte-ID (wird nicht persistiert über SharedPreferences;
    // für persistente IDs siehe ProjectStore.deviceId() async-Methode)
    final newId = '${DateTime.now().millisecondsSinceEpoch}-${_randomString(8)}';
    return newId;
  }

  static String _randomString(int len) {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final random = Random.secure();
    final buffer = StringBuffer();
    for (var i = 0; i < len; i++) {
      buffer.write(chars[random.nextInt(chars.length)]);
    }
    return buffer.toString();
  }
}

class CloudSyncService {
  static const _supabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: '');
  static const _supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: '');

  static const _deviceIdKey = '_device_id';
  static const _projectsTable = 'projects';
  static const _materialsTable = 'materials';
  static const _templatesTable = 'templates';
  static const _photosBucket = 'bastelbuch-photos';

  SupabaseClient? _client;
  String? _deviceId;

  SupabaseClient get _supabase {
    _client ??= SupabaseClient(
      _supabaseUrl,
      _supabaseAnonKey,
      authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
    );
    if (!_authListenerAttached) {
      _authListenerAttached = true;
      _client!.auth.onAuthStateChange.listen((state) {
        final token = state.session?.refreshToken;
        if (token != null && token.isNotEmpty) {
          SecureKeyVault.writeAuthToken(token);
        } else if (state.event == AuthChangeEvent.signedOut) {
          SecureKeyVault.writeAuthToken('');
        }
      });
    }
    return _client!;
  }

  bool _authListenerAttached = false;
  Future<void>? _restoreFuture;

  /// Stellt eine zuvor gespeicherte Anmeldung wieder her (einmal pro Start,
  /// mit Zeitlimit, damit Offline-Starts nicht blockieren).
  Future<void> restoreSession() {
    return _restoreFuture ??= _restoreSessionImpl();
  }

  Future<void> _restoreSessionImpl() async {
    if (!isConfigured) return;
    try {
      if (_supabase.auth.currentUser != null) return;
      final token = await SecureKeyVault.readAuthToken();
      if (token == null || token.isEmpty) return;
      await _supabase.auth
          .setSession(token)
          .timeout(const Duration(seconds: 8));
    } on AuthException {
      // Token abgelaufen/widerrufen – nicht erneut versuchen
      await SecureKeyVault.writeAuthToken('');
    } catch (_) {
      // Offline oder Zeitüberschreitung: Token bleibt für den nächsten Start erhalten
    }
  }

  /// Ob Supabase-URL und Anon-Key konfiguriert sind.
  bool get isConfigured =>
      _supabaseUrl.isNotEmpty && _supabaseAnonKey.isNotEmpty;

  /// Gibt eine stabile Geräte-ID zurück (wird beim ersten Aufruf erzeugt
  /// und in `shared_preferences` persistiert).
  Future<String> deviceId() async {
    if (_deviceId != null) return _deviceId!;
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_deviceIdKey);
    if (stored != null && stored.isNotEmpty) {
      _deviceId = stored;
    } else {
      _deviceId = '${DateTime.now().millisecondsSinceEpoch}-${_randomString(8)}';
      await prefs.setString(_deviceIdKey, _deviceId!);
    }
    return _deviceId!;
  }

  static String _randomString(int len) {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final rng = Random.secure();
    final result = StringBuffer();
    for (var i = 0; i < len; i++) {
      result.write(chars[rng.nextInt(chars.length)]);
    }
    return result.toString();
  }

  // ── Projekte ────────────────────────────────────────────────────────

  static const _sharedProjectsTable = 'shared_projects';

  /// Berechnet einen stabilen SHA-256-Hash des normalisierten Projekt-Codes.
  static String hashShareCode(String shareCode) {
    final normalized = shareCode.trim().toUpperCase();
    return sha256.convert(utf8.encode(normalized)).toString();
  }

  /// Speichert ein verschlüsseltes Projekt-Bundle live in `shared_projects`.
  Future<bool> publishSharedProject({
    required String shareCode,
    required String encryptedBlob,
  }) async {
    if (!isConfigured || shareCode.trim().isEmpty) return false;
    lastError = null;
    try {
      final uid = currentUserId;
      if (uid == null) {
        lastError = 'Nicht angemeldet – bitte zuerst im Cloud-Konto anmelden.';
        return false;
      }
      final hash = hashShareCode(shareCode);
      final existing = await _supabase
          .from(_sharedProjectsTable)
          .select('share_code_hash')
          .eq('share_code_hash', hash)
          .maybeSingle();
      final now = DateTime.now().toUtc().toIso8601String();
      if (existing == null) {
        await _supabase.from(_sharedProjectsTable).insert({
          'share_code_hash': hash,
          'owner_id': uid,
          'encrypted_blob': encryptedBlob,
          'updated_at': now,
        });
      } else {
        await _supabase.from(_sharedProjectsTable).update({
          'encrypted_blob': encryptedBlob,
          'updated_at': now,
        }).eq('share_code_hash', hash);
      }
      return true;
    } catch (e) {
      lastError = 'Live-Share-Upload fehlgeschlagen: $e';
      return false;
    }
  }

  /// Ruft das neueste verschlüsselte Projekt-Bundle für einen Projekt-Code ab.
  Future<String?> fetchSharedProject({required String shareCode}) async {
    if (!isConfigured || shareCode.trim().isEmpty) return null;
    lastError = null;
    try {
      final hash = hashShareCode(shareCode);
      final row = await _supabase
          .from(_sharedProjectsTable)
          .select('encrypted_blob')
          .eq('share_code_hash', hash)
          .maybeSingle();
      return row?['encrypted_blob'] as String?;
    } catch (e) {
      lastError = 'Live-Share-Download fehlgeschlagen: $e';
      return null;
    }
  }

  /// Lädt die neuesten verschlüsselten Projektdaten aus der Cloud.
  /// Gibt `null` zurück, wenn Cloud nicht konfiguriert oder kein Datensatz vorhanden.
  Future<String?> downloadProjects() async {
    if (!isConfigured) return null;
    try {
      final deviceId = await this.deviceId();
      final response = await _supabase
          .from(_projectsTable)
          .select('encrypted_data, updated_at')
          .eq('device_id', deviceId)
          .order('updated_at', ascending: false)
          .limit(1)
          .maybeSingle();
      if (response == null) return null;
      return response['encrypted_data'] as String?;
    } catch (_) {
      return null;
    }
  }

  /// Letzter Cloud-Sync-Fehler (null, wenn der letzte Aufruf erfolgreich war).
  String? lastError;

  /// Lädt verschlüsselte Projektdaten eines anderen Geräts zum Abgleich.
  Future<List<Map<String, dynamic>>> downloadAllProjects() async {
    if (!isConfigured) return [];
    lastError = null;
    try {
      final response = await _supabase
          .from(_projectsTable)
          .select('encrypted_data, device_id, updated_at')
          .order('updated_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      lastError = 'Download fehlgeschlagen: $e';
      return [];
    }
  }

  /// Lädt verschlüsselte Projektdaten für ein spezifisches Gerät.
  Future<String?> downloadProjectForDevice(String deviceId) async {
    if (!isConfigured) return null;
    try {
      final response = await _supabase
          .from(_projectsTable)
          .select('encrypted_data')
          .eq('device_id', deviceId)
          .order('updated_at', ascending: false)
          .limit(1)
          .maybeSingle();
      if (response == null) return null;
      return response['encrypted_data'] as String?;
    } catch (_) {
      return null;
    }
  }

  /// Lädt verschlüsselte Materialdaten aller eigenen Geräte zum Abgleich.
  Future<List<Map<String, dynamic>>> downloadAllMaterials() async {
    if (!isConfigured) return [];
    lastError = null;
    try {
      final response = await _supabase
          .from(_materialsTable)
          .select('encrypted_data, device_id, updated_at')
          .order('updated_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      lastError = 'Material-Download fehlgeschlagen: $e';
      return [];
    }
  }

  /// Lädt verschlüsselte Vorlagendaten aller eigenen Geräte zum Abgleich.
  Future<List<Map<String, dynamic>>> downloadAllTemplates() async {
    if (!isConfigured) return [];
    lastError = null;
    try {
      final response = await _supabase
          .from(_templatesTable)
          .select('encrypted_data, device_id, updated_at')
          .order('updated_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      lastError = 'Vorlagen-Download fehlgeschlagen: $e';
      return [];
    }
  }

  /// Lädt verschlüsselte Materialdaten aus der Cloud.
  Future<String?> downloadMaterials() async {
    if (!isConfigured) return null;
    try {
      final deviceId = await this.deviceId();
      final response = await _supabase
          .from(_materialsTable)
          .select('encrypted_data, updated_at')
          .eq('device_id', deviceId)
          .order('updated_at', ascending: false)
          .limit(1)
          .maybeSingle();
      if (response == null) return null;
      return response['encrypted_data'] as String?;
    } catch (_) {
      return null;
    }
  }

  /// Lädt verschlüsselte Vorlagendaten aus der Cloud.
  Future<String?> downloadTemplates() async {
    if (!isConfigured) return null;
    try {
      final deviceId = await this.deviceId();
      final response = await _supabase
          .from(_templatesTable)
          .select('encrypted_data, updated_at')
          .eq('device_id', deviceId)
          .order('updated_at', ascending: false)
          .limit(1)
          .maybeSingle();
      if (response == null) return null;
      return response['encrypted_data'] as String?;
    } catch (_) {
      return null;
    }
  }

  /// Hochladen verschlüsselter Projektdaten in die Cloud.
  Future<void> uploadProjects(String encryptedData) async {
    if (!isConfigured) return;
    lastError = null;
    try {
      final uid = currentUserId;
      if (uid == null) {
        lastError = 'Nicht angemeldet – bitte zuerst im Cloud-Konto anmelden.';
        return;
      }
      final deviceId = await this.deviceId();
      await _supabase.from(_projectsTable).upsert({
        'id': deviceId,
        'device_id': deviceId,
        'owner_id': uid,
        'encrypted_data': encryptedData,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      lastError = 'Upload fehlgeschlagen: $e';
    }
  }

  /// Hochladen verschlüsselter Materialdaten in die Cloud.
  Future<void> uploadMaterials(String encryptedData) async {
    if (!isConfigured) return;
    lastError = null;
    try {
      final uid = currentUserId;
      if (uid == null) {
        lastError = 'Nicht angemeldet – bitte zuerst im Cloud-Konto anmelden.';
        return;
      }
      final deviceId = await this.deviceId();
      await _supabase.from(_materialsTable).upsert({
        'id': deviceId,
        'device_id': deviceId,
        'owner_id': uid,
        'encrypted_data': encryptedData,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      lastError = 'Material-Upload fehlgeschlagen: $e';
    }
  }

  /// Hochladen verschlüsselter Vorlagendaten in die Cloud.
  Future<void> uploadTemplates(String encryptedData) async {
    if (!isConfigured) return;
    lastError = null;
    try {
      final uid = currentUserId;
      if (uid == null) {
        lastError = 'Nicht angemeldet – bitte zuerst im Cloud-Konto anmelden.';
        return;
      }
      final deviceId = await this.deviceId();
      await _supabase.from(_templatesTable).upsert({
        'id': deviceId,
        'device_id': deviceId,
        'owner_id': uid,
        'encrypted_data': encryptedData,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (_) {
      // Cloud-Upload fehlgeschlagen – lokale Daten bleiben bestehen
    }
  }

  // ── Supabase Auth (Passwort + Magic Link) ─────────────────────────

  String? lastAuthError;

  /// Meldet den Nutzer direkt per E-Mail und Passwort an (sendet 0 E-Mails,
  /// umgeht damit Rate-Limits und localhost-Callbacks komplett).
  Future<bool> signInWithPassword(String email, String password) async {
    lastAuthError = null;
    if (!isConfigured) {
      lastAuthError = 'Supabase ist nicht konfiguriert.';
      return false;
    }
    try {
      final res = await _supabase.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      return res.user != null || _supabase.auth.currentUser != null;
    } on AuthException catch (e) {
      lastAuthError = e.message;
      return false;
    } catch (e) {
      lastAuthError = e.toString();
      return false;
    }
  }

  /// Registriert ein neues Konto per E-Mail und Passwort.
  Future<bool> signUpWithPassword(String email, String password) async {
    lastAuthError = null;
    if (!isConfigured) {
      lastAuthError = 'Supabase ist nicht konfiguriert.';
      return false;
    }
    try {
      final res = await _supabase.auth.signUp(
        email: email.trim(),
        password: password,
      );
      if (res.session != null || _supabase.auth.currentUser != null) {
        return true;
      }
      if (res.user != null) {
        lastAuthError =
            'Konto erstellt – bitte in Supabase „Confirm email“ deaktivieren oder Bestätigungsmail prüfen.';
      }
      return false;
    } on AuthException catch (e) {
      lastAuthError = e.message;
      return false;
    } catch (e) {
      lastAuthError = e.toString();
      return false;
    }
  }

  /// Sendet einen Magic Link / 6-stelligen OTP-Code an `email`.
  /// Gibt `true` zurück, wenn die E-Mail versandt wurde (oder `false`, wenn
  /// Cloud nicht konfiguriert / Fehler).
  Future<bool> signInWithMagicLink(String email) async {
    lastAuthError = null;
    if (!isConfigured) {
      lastAuthError = 'Supabase ist nicht konfiguriert.';
      return false;
    }
    try {
      await _supabase.auth.signInWithOtp(email: email.trim());
      return true;
    } on AuthException catch (e) {
      lastAuthError = e.message;
      return false;
    } catch (e) {
      lastAuthError = e.toString();
      return false;
    }
  }

  /// Bestätigt den per E-Mail erhaltenen OTP-Code ODER einen kopierten
  /// Magic-Link (`localhost:3000/#access_token=...` / `?token=...`) und stellt
  /// eine echte authentifizierte Supabase-Session her (`currentUser != null`).
  Future<bool> verifyEmailOtp(String email, String tokenOrUrl) async {
    lastAuthError = null;
    if (!isConfigured) {
      lastAuthError = 'Supabase ist nicht konfiguriert.';
      return false;
    }
    final raw = tokenOrUrl.trim();
    try {
      if (raw.contains('://') ||
          raw.contains('access_token=') ||
          raw.contains('refresh_token=') ||
          raw.contains('token_hash=') ||
          raw.contains('token=')) {
        final uri = Uri.tryParse(raw.contains('://') ? raw : 'https://x/?$raw');
        if (uri != null) {
          final params = <String, String>{
            ...uri.queryParameters,
            if (uri.fragment.isNotEmpty) ...Uri.splitQueryString(uri.fragment),
          };
          final refreshToken = params['refresh_token'];
          if (refreshToken != null && refreshToken.isNotEmpty) {
            final res = await _supabase.auth.setSession(refreshToken);
            return res.user != null || _supabase.auth.currentUser != null;
          }
          final tokenHash = params['token_hash'] ?? params['token'];
          if (tokenHash != null && tokenHash.isNotEmpty) {
            final res = await _supabase.auth.verifyOTP(
              tokenHash: tokenHash,
              type: OtpType.magiclink,
            );
            return res.user != null || _supabase.auth.currentUser != null;
          }
          final res = await _supabase.auth.getSessionFromUrl(uri);
          return res.session.user.id.isNotEmpty ||
              _supabase.auth.currentUser != null;
        }
      }
      final res = await _supabase.auth.verifyOTP(
        type: OtpType.email,
        email: email.trim(),
        token: raw,
      );
      return res.user != null || _supabase.auth.currentUser != null;
    } on AuthException catch (e) {
      lastAuthError = e.message;
      return false;
    } catch (e) {
      lastAuthError = e.toString();
      return false;
    }
  }

  /// Meldet den aktuellen Nutzer ab. Wirft keinen Fehler, wenn Cloud
  /// nicht konfiguriert ist.
  Future<void> signOut() async {
    if (!isConfigured) return;
    try {
      await _supabase.auth.signOut();
    } catch (_) {
      // Abmeldung fehlgeschlagen – lokaler Zustand bleibt bestehen
    }
    await SecureKeyVault.writeAuthToken('');
  }

  /// Der aktuell angemeldete Nutzer (oder `null`, wenn niemand angemeldet
  /// ist oder Cloud nicht konfiguriert ist).
  User? get currentUser {
    if (!isConfigured) return null;
    return _supabase.auth.currentUser;
  }

  /// Löscht Cloud-Daten und das eigene Nutzerkonto (via `delete_user` RPC)
  /// und meldet den Nutzer ab.
  Future<bool> deleteAccountData({required String userId}) async {
    if (!isConfigured) return false;
    var ok = true;
    try {
      await _supabase.from(_projectPermTable).delete().eq('owner_id', userId);
      await _supabase.from(_materialPermTable).delete().eq('owner_id', userId);
      await _supabase.from(_projectsTable).delete().eq('owner_id', userId);
      await _supabase.from(_materialsTable).delete().eq('owner_id', userId);
      await _supabase.from(_templatesTable).delete().eq('owner_id', userId);
    } catch (_) {
      ok = false;
    }
    try {
      await _supabase.rpc('delete_user');
    } catch (_) {
      ok = false;
    }
    _projectRolesCache.clear();
    _materialRolesCache.clear();
    await signOut();
    return ok;
  }

  /// Erzeugt einen stabilen, anonymen Dateinamen für Supabase Storage
  /// (ohne lokale Benutzernamen oder Verzeichnispfade).
  static String buildRemotePhotoName(String localPath) {
    final digest = sha256.convert(utf8.encode(localPath)).toString();
    return '$digest.enc';
  }

  /// Lädt eine lokale Bilddatei client-seitig verschlüsselt in den privaten
  /// Supabase-Storage-Bucket `bastelbuch-photos` hoch und gibt den Remote-Key zurück.
  Future<String?> uploadEncryptedPhoto(
    String localPath, {
    required String recoveryKey,
  }) async {
    final uid = currentUserId;
    if (!isConfigured || uid == null) return null;
    final file = File(localPath);
    if (!file.existsSync()) return null;
    try {
      final plainBytes = await file.readAsBytes();
      final payload =
          RecoveryCryptoHelper.encryptBytes(plainBytes, recoveryKey);
      final remoteKey = '$uid/${buildRemotePhotoName(localPath)}';
      await _supabase.storage.from(_photosBucket).uploadBinary(
            remoteKey,
            payload,
            fileOptions: const FileOptions(upsert: true),
          );
      return remoteKey;
    } catch (_) {
      return null;
    }
  }

  /// Lädt eine verschlüsselte Bilddatei aus Supabase Storage, entschlüsselt sie
  /// lokal und speichert sie in `targetDirPath`.
  Future<String?> downloadEncryptedPhoto(
    String remoteKey, {
    required String recoveryKey,
    required String targetDirPath,
  }) async {
    if (!isConfigured || currentUserId == null) return null;
    try {
      final encryptedBytes =
          await _supabase.storage.from(_photosBucket).download(remoteKey);
      final plainBytes =
          RecoveryCryptoHelper.decryptBytes(encryptedBytes, recoveryKey);
      final dir = Directory(targetDirPath);
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final fileName =
          remoteKey.split('/').last.replaceAll('.enc', '.jpg');
      final outFile = File('${dir.path}/$fileName');
      await outFile.writeAsBytes(plainBytes, flush: true);
      return outFile.path;
    } catch (_) {
      return null;
    }
  }

  /// Synchronisiert alle Projektfotos:
  /// - Lokal vorhandene Fotos werden verschlüsselt hochgeladen und unter `remotePhotoKeys` vermerkt.
  /// - Lokal fehlende Fotos mit bekanntem `remoteKey` werden heruntergeladen und entschlüsselt.
  Future<List<CraftProject>> syncProjectPhotos(
    List<CraftProject> projects, {
    required String recoveryKey,
    required String cacheDirPath,
  }) async {
    if (!isConfigured || currentUserId == null) return projects;
    final synced = <CraftProject>[];
    for (final p in projects) {
      if (p.photoPaths.isEmpty && p.remotePhotoKeys.isEmpty) {
        synced.add(p);
        continue;
      }
      final nextPaths = <String>[];
      final nextRemote = Map<String, String>.from(p.remotePhotoKeys);

      for (final path in p.photoPaths) {
        if (File(path).existsSync()) {
          nextPaths.add(path);
          if (!nextRemote.containsKey(path)) {
            final key =
                await uploadEncryptedPhoto(path, recoveryKey: recoveryKey);
            if (key != null) nextRemote[path] = key;
          }
        } else {
          final remoteKey = nextRemote[path];
          if (remoteKey != null) {
            final downloaded = await downloadEncryptedPhoto(
              remoteKey,
              recoveryKey: recoveryKey,
              targetDirPath: cacheDirPath,
            );
            if (downloaded != null) {
              nextPaths.add(downloaded);
              nextRemote[downloaded] = remoteKey;
            } else {
              nextPaths.add(path);
            }
          } else {
            nextPaths.add(path);
          }
        }
      }

      synced.add(
        p.copyWith(photoPaths: nextPaths, remotePhotoKeys: nextRemote),
      );
    }
    return synced;
  }

  /// Die ID des aktuell angemeldeten Nutzers (oder `null`, wenn niemand
  /// angemeldet ist oder Cloud nicht konfiguriert ist).
  String? get currentUserId => currentUser?.id;

  // ── Berechtigungen (Projekte & Materialien) ───────────────────────

  static const _projectPermTable = 'project_permissions';
  static const _materialPermTable = 'material_permissions';

  final Map<String, Map<String, String>> _projectRolesCache = {};
  final Map<String, Map<String, String>> _materialRolesCache = {};

  static int _roleRank(String role) {
    switch (role) {
      case 'edit':
        return 3;
      case 'comment':
        return 2;
      case 'view':
        return 1;
      default:
        return 0;
    }
  }

  /// Prüft, ob `actualRole` mindestens die Rechte von `requiredRole` abdeckt.
  /// Hierarchie: view < comment < edit.
  static bool isRoleAllowed(String actualRole, String requiredRole) {
    final actual = _roleRank(actualRole);
    final required = _roleRank(requiredRole);
    return required > 0 && actual >= required;
  }

  /// Erteilt `userId` die Rolle `role` auf `projectId`.
  Future<void> grantProjectPermission(
    String projectId,
    String userId,
    String role,
  ) async {
    if (!isConfigured) return;
    try {
      await _supabase.from(_projectPermTable).upsert({
        'project_id': projectId,
        'user_id': userId,
        'role': role,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      (_projectRolesCache[projectId] ??= {})[userId] = role;
    } catch (_) {
      // Erteilung fehlgeschlagen – lokaler Zustand bleibt bestehen
    }
  }

  /// Entzieht `userId` den Zugriff auf `projectId`.
  Future<void> revokeProjectPermission(String projectId, String userId) async {
    if (!isConfigured) return;
    try {
      await _supabase
          .from(_projectPermTable)
          .delete()
          .match({'project_id': projectId, 'user_id': userId});
      _projectRolesCache[projectId]?.remove(userId);
    } catch (_) {
      // Widerruf fehlgeschlagen – lokaler Zustand bleibt bestehen
    }
  }

  /// Listet alle Berechtigungen für `projectId` auf und aktualisiert den Cache.
  Future<List<Map<String, dynamic>>> listProjectPermissions(
    String projectId,
  ) async {
    if (!isConfigured) return [];
    try {
      final response = await _supabase
          .from(_projectPermTable)
          .select('user_id, role, created_at')
          .eq('project_id', projectId);
      final perms = List<Map<String, dynamic>>.from(response);
      final cache = <String, String>{};
      for (final p in perms) {
        final uid = p['user_id'] as String?;
        final role = p['role'] as String?;
        if (uid != null && role != null) cache[uid] = role;
      }
      _projectRolesCache[projectId] = cache;
      return perms;
    } catch (_) {
      return [];
    }
  }

  /// Prüft synchron gegen den Berechtigungs-Cache, ob `userId` auf
  /// `projectId` mindestens die Rolle `role` hat (view < comment < edit).
  bool checkProjectPermission(
    String projectId,
    String userId,
    String role,
  ) {
    if (!isConfigured) return false;
    final actual = _projectRolesCache[projectId]?[userId];
    if (actual == null) return false;
    return isRoleAllowed(actual, role);
  }

  /// Fragt Berechtigungen frisch aus Supabase ab und prüft `role`.
  Future<bool> hasProjectPermission(
    String projectId,
    String userId,
    String role,
  ) async {
    if (!isConfigured) return false;
    await listProjectPermissions(projectId);
    return checkProjectPermission(projectId, userId, role);
  }

  /// Erteilt `userId` die Rolle `role` auf `materialId`.
  Future<void> grantMaterialPermission(
    String materialId,
    String userId,
    String role,
  ) async {
    if (!isConfigured) return;
    try {
      await _supabase.from(_materialPermTable).upsert({
        'material_id': materialId,
        'user_id': userId,
        'role': role,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      (_materialRolesCache[materialId] ??= {})[userId] = role;
    } catch (_) {
      // Erteilung fehlgeschlagen – lokaler Zustand bleibt bestehen
    }
  }

  /// Entzieht `userId` den Zugriff auf `materialId`.
  Future<void> revokeMaterialPermission(String materialId, String userId) async {
    if (!isConfigured) return;
    try {
      await _supabase
          .from(_materialPermTable)
          .delete()
          .match({'material_id': materialId, 'user_id': userId});
      _materialRolesCache[materialId]?.remove(userId);
    } catch (_) {
      // Widerruf fehlgeschlagen – lokaler Zustand bleibt bestehen
    }
  }

  /// Listet alle Berechtigungen für `materialId` auf und aktualisiert den Cache.
  Future<List<Map<String, dynamic>>> listMaterialPermissions(
    String materialId,
  ) async {
    if (!isConfigured) return [];
    try {
      final response = await _supabase
          .from(_materialPermTable)
          .select('user_id, role, created_at')
          .eq('material_id', materialId);
      final perms = List<Map<String, dynamic>>.from(response);
      final cache = <String, String>{};
      for (final p in perms) {
        final uid = p['user_id'] as String?;
        final role = p['role'] as String?;
        if (uid != null && role != null) cache[uid] = role;
      }
      _materialRolesCache[materialId] = cache;
      return perms;
    } catch (_) {
      return [];
    }
  }

  /// Prüft synchron gegen den Berechtigungs-Cache, ob `userId` auf
  /// `materialId` mindestens die Rolle `role` hat.
  bool checkMaterialPermission(String materialId, String userId, String role) {
    if (!isConfigured) return false;
    final actual = _materialRolesCache[materialId]?[userId];
    if (actual == null) return false;
    return isRoleAllowed(actual, role);
  }

  /// Fragt Berechtigungen frisch aus Supabase ab und prüft `role`.
  Future<bool> hasMaterialPermission(
    String materialId,
    String userId,
    String role,
  ) async {
    if (!isConfigured) return false;
    await listMaterialPermissions(materialId);
    return checkMaterialPermission(materialId, userId, role);
  }
}