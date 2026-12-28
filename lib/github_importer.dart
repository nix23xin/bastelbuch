import 'dart:convert';
import 'dart:io';

/// Referenz auf ein GitHub-Repository (optional mit Branch und Unterpfad).
class GitHubRepoRef {
  final String owner;
  final String repo;
  final String? branch;
  final String? subpath;

  const GitHubRepoRef({
    required this.owner,
    required this.repo,
    this.branch,
    this.subpath,
  });

  String get htmlUrl => 'https://github.com/$owner/$repo';

  /// Parst URLs wie:
  /// - `https://github.com/owner/repo`
  /// - `https://github.com/owner/repo.git`
  /// - `https://github.com/owner/repo/tree/main/sub/dir`
  /// - `https://github.com/owner/repo/blob/main/README.md`
  /// - `owner/repo`
  static GitHubRepoRef? parse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    if (!trimmed.contains('://') && !trimmed.contains('github.com')) {
      final parts = trimmed.split('/').where((s) => s.isNotEmpty).toList();
      if (parts.length == 2) {
        return GitHubRepoRef(
          owner: parts[0],
          repo: parts[1].replaceAll(RegExp(r'\.git$'), ''),
        );
      }
      return null;
    }

    final normalized =
        trimmed.startsWith('http') ? trimmed : 'https://$trimmed';
    final uri = Uri.tryParse(normalized);
    if (uri == null || !uri.host.toLowerCase().contains('github.com')) {
      return null;
    }
    final segs = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segs.length < 2) return null;

    final owner = segs[0];
    final repo = segs[1].replaceAll(RegExp(r'\.git$'), '');
    String? branch;
    String? subpath;

    if (segs.length >= 4 && (segs[2] == 'tree' || segs[2] == 'blob')) {
      branch = segs[3];
      if (segs.length > 4) {
        subpath = segs.sublist(4).join('/');
      }
    }

    return GitHubRepoRef(
      owner: owner,
      repo: repo,
      branch: branch,
      subpath: subpath,
    );
  }
}

/// Ein aus README oder BOM-Datei ausgelesenes Teil / Material.
class ImportedPart {
  final String name;
  final double quantity;
  final String unit;
  bool selected;

  ImportedPart({
    required this.name,
    this.quantity = 1,
    this.unit = 'Stk.',
    this.selected = true,
  });
}

/// Ein aus README ausgelesener Arbeitsschritt.
class ImportedStep {
  final String title;
  final bool isDone;
  bool selected;

  ImportedStep({
    required this.title,
    this.isDone = false,
    this.selected = true,
  });
}

/// Ergebnis des GitHub-Imports vor Übernahme in das Projekt.
class GitHubImportResult {
  final GitHubRepoRef repoRef;
  final String title;
  final String description;
  final String category;
  final List<String> tags;
  final List<ImportedPart> parts;
  final List<ImportedStep> steps;
  final String? bomSource;

  const GitHubImportResult({
    required this.repoRef,
    required this.title,
    required this.description,
    required this.category,
    required this.tags,
    required this.parts,
    required this.steps,
    this.bomSource,
  });
}

/// Lädt Projekt-Metadaten, README und BOM-Dateien von GitHub und
/// extrahiert Titel, Kategorie, Tags, Teileliste und Arbeitsschritte.
class GitHubProjectImporter {
  static const _bomHeadings = [
    'bom',
    'bill of materials',
    'parts',
    'parts list',
    'part list',
    'materials',
    'material list',
    'components',
    'hardware',
    'supplies',
    'teileliste',
    'stückliste',
    'stueckliste',
    'materialien',
    'material',
    'einkaufsliste',
    'zutaten',
  ];

  static const _stepHeadings = [
    'steps',
    'assembly',
    'instructions',
    'build',
    'building',
    'how to',
    'workflow',
    'schritte',
    'arbeitsschritte',
    'anleitung',
    'aufbau',
    'zusammenbau',
    'vorgehen',
  ];

  static const _bomFileCandidates = [
    'bom.csv',
    'BOM.csv',
    'parts.csv',
    'teile.csv',
    'stueckliste.csv',
    'bom.md',
    'BOM.md',
    'parts.md',
    'materials.md',
  ];

  /// Lädt ein öffentliches GitHub-Repository und extrahiert Projektdaten.
  Future<GitHubImportResult> fetchProject(String urlOrSlug) async {
    final ref = GitHubRepoRef.parse(urlOrSlug);
    if (ref == null) {
      throw const FormatException(
        'Ungültige GitHub-URL. Beispiel: https://github.com/owner/repo',
      );
    }

    final client = HttpClient();
    try {
      final repoJson = await _getJson(
        client,
        'https://api.github.com/repos/${ref.owner}/${ref.repo}',
      );

      final repoName = (repoJson['name'] as String?) ?? ref.repo;
      final description = (repoJson['description'] as String?) ?? '';
      final defaultBranch =
          ref.branch ?? (repoJson['default_branch'] as String?) ?? 'main';
      final topics = ((repoJson['topics'] as List?) ?? const [])
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList();

      String readmeText = '';
      if (ref.subpath != null && ref.subpath!.toLowerCase().endsWith('.md')) {
        readmeText = await _tryGetText(
              client,
              'https://raw.githubusercontent.com/${ref.owner}/${ref.repo}/$defaultBranch/${ref.subpath}',
            ) ??
            '';
      } else {
        final subDir = (ref.subpath != null && ref.subpath!.isNotEmpty)
            ? '${ref.subpath}/'
            : '';
        final readmeApiUrl = subDir.isEmpty
            ? 'https://api.github.com/repos/${ref.owner}/${ref.repo}/readme'
            : 'https://api.github.com/repos/${ref.owner}/${ref.repo}/contents/${subDir}README.md?ref=$defaultBranch';
        readmeText = await _tryGetReadmeContent(client, readmeApiUrl) ?? '';
        if (readmeText.isEmpty) {
          readmeText = await _tryGetText(
                client,
                'https://raw.githubusercontent.com/${ref.owner}/${ref.repo}/$defaultBranch/${subDir}README.md',
              ) ??
              '';
        }
      }

      // Optionale dedizierte BOM-Datei suchen
      String? bomText;
      String? bomSource;
      final baseDir = (ref.subpath != null &&
              ref.subpath!.isNotEmpty &&
              !ref.subpath!.toLowerCase().endsWith('.md'))
          ? '${ref.subpath}/'
          : '';

      for (final fileName in _bomFileCandidates) {
        final content = await _tryGetText(
          client,
          'https://raw.githubusercontent.com/${ref.owner}/${ref.repo}/$defaultBranch/$baseDir$fileName',
        );
        if (content != null && content.trim().isNotEmpty) {
          bomText = content;
          bomSource = fileName;
          break;
        }
      }

      return parseMarkdownAndBom(
        repoRef: ref,
        repoName: repoName,
        description: description,
        topics: topics,
        readmeMarkdown: readmeText,
        bomContent: bomText,
        bomSource: bomSource,
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>> _getJson(HttpClient client, String url) async {
    final req = await client.getUrl(Uri.parse(url));
    req.headers.set('Accept', 'application/vnd.github+json');
    req.headers.set('User-Agent', 'bastelprojekt_app');
    final res = await req.close();
    final body = await utf8.decodeStream(res);
    if (res.statusCode == 404) {
      throw const HttpException('Repository nicht gefunden (404).');
    }
    if (res.statusCode == 403) {
      throw const HttpException(
        'GitHub API-Limit erreicht oder Zugriff verweigert (403).',
      );
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('GitHub-Fehler (${res.statusCode}).');
    }
    return jsonDecode(body) as Map<String, dynamic>;
  }

  Future<String?> _tryGetReadmeContent(HttpClient client, String url) async {
    try {
      final map = await _getJson(client, url);
      final encoded = map['content'] as String?;
      if (encoded == null) return null;
      final cleaned = encoded.replaceAll('\n', '').replaceAll('\r', '');
      return utf8.decode(base64Decode(cleaned));
    } catch (_) {
      return null;
    }
  }

  Future<String?> _tryGetText(HttpClient client, String url) async {
    try {
      final req = await client.getUrl(Uri.parse(url));
      req.headers.set('User-Agent', 'bastelprojekt_app');
      final res = await req.close();
      if (res.statusCode < 200 || res.statusCode >= 300) {
        await res.drain<void>();
        return null;
      }
      return await utf8.decodeStream(res);
    } catch (_) {
      return null;
    }
  }

  /// Reine Parser-Funktion (offline & direkt testbar):
  /// Extrahiert Titel, Kategorie, Tags, Teileliste und Arbeitsschritte
  /// aus README-Markdown und optionaler BOM-Datei (CSV oder Markdown).
  static GitHubImportResult parseMarkdownAndBom({
    required GitHubRepoRef repoRef,
    required String repoName,
    String description = '',
    List<String> topics = const [],
    String readmeMarkdown = '',
    String? bomContent,
    String? bomSource,
  }) {
    final lines = const LineSplitter().convert(readmeMarkdown);

    // 1. Titel aus erstem H1 oder Repo-Name
    String title = repoName;
    for (final line in lines) {
      final m = RegExp(r'^\s*#\s+(.+)$').firstMatch(line);
      if (m != null) {
        final candidate = _stripMarkdownFormatting(m.group(1)!).trim();
        if (candidate.isNotEmpty) {
          title = candidate;
          break;
        }
      }
    }

    // 2. Sektionen nach Überschriften zerlegen
    final parts = <ImportedPart>[];
    final steps = <ImportedStep>[];

    String currentHeading = '';
    final sectionBuffer = <String>[];

    void flushSection() {
      if (sectionBuffer.isEmpty) return;
      final h = currentHeading.toLowerCase();
      final isBomSection = _bomHeadings.any((k) => h.contains(k));
      final isStepSection = _stepHeadings.any((k) => h.contains(k));

      if (isBomSection) {
        parts.addAll(_extractPartsFromLines(sectionBuffer));
      } else if (isStepSection) {
        steps.addAll(_extractStepsFromLines(sectionBuffer, allowNumbered: true));
      } else {
        // Auch außerhalb spezieller Überschriften Task-Listen als Schritte erkennen
        steps.addAll(
          _extractStepsFromLines(sectionBuffer, allowNumbered: false),
        );
      }
      sectionBuffer.clear();
    }

    for (final line in lines) {
      final hMatch = RegExp(r'^\s*#{1,6}\s+(.+)$').firstMatch(line);
      if (hMatch != null) {
        flushSection();
        currentHeading = _stripMarkdownFormatting(hMatch.group(1)!);
      } else {
        sectionBuffer.add(line);
      }
    }
    flushSection();

    // 3. Dedizierte BOM-Datei parsen (falls vorhanden)
    if (bomContent != null && bomContent.trim().isNotEmpty) {
      final isCsv =
          (bomSource ?? '').toLowerCase().endsWith('.csv') ||
          (!bomContent.contains('|') && bomContent.contains(','));
      if (isCsv) {
        parts.addAll(_extractPartsFromCsv(bomContent));
      } else {
        parts.addAll(_extractPartsFromLines(const LineSplitter().convert(bomContent)));
      }
    }

    // Deduplizieren (Name case-insensitiv)
    final dedupedParts = <ImportedPart>[];
    final seenPartNames = <String>{};
    for (final p in parts) {
      final key = p.name.toLowerCase();
      if (key.isEmpty || seenPartNames.contains(key)) continue;
      seenPartNames.add(key);
      dedupedParts.add(p);
    }

    final dedupedSteps = <ImportedStep>[];
    final seenStepTitles = <String>{};
    for (final s in steps) {
      final key = s.title.toLowerCase();
      if (key.isEmpty || seenStepTitles.contains(key)) continue;
      seenStepTitles.add(key);
      dedupedSteps.add(s);
    }

    final category = _inferCategory(
      title: title,
      description: description,
      topics: topics,
      readme: readmeMarkdown,
    );

    final tags = <String>{
      ...topics.map((t) => t.trim()).where((t) => t.isNotEmpty),
      'github',
    }.toList();

    return GitHubImportResult(
      repoRef: repoRef,
      title: title,
      description: description.trim(),
      category: category,
      tags: tags,
      parts: dedupedParts,
      steps: dedupedSteps,
      bomSource: bomSource,
    );
  }

  static String _inferCategory({
    required String title,
    required String description,
    required List<String> topics,
    required String readme,
  }) {
    final haystack =
        '$title $description ${topics.join(' ')} ${readme.substring(0, readme.length > 600 ? 600 : readme.length)}'
            .toLowerCase();
    if (RegExp(r'\b(esp32|arduino|pcb|kicad|elektronik|electronics|led|sensor|raspberry|stm32)\b')
        .hasMatch(haystack)) {
      return 'Elektronik';
    }
    if (RegExp(r'(holz|wood|woodworking|eiche|oak|plywood|birke|buche|kiefer|fichte|tischler)')
        .hasMatch(haystack)) {
      return 'Holz';
    }
    if (RegExp(r'\b(nähen|sewing|fabric|stoff|knit|crochet|stricken|häkeln|yarn)\b')
        .hasMatch(haystack)) {
      return 'Nähen';
    }
    if (RegExp(r'\b(3d|print|stl|cnc|laser|werkstatt|workshop|maker|diy)\b')
        .hasMatch(haystack)) {
      return 'Werkstatt';
    }
    return 'Allgemein';
  }

  static List<ImportedPart> _extractPartsFromLines(List<String> lines) {
    final result = <ImportedPart>[];

    // 1. Markdown-Tabellen erkennen
    var i = 0;
    while (i < lines.length) {
      final line = lines[i].trim();
      if (line.contains('|') &&
          i + 1 < lines.length &&
          RegExp(r'^\|?[\s:-]+\|').hasMatch(lines[i + 1].trim())) {
        final headers = _splitMarkdownRow(line)
            .map((h) => h.toLowerCase().trim())
            .toList();
        var nameCol = headers.indexWhere((h) =>
            h.contains('part') ||
            h.contains('name') ||
            h.contains('item') ||
            h.contains('component') ||
            h.contains('material') ||
            h.contains('teil') ||
            h.contains('bezeichnung'));
        if (nameCol < 0 && headers.isNotEmpty) nameCol = 0;
        final qtyCol = headers.indexWhere((h) =>
            h.contains('qty') ||
            h.contains('quant') ||
            h.contains('menge') ||
            h.contains('anzahl') ||
            h.contains('count'));
        final unitCol = headers.indexWhere((h) =>
            h.contains('unit') || h.contains('einheit'));

        i += 2; // Header + Separator überspringen
        while (i < lines.length && lines[i].trim().contains('|')) {
          final cells = _splitMarkdownRow(lines[i].trim());
          if (cells.length > nameCol) {
            final rawName = _stripMarkdownFormatting(cells[nameCol]).trim();
            if (rawName.isNotEmpty) {
              var qty = 1.0;
              var unit = 'Stk.';
              if (qtyCol >= 0 && cells.length > qtyCol) {
                final parsed = _parseQtyAndUnit(cells[qtyCol]);
                qty = parsed.$1;
                if (parsed.$2 != null) unit = parsed.$2!;
              }
              if (unitCol >= 0 &&
                  cells.length > unitCol &&
                  cells[unitCol].trim().isNotEmpty) {
                unit = cells[unitCol].trim();
              }
              result.add(ImportedPart(name: rawName, quantity: qty, unit: unit));
            }
          }
          i++;
        }
        continue;
      }

      // 2. Aufzählungslisten (- / * / Checkboxes / nummeriert)
      final listMatch =
          RegExp(r'^\s*(?:[-*+]|\d+[.)])\s+(?:\[[ xX]\]\s+)?(.+)$')
              .firstMatch(line);
      if (listMatch != null) {
        final parsed = _parseBulletPart(listMatch.group(1)!);
        if (parsed != null) result.add(parsed);
      }
      i++;
    }

    return result;
  }

  static List<ImportedPart> _extractPartsFromCsv(String csv) {
    final lines = const LineSplitter()
        .convert(csv)
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) return [];

    final sep = lines.first.contains(';') && !lines.first.contains(',')
        ? ';'
        : ',';
    final headers =
        lines.first.split(sep).map((h) => h.trim().toLowerCase()).toList();
    final hasHeader = headers.any((h) =>
        h.contains('part') ||
        h.contains('name') ||
        h.contains('item') ||
        h.contains('teil') ||
        h.contains('qty') ||
        h.contains('menge'));

    var nameCol = 0;
    var qtyCol = 1;
    var unitCol = -1;
    var startRow = 0;

    if (hasHeader) {
      startRow = 1;
      final foundName = headers.indexWhere((h) =>
          h.contains('part') ||
          h.contains('name') ||
          h.contains('item') ||
          h.contains('teil') ||
          h.contains('bezeichnung') ||
          h.contains('component'));
      if (foundName >= 0) nameCol = foundName;
      qtyCol = headers.indexWhere((h) =>
          h.contains('qty') ||
          h.contains('quant') ||
          h.contains('menge') ||
          h.contains('anzahl') ||
          h.contains('count'));
      unitCol = headers.indexWhere(
          (h) => h.contains('unit') || h.contains('einheit'));
    }

    final result = <ImportedPart>[];
    for (var r = startRow; r < lines.length; r++) {
      final cols = lines[r].split(sep).map((c) => c.trim()).toList();
      if (cols.length <= nameCol) continue;
      final name = cols[nameCol].replaceAll('"', '').trim();
      if (name.isEmpty) continue;
      var qty = 1.0;
      var unit = 'Stk.';
      if (qtyCol >= 0 && cols.length > qtyCol) {
        final parsed = _parseQtyAndUnit(cols[qtyCol].replaceAll('"', ''));
        qty = parsed.$1;
        if (parsed.$2 != null) unit = parsed.$2!;
      }
      if (unitCol >= 0 &&
          cols.length > unitCol &&
          cols[unitCol].replaceAll('"', '').trim().isNotEmpty) {
        unit = cols[unitCol].replaceAll('"', '').trim();
      }
      result.add(ImportedPart(name: name, quantity: qty, unit: unit));
    }
    return result;
  }

  static List<ImportedStep> _extractStepsFromLines(
    List<String> lines, {
    required bool allowNumbered,
  }) {
    final steps = <ImportedStep>[];
    for (final line in lines) {
      final taskMatch =
          RegExp(r'^\s*[-*+]\s+\[([ xX])\]\s+(.+)$').firstMatch(line);
      if (taskMatch != null) {
        final isDone = taskMatch.group(1)!.toLowerCase() == 'x';
        final title = _stripMarkdownFormatting(taskMatch.group(2)!).trim();
        if (title.isNotEmpty) {
          steps.add(ImportedStep(title: title, isDone: isDone));
        }
        continue;
      }

      if (allowNumbered) {
        final numMatch =
            RegExp(r'^\s*(?:\d+[.)]|[-*+])\s+(.+)$').firstMatch(line);
        if (numMatch != null) {
          final title = _stripMarkdownFormatting(numMatch.group(1)!).trim();
          if (title.isNotEmpty) {
            steps.add(ImportedStep(title: title));
          }
        }
      }
    }
    return steps;
  }

  static List<String> _splitMarkdownRow(String row) {
    var trimmed = row.trim();
    if (trimmed.startsWith('|')) trimmed = trimmed.substring(1);
    if (trimmed.endsWith('|')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed.split('|').map((c) => c.trim()).toList();
  }

  static (double, String?) _parseQtyAndUnit(String raw) {
    final s = raw.trim().replaceAll(',', '.');
    final m = RegExp(r'^(\d+(?:\.\d+)?)\s*([a-zA-ZäöüÄÖÜ.]+)?').firstMatch(s);
    if (m == null) return (1.0, null);
    final qty = double.tryParse(m.group(1)!) ?? 1.0;
    final unit = m.group(2)?.trim();
    return (qty > 0 ? qty : 1.0, (unit != null && unit.isNotEmpty) ? unit : null);
  }

  static ImportedPart? _parseBulletPart(String raw) {
    final cleaned = _stripMarkdownFormatting(raw).trim();
    if (cleaned.isEmpty) return null;

    // Muster: "4x M3 Schraube", "2 pcs ESP32", "1.5 m Kabel"
    final prefixQty = RegExp(
      r'^(\d+(?:[.,]\d+)?)\s*(?:x|×)?\s*(Stk\.?|pcs|pc|m|cm|mm|g|kg|l|ml|Rolle|Set)?\s+(.+)$',
      caseSensitive: false,
    ).firstMatch(cleaned);
    if (prefixQty != null) {
      final qty =
          double.tryParse(prefixQty.group(1)!.replaceAll(',', '.')) ?? 1.0;
      final unit = prefixQty.group(2)?.trim();
      final name = prefixQty.group(3)!.trim();
      if (name.isNotEmpty) {
        return ImportedPart(
          name: name,
          quantity: qty > 0 ? qty : 1.0,
          unit: (unit != null && unit.isNotEmpty) ? unit : 'Stk.',
        );
      }
    }

    // Muster: "ESP32 (x2)" oder "ESP32 x 2"
    final suffixQty =
        RegExp(r'^(.+?)\s*\(?[x×]\s*(\d+(?:[.,]\d+)?)\)?$', caseSensitive: false)
            .firstMatch(cleaned);
    if (suffixQty != null) {
      final name = suffixQty.group(1)!.trim();
      final qty =
          double.tryParse(suffixQty.group(2)!.replaceAll(',', '.')) ?? 1.0;
      if (name.isNotEmpty) {
        return ImportedPart(name: name, quantity: qty > 0 ? qty : 1.0);
      }
    }

    return ImportedPart(name: cleaned, quantity: 1.0, unit: 'Stk.');
  }

  static String _stripMarkdownFormatting(String s) {
    // [text](url) -> text
    var out = s.replaceAllMapped(
      RegExp(r'\[([^\]]+)\]\([^)]+\)'),
      (m) => m.group(1)!,
    );
    // **bold**, *italic*, `code`
    out = out.replaceAll(RegExp(r'[*_`]+'), '');
    return out;
  }
}
