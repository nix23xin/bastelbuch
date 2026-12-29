import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:bastelprojekt_app/project_store.dart';

const _pfInk = Color(0xFF111827);
const _pfBlue = Color(0xFF0066FF);
const _pfAmber = Color(0xFFFFB800);
const _pfAmberSoft = Color(0xFFFFDEA8);
const _pfMint = Color(0xFF00C853);
const _pfMintSoft = Color(0xFFC6FFC6);
const _pfCoral = Color(0xFFFF2E63);
const _pfBlueSoft = Color(0xFFDAE1FF);

// ───────────────────────────────────────────────────────────────────────────
// 1. Schnittlisten- & Verschnitt-Rechner (2D Shelf-Packing)
// ───────────────────────────────────────────────────────────────────────────

/// Ein einzelnes zugeschnittenes Teil für den Schnittlisten-Rechner.
class CutPart {
  const CutPart({
    required this.name,
    required this.widthMm,
    required this.heightMm,
    this.quantity = 1,
  });

  final String name;
  final double widthMm;
  final double heightMm;
  final int quantity;
}

/// Ein platziertes Teil auf einer Standardplatte.
class PlacedCutPart {
  const PlacedCutPart({
    required this.name,
    required this.sheetIndex,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.rotated,
  });

  final String name;
  final int sheetIndex;
  final double x;
  final double y;
  final double width;
  final double height;
  final bool rotated;
}

/// Ergebnis der Schnittlisten-Optimierung.
class CutListResult {
  const CutListResult({
    required this.sheetWidthMm,
    required this.sheetHeightMm,
    required this.sheetCount,
    required this.placed,
    required this.unplaced,
    required this.usedAreaRatio,
  });

  final double sheetWidthMm;
  final double sheetHeightMm;
  final int sheetCount;
  final List<PlacedCutPart> placed;
  final List<CutPart> unplaced;
  final double usedAreaRatio;

  double get wastePercent => ((1.0 - usedAreaRatio).clamp(0.0, 1.0)) * 100.0;
}

/// Berechnet eine einfache, deterministische 2D-Schnittlisten-Belegung
/// (First-Fit Shelf Packing mit optionaler 90°-Drehung und Sägeschnittbreite).
class CutListCalculator {
  static CutListResult pack({
    required double sheetWidthMm,
    required double sheetHeightMm,
    required List<CutPart> parts,
    double kerfMm = 3.0,
    bool allowRotate = true,
  }) {
    if (sheetWidthMm <= 0 || sheetHeightMm <= 0) {
      return CutListResult(
        sheetWidthMm: sheetWidthMm,
        sheetHeightMm: sheetHeightMm,
        sheetCount: 0,
        placed: const [],
        unplaced: parts,
        usedAreaRatio: 0,
      );
    }

    // Alle Einzelteile expandieren und absteigend nach Höhe sortieren.
    final expanded = <CutPart>[];
    for (final p in parts) {
      if (p.widthMm <= 0 || p.heightMm <= 0 || p.quantity <= 0) continue;
      for (var i = 0; i < p.quantity; i++) {
        expanded.add(CutPart(
          name: p.name,
          widthMm: p.widthMm,
          heightMm: p.heightMm,
          quantity: 1,
        ));
      }
    }
    expanded.sort((a, b) {
      final ah = a.heightMm > a.widthMm ? a.heightMm : a.widthMm;
      final bh = b.heightMm > b.widthMm ? b.heightMm : b.widthMm;
      return bh.compareTo(ah);
    });

    final placed = <PlacedCutPart>[];
    final unplaced = <CutPart>[];

    // Jede Platte besteht aus Regalen (shelves): [yStart, rowHeight, nextX].
    final sheets = <List<_Shelf>>[];

    for (final part in expanded) {
      var didPlace = false;
      final orientations = <({double w, double h, bool rot})>[
        (w: part.widthMm, h: part.heightMm, rot: false),
        if (allowRotate && part.widthMm != part.heightMm)
          (w: part.heightMm, h: part.widthMm, rot: true),
      ];

      // Passt das Teil überhaupt auf eine leere Platte?
      final fitsAnySheet = orientations
          .any((o) => o.w <= sheetWidthMm && o.h <= sheetHeightMm);
      if (!fitsAnySheet) {
        unplaced.add(part);
        continue;
      }

      // 1. In bestehende Platte/Reihe einordnen.
      for (var sIdx = 0; sIdx < sheets.length && !didPlace; sIdx++) {
        final shelves = sheets[sIdx];
        for (final shelf in shelves) {
          for (final o in orientations) {
            if (o.h <= shelf.height && shelf.x + o.w <= sheetWidthMm) {
              placed.add(PlacedCutPart(
                name: part.name,
                sheetIndex: sIdx,
                x: shelf.x,
                y: shelf.y,
                width: o.w,
                height: o.h,
                rotated: o.rot,
              ));
              shelf.x += o.w + kerfMm;
              didPlace = true;
              break;
            }
          }
          if (didPlace) break;
        }
        if (didPlace) break;

        // 2. Neue Reihe auf dieser Platte versuchen.
        final nextY = shelves.isEmpty
            ? 0.0
            : shelves.last.y + shelves.last.height + kerfMm;
        for (final o in orientations) {
          if (o.w <= sheetWidthMm && nextY + o.h <= sheetHeightMm) {
            shelves.add(_Shelf(y: nextY, height: o.h, x: o.w + kerfMm));
            placed.add(PlacedCutPart(
              name: part.name,
              sheetIndex: sIdx,
              x: 0,
              y: nextY,
              width: o.w,
              height: o.h,
              rotated: o.rot,
            ));
            didPlace = true;
            break;
          }
        }
      }

      // 3. Neue Platte öffnen.
      if (!didPlace) {
        final o = orientations.firstWhere(
          (cand) => cand.w <= sheetWidthMm && cand.h <= sheetHeightMm,
        );
        final sIdx = sheets.length;
        sheets.add([_Shelf(y: 0, height: o.h, x: o.w + kerfMm)]);
        placed.add(PlacedCutPart(
          name: part.name,
          sheetIndex: sIdx,
          x: 0,
          y: 0,
          width: o.w,
          height: o.h,
          rotated: o.rot,
        ));
      }
    }

    final totalSheetArea = sheets.length * sheetWidthMm * sheetHeightMm;
    final usedArea =
        placed.fold<double>(0, (sum, p) => sum + p.width * p.height);
    final ratio = totalSheetArea > 0 ? usedArea / totalSheetArea : 0.0;

    return CutListResult(
      sheetWidthMm: sheetWidthMm,
      sheetHeightMm: sheetHeightMm,
      sheetCount: sheets.length,
      placed: placed,
      unplaced: unplaced,
      usedAreaRatio: ratio.clamp(0.0, 1.0),
    );
  }
}

class _Shelf {
  _Shelf({required this.y, required this.height, required this.x});
  final double y;
  final double height;
  double x;
}

// ───────────────────────────────────────────────────────────────────────────
// 2. Smart Note / Sprachnotiz / Kassenzettel-Parser (Offline, Zero-Cost)
// ───────────────────────────────────────────────────────────────────────────

/// Ein automatisch erkanntes Material / Einkaufselement aus Text oder Sprache.
class ParsedMaterialLine {
  const ParsedMaterialLine({
    required this.name,
    this.quantity = 1,
    this.unit = 'Stk.',
    this.unitPrice,
  });

  final String name;
  final double quantity;
  final String unit;
  final double? unitPrice;
}

/// Ergebnis des Smart-Quick-Capture-Parsers.
class SmartParseResult {
  const SmartParseResult({
    required this.materials,
    required this.doneSteps,
    required this.openSteps,
    required this.notes,
  });

  final List<ParsedMaterialLine> materials;
  final List<String> doneSteps;
  final List<String> openSteps;
  final List<String> notes;

  bool get isEmpty =>
      materials.isEmpty &&
      doneSteps.isEmpty &&
      openSteps.isEmpty &&
      notes.isEmpty;
}

/// Erkennt offline aus diktiertem Text, Notizen oder Kassenzettel-Text
/// Materialien (inkl. Menge, Einheit, Preis), erledigte & offene Schritte.
class SmartNoteParser {
  static final _priceRegex =
      RegExp(r'(\d+(?:[.,]\d{1,2})?)\s*(?:€|EUR)', caseSensitive: false);
  static final _qtyUnitRegex = RegExp(
    r'^[-*•]?\s*(\d+(?:[.,]\d+)?)\s*(x|×|Stk\.?|Stück|Dosen?|m|cm|mm|g|kg|l|ml|Rollen?|Set|Paket|Pakete)?\s+(.+)$',
    caseSensitive: false,
  );
  static final _doneKeywords = RegExp(
    r'\b(fertig|erledigt|geschafft|geschliffen|gesägt|lackiert|gelötet|gebohrt|geklebt|done|finished)\b',
    caseSensitive: false,
  );
  static final _buyKeywords = RegExp(
    r'\b(noch|besorgen|kaufen|nachbestellen|fehlt|fehlen|buy|need)\b',
    caseSensitive: false,
  );

  static SmartParseResult parse(String input) {
    final materials = <ParsedMaterialLine>[];
    final doneSteps = <String>[];
    final openSteps = <String>[];
    final notes = <String>[];

    // Zeilen & Sätze (bei Komma-Aufzählung/Sprache) aufteilen
    final rawLines = input
        .split(RegExp(r'[\n\r;]+'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty);

    for (final raw in rawLines) {
      final line = raw.replaceFirst(RegExp(r'^[-*•]\s*'), '').trim();
      if (line.isEmpty) continue;

      // Explizite Checkbox-Syntax
      if (line.startsWith('[x]') || line.startsWith('[X]')) {
        doneSteps.add(line.substring(3).trim());
        continue;
      }
      if (line.startsWith('[ ]')) {
        openSteps.add(line.substring(3).trim());
        continue;
      }

      // Preis extrahieren (z. B. Kassenzettel)
      double? price;
      var cleaned = line;
      final priceMatch = _priceRegex.firstMatch(line);
      if (priceMatch != null) {
        price = double.tryParse(priceMatch.group(1)!.replaceAll(',', '.'));
        cleaned = (line.substring(0, priceMatch.start) +
                line.substring(priceMatch.end))
            .trim();
      }

      // Menge + Einheit + Name (z. B. "2 Dosen Lack", "3x LED Ring")
      final isBuy = _buyKeywords.hasMatch(cleaned);
      final cleanedForQty = cleaned
          .replaceFirst(RegExp(r'^(noch|besorge|kaufe|brauche)\s+', caseSensitive: false), '')
          .replaceFirst(RegExp(r'\s+(besorgen|kaufen|nachbestellen)$', caseSensitive: false), '')
          .trim();

      final qtyMatch = _qtyUnitRegex.firstMatch(cleanedForQty);
      if (qtyMatch != null && (price != null || isBuy || qtyMatch.group(2) != null)) {
        final qty =
            double.tryParse(qtyMatch.group(1)!.replaceAll(',', '.')) ?? 1.0;
        final rawUnit = (qtyMatch.group(2) ?? 'Stk.').trim();
        final unit = (rawUnit.toLowerCase() == 'x' || rawUnit == '×')
            ? 'Stk.'
            : rawUnit;
        final name = qtyMatch.group(3)!.trim();
        if (name.isNotEmpty) {
          materials.add(ParsedMaterialLine(
            name: name,
            quantity: qty,
            unit: unit,
            unitPrice: price,
          ));
          continue;
        }
      }

      if (price != null && cleaned.isNotEmpty) {
        materials.add(ParsedMaterialLine(name: cleaned, unitPrice: price));
        continue;
      }

      if (_doneKeywords.hasMatch(line)) {
        doneSteps.add(line);
      } else if (isBuy) {
        openSteps.add(line);
      } else {
        notes.add(line);
      }
    }

    return SmartParseResult(
      materials: materials,
      doneSteps: doneSteps,
      openSteps: openSteps,
      notes: notes,
    );
  }
}

// ───────────────────────────────────────────────────────────────────────────
// 3. Nachbestell-Alarm & Lagerort-Gruppierung
// ───────────────────────────────────────────────────────────────────────────

/// Liefert alle Materialien, deren Bestand `minimumStock` (wenn > 0) erreicht oder
/// unterschreitet.
List<CraftMaterial> lowStockMaterials(List<CraftMaterial> materials) {
  return materials
      .where((m) =>
          m.minimumStock != null &&
          m.minimumStock! > 0 &&
          m.quantity <= m.minimumStock!)
      .toList();
}

/// Gruppiert Materialien nach ihrem Lagerort („Wo liegt was?“).
Map<String, List<CraftMaterial>> groupMaterialsByLocation(
  List<CraftMaterial> materials,
) {
  final map = <String, List<CraftMaterial>>{};
  for (final m in materials) {
    final loc = m.location.trim().isEmpty ? 'Ohne Lagerort' : m.location.trim();
    map.putIfAbsent(loc, () => []).add(m);
  }
  final sortedKeys = map.keys.toList()..sort();
  return {for (final k in sortedKeys) k: map[k]!};
}

// ───────────────────────────────────────────────────────────────────────────
// 4. Druckbarer Neo-Tactile HTML/PDF-Baubericht
// ───────────────────────────────────────────────────────────────────────────

class BuildReportExporter {
  static String escapeHtml(String text) => text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  /// Erzeugt einen vollständigen, druckfertigen HTML-Baubericht (`@media print`
  /// optimiert für „Als PDF speichern“ auf macOS, Android und iOS).
  static String buildHtmlReport({
    required CraftProject project,
    required List<CraftMaterial> materials,
    List<ProjectNote> notes = const [],
  }) {
    final matById = {for (final m in materials) m.id: m};
    final doneSteps = project.steps.where((s) => s.isDone).length;
    final pct = (project.progress * 100).round();

    final stepsHtml = project.steps.isEmpty
        ? '<p><em>Keine Arbeitsschritte hinterlegt.</em></p>'
        : '<ul class="steps">${project.steps.map((s) => '<li class="${s.isDone ? 'done' : ''}">${s.isDone ? '✅' : '⬜'} ${escapeHtml(s.title)}</li>').join()}</ul>';

    final bomRows = project.materials.map((u) {
      final mat = matById[u.materialId];
      final name = mat?.name ?? u.materialId;
      final unit = mat?.unit ?? '';
      final lineCost = mat?.unitPrice != null ? mat!.unitPrice! * u.quantity : null;
      return '<tr><td>${escapeHtml(name)}</td><td>${u.quantity} ${escapeHtml(unit)}</td><td>${lineCost != null ? '${lineCost.toStringAsFixed(2)} €' : '–'}</td></tr>';
    }).join();

    final bomHtml = project.materials.isEmpty
        ? '<p><em>Keine Materialien zugeordnet.</em></p>'
        : '<table><thead><tr><th>Material</th><th>Menge</th><th>Preis</th></tr></thead><tbody>$bomRows</tbody></table>';

    final notesHtml = notes.isEmpty
        ? ''
        : '<h2>Notizen</h2>${notes.map((n) => '<div class="note">${escapeHtml(n.content)}</div>').join()}';

    return '''<!doctype html>
<html lang="de">
<head>
<meta charset="utf-8">
<title>Baubericht – ${escapeHtml(project.title)}</title>
<style>
  body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif; color: #111827; max-width: 820px; margin: 28px auto; padding: 0 20px; }
  .hero { background: #0066FF; color: #fff; border: 3px solid #111827; border-radius: 18px; padding: 20px 24px; box-shadow: 0 5px 0 #111827; }
  .badge { display: inline-block; background: #FFB800; color: #111827; border: 2px solid #111827; border-radius: 999px; padding: 3px 11px; font-weight: 800; font-size: 12px; margin-right: 6px; }
  .bar { height: 14px; background: #EEF0FF; border: 2px solid #111827; border-radius: 999px; overflow: hidden; margin-top: 12px; }
  .bar > div { height: 100%; width: $pct%; background: ${pct >= 100 ? '#00C853' : '#FFB800'}; }
  h2 { margin-top: 26px; border-bottom: 2px solid #111827; padding-bottom: 4px; }
  ul.steps { list-style: none; padding: 0; }
  ul.steps li { padding: 8px 12px; margin: 6px 0; border: 2px solid #111827; border-radius: 10px; font-weight: 600; }
  ul.steps li.done { background: #C6FFC6; text-decoration: line-through; }
  table { width: 100%; border-collapse: collapse; margin-top: 8px; }
  th, td { border: 2px solid #111827; padding: 8px 10px; text-align: left; }
  th { background: #DAE1FF; }
  .note { border: 2px solid #111827; background: #FFDEA8; border-radius: 10px; padding: 10px 12px; margin: 8px 0; white-space: pre-wrap; }
  @media print { body { margin: 0; } .hero { box-shadow: none; } }
</style>
</head>
<body>
  <div class="hero">
    <div>
      <span class="badge">${escapeHtml(project.category ?? 'Allgemein')}</span>
      <span class="badge">$pct% ($doneSteps/${project.steps.length})</span>
      ${project.timeSpentHours != null ? '<span class="badge">${project.timeSpentHours} Std.</span>' : ''}
      ${project.cost != null ? '<span class="badge">${project.cost!.toStringAsFixed(2)} €</span>' : ''}
    </div>
    <h1 style="margin:12px 0 6px">${escapeHtml(project.title)}</h1>
    ${project.whereILeftOff != null && project.whereILeftOff!.isNotEmpty ? '<p style="margin:0"><strong>Stand:</strong> ${escapeHtml(project.whereILeftOff!)}</p>' : ''}
    <div class="bar"><div></div></div>
  </div>
  <h2>Arbeitsschritte</h2>
  $stepsHtml
  <h2>Stückliste (BOM)</h2>
  $bomHtml
  $notesHtml
  <p style="margin-top:32px;font-size:12px;color:#404758">Erstellt mit Bastelbuch</p>
</body>
</html>''';
  }

  /// Speichert den HTML/PDF-Baubericht lokal im Dokumente-Ordner.
  static Future<File> saveReportFile({
    required CraftProject project,
    required List<CraftMaterial> materials,
    List<ProjectNote> notes = const [],
  }) async {
    final dir = await getApplicationDocumentsDirectory();
    final safeTitle = project.title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9äöüß]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final fileName =
        'baubericht_${safeTitle.isEmpty ? project.id : safeTitle}.html';
    final file = File('${dir.path}/$fileName');
    final html = buildHtmlReport(
      project: project,
      materials: materials,
      notes: notes,
    );
    await file.writeAsString(html);
    return file;
  }
}

// ───────────────────────────────────────────────────────────────────────────
// 5. UI-Komponenten (Neo-Tactile Dialoge & Karten)
// ───────────────────────────────────────────────────────────────────────────

/// Kompakte Pro-Werkzeugleiste für Werkbank/Übersicht (Widget-Ersatz + Tools).
class ProWorkbenchBanner extends StatelessWidget {
  const ProWorkbenchBanner({
    required this.activeProject,
    required this.lowStockCount,
    required this.onIncrementCounter,
    required this.onOpenActiveProject,
    required this.onOpenCutList,
    required this.onOpenQrLabels,
    required this.onOpenSmartCapture,
    super.key,
  });

  final CraftProject? activeProject;
  final int lowStockCount;
  final VoidCallback? onIncrementCounter;
  final VoidCallback? onOpenActiveProject;
  final VoidCallback onOpenCutList;
  final VoidCallback onOpenQrLabels;
  final VoidCallback onOpenSmartCapture;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderStrong = isDark ? Colors.white.withValues(alpha: 0.26) : _pfInk;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (activeProject != null) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _pfInk,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: borderStrong, width: 2),
              boxShadow: const [
                BoxShadow(color: _pfBlue, blurRadius: 0, offset: Offset(0, 4)),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: onOpenActiveProject,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'SCHNELL-WIDGET · AKTIV',
                          style: TextStyle(
                            color: _pfAmber,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          activeProject!.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        if (activeProject!.whereILeftOff != null &&
                            activeProject!.whereILeftOff!.isNotEmpty)
                          Text(
                            activeProject!.whereILeftOff!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                if (onIncrementCounter != null)
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _pfAmber,
                      foregroundColor: _pfInk,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(color: Colors.white24, width: 1.5),
                      ),
                    ),
                    onPressed: onIncrementCounter,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(
                      '${activeProject!.counterValue}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _ProToolChip(
              icon: Icons.straighten_rounded,
              label: 'Schnittlisten-Rechner',
              bgColor: _pfBlueSoft,
              fgColor: const Color(0xFF001946),
              onTap: onOpenCutList,
            ),
            _ProToolChip(
              icon: Icons.qr_code_2_rounded,
              label: 'QR-Lageretiketten',
              bgColor: _pfAmberSoft,
              fgColor: const Color(0xFF271900),
              onTap: onOpenQrLabels,
            ),
            _ProToolChip(
              icon: Icons.mic_none_rounded,
              label: 'Smart-Eingabe / Text',
              bgColor: _pfMintSoft,
              fgColor: const Color(0xFF002108),
              onTap: onOpenSmartCapture,
            ),
            if (lowStockCount > 0)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: _pfCoral,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: borderStrong, width: 2),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '$lowStockCount× Nachbestellen!',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _ProToolChip extends StatelessWidget {
  const _ProToolChip({
    required this.icon,
    required this.label,
    required this.bgColor,
    required this.fgColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color bgColor;
  final Color fgColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderStrong = isDark ? Colors.white.withValues(alpha: 0.26) : _pfInk;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? Color.lerp(bgColor, _pfInk, 0.72)! : bgColor,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: borderStrong, width: 2),
            boxShadow: isDark
                ? null
                : const [
                    BoxShadow(color: _pfInk, blurRadius: 0, offset: Offset(0, 2)),
                  ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: isDark ? Colors.white : fgColor),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: isDark ? Colors.white : fgColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dialog für den 2D-Schnittlisten- & Verschnitt-Rechner.
class CutListCalculatorDialog extends StatefulWidget {
  const CutListCalculatorDialog({super.key});

  @override
  State<CutListCalculatorDialog> createState() =>
      _CutListCalculatorDialogState();
}

class _CutListCalculatorDialogState extends State<CutListCalculatorDialog> {
  final _sheetW = TextEditingController(text: '1200');
  final _sheetH = TextEditingController(text: '600');
  final _kerf = TextEditingController(text: '3');
  final _partName = TextEditingController(text: 'Brett');
  final _partW = TextEditingController(text: '400');
  final _partH = TextEditingController(text: '300');
  final _partQty = TextEditingController(text: '2');
  final _parts = <CutPart>[
    const CutPart(name: 'Seite', widthMm: 500, heightMm: 300, quantity: 2),
    const CutPart(name: 'Boden', widthMm: 600, heightMm: 300, quantity: 1),
  ];

  @override
  void dispose() {
    _sheetW.dispose();
    _sheetH.dispose();
    _kerf.dispose();
    _partName.dispose();
    _partW.dispose();
    _partH.dispose();
    _partQty.dispose();
    super.dispose();
  }

  void _addPart() {
    final w = double.tryParse(_partW.text.replaceAll(',', '.')) ?? 0;
    final h = double.tryParse(_partH.text.replaceAll(',', '.')) ?? 0;
    final q = int.tryParse(_partQty.text) ?? 1;
    final name = _partName.text.trim();
    if (w <= 0 || h <= 0 || q <= 0 || name.isEmpty) return;
    setState(() {
      _parts.add(CutPart(name: name, widthMm: w, heightMm: h, quantity: q));
    });
  }

  @override
  Widget build(BuildContext context) {
    final sw = double.tryParse(_sheetW.text.replaceAll(',', '.')) ?? 1200;
    final sh = double.tryParse(_sheetH.text.replaceAll(',', '.')) ?? 600;
    final kerf = double.tryParse(_kerf.text.replaceAll(',', '.')) ?? 3;
    final res = CutListCalculator.pack(
      sheetWidthMm: sw,
      sheetHeightMm: sh,
      parts: _parts,
      kerfMm: kerf,
    );

    return AlertDialog(
      title: const Text('Schnittlisten- & Verschnitt-Rechner'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _sheetW,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Platte B (mm)',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _sheetH,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Platte H (mm)',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 88,
                    child: TextField(
                      controller: _kerf,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Schnitt',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _partName,
                      decoration: const InputDecoration(
                        labelText: 'Teil',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: TextField(
                      controller: _partW,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'B',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: TextField(
                      controller: _partH,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'H',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 56,
                    child: TextField(
                      controller: _partQty,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Anz.',
                        isDense: true,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Teil hinzufügen',
                    onPressed: _addPart,
                    icon: const Icon(Icons.add_circle, color: _pfBlue),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _parts.asMap().entries.map((entry) {
                  final p = entry.value;
                  return InputChip(
                    label: Text(
                      '${p.quantity}× ${p.name} (${p.widthMm.round()}×${p.heightMm.round()})',
                    ),
                    onDeleted: () => setState(() => _parts.removeAt(entry.key)),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _pfMintSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _pfInk, width: 2),
                ),
                child: Text(
                  'Platten nötig: ${res.sheetCount} · Ausnutzung: ${(res.usedAreaRatio * 100).toStringAsFixed(1)}% · Verschnitt: ${res.wastePercent.toStringAsFixed(1)}%',
                  style: const TextStyle(
                    color: _pfInk,
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ),
              if (res.unplaced.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Zu groß für Platte: ${res.unplaced.map((p) => p.name).join(', ')}',
                  style: const TextStyle(
                    color: _pfCoral,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              for (var i = 0; i < res.sheetCount; i++) ...[
                Text(
                  'Platte ${i + 1} (${sw.round()}×${sh.round()} mm)',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 4),
                AspectRatio(
                  aspectRatio: (sw / sh).clamp(0.4, 3.0),
                  child: CustomPaint(
                    painter: _CutSheetPainter(
                      sheetWidth: sw,
                      sheetHeight: sh,
                      parts: res.placed
                          .where((p) => p.sheetIndex == i)
                          .toList(),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Schließen'),
        ),
      ],
    );
  }
}

class _CutSheetPainter extends CustomPainter {
  _CutSheetPainter({
    required this.sheetWidth,
    required this.sheetHeight,
    required this.parts,
  });

  final double sheetWidth;
  final double sheetHeight;
  final List<PlacedCutPart> parts;

  static const _fills = [
    Color(0xFFDAE1FF),
    Color(0xFFFFDEA8),
    Color(0xFFC6FFC6),
    Color(0xFFFFD9DC),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = const Color(0xFFF3F4F6);
    final borderPaint = Paint()
      ..color = _pfInk
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.drawRect(Offset.zero & size, bgPaint);
    canvas.drawRect(Offset.zero & size, borderPaint);

    final sx = size.width / sheetWidth;
    final sy = size.height / sheetHeight;

    for (var i = 0; i < parts.length; i++) {
      final p = parts[i];
      final rect = Rect.fromLTWH(
        p.x * sx,
        p.y * sy,
        p.width * sx,
        p.height * sy,
      );
      canvas.drawRect(rect, Paint()..color = _fills[i % _fills.length]);
      canvas.drawRect(rect, borderPaint);

      final tp = TextPainter(
        text: TextSpan(
          text: '${p.name}\n${p.width.round()}×${p.height.round()}',
          style: const TextStyle(
            color: _pfInk,
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: (rect.width - 4).clamp(0, 300));
      if (rect.width > 24 && rect.height > 18) {
        tp.paint(canvas, Offset(rect.left + 4, rect.top + 3));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CutSheetPainter oldDelegate) =>
      oldDelegate.parts != parts ||
      oldDelegate.sheetWidth != sheetWidth ||
      oldDelegate.sheetHeight != sheetHeight;
}

/// Druckbare QR-Etiketten für jeden Lagerort („Wo liegt was?“).
class StorageQrLabelsDialog extends StatelessWidget {
  const StorageQrLabelsDialog({required this.materials, super.key});

  final List<CraftMaterial> materials;

  @override
  Widget build(BuildContext context) {
    final grouped = groupMaterialsByLocation(materials);
    return AlertDialog(
      title: const Text('QR-Lageretiketten („Wo liegt was?“)'),
      content: SizedBox(
        width: 460,
        child: grouped.isEmpty
            ? const Text('Noch keine Materialien im Vorrat angelegt.')
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: grouped.entries.map((entry) {
                    final loc = entry.key;
                    final items = entry.value;
                    final qrPayload = 'BASTELBUCH_LOC:$loc';
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _pfInk, width: 2),
                      ),
                      child: Row(
                        children: [
                          QrImageView(
                            data: qrPayload,
                            version: QrVersions.auto,
                            size: 84,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  loc,
                                  style: const TextStyle(
                                    color: _pfInk,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                ...items.take(5).map(
                                      (m) => Text(
                                        '• ${m.name} (${m.quantity} ${m.unit})',
                                        style: const TextStyle(
                                          color: _pfInk,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                if (items.length > 5)
                                  Text(
                                    '+ ${items.length - 5} weitere',
                                    style: const TextStyle(
                                      color: Colors.black54,
                                      fontSize: 11,
                                    ),
                                  ),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton.icon(
                                    onPressed: () {
                                      Clipboard.setData(
                                        ClipboardData(text: qrPayload),
                                      );
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Code für „$loc“ kopiert.',
                                          ),
                                          behavior: SnackBarBehavior.floating,
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.copy, size: 15),
                                    label: const Text('Code'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Schließen'),
        ),
      ],
    );
  }
}

/// Dialog für schnelle Text-/Sprach-/Kassenzettel-Erfassung (offline).
class SmartQuickCaptureDialog extends StatefulWidget {
  const SmartQuickCaptureDialog({super.key});

  @override
  State<SmartQuickCaptureDialog> createState() =>
      _SmartQuickCaptureDialogState();
}

class _SmartQuickCaptureDialogState extends State<SmartQuickCaptureDialog> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parsed = SmartNoteParser.parse(_input.text);
    return AlertDialog(
      title: const Text('Smart-Eingabe / Diktat / Zettel'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Tipp: Nutze die Mikrofon-Taste deiner Tastatur oder füge einen Kassenzettel ein (eine Info pro Zeile).',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _input,
                maxLines: 5,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText:
                      'z. B.\nKanten sind geschliffen\nNoch 2 Dosen Lack 14,90€\n3x Eichenholz besorgen',
                ),
              ),
              if (!parsed.isEmpty) ...[
                const SizedBox(height: 12),
                if (parsed.materials.isNotEmpty)
                  Text(
                    'Materialien (${parsed.materials.length}): ${parsed.materials.map((m) => '${m.quantity} ${m.unit} ${m.name}').join(', ')}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                if (parsed.doneSteps.isNotEmpty)
                  Text(
                    'Erledigt (${parsed.doneSteps.length}): ${parsed.doneSteps.join(', ')}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                if (parsed.openSteps.isNotEmpty)
                  Text(
                    'Offen (${parsed.openSteps.length}): ${parsed.openSteps.join(', ')}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                if (parsed.notes.isNotEmpty)
                  Text(
                    'Notizen (${parsed.notes.length})',
                    style: const TextStyle(fontSize: 12),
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
          onPressed: parsed.isEmpty
              ? null
              : () => Navigator.of(context).pop(parsed),
          child: const Text('Übernehmen'),
        ),
      ],
    );
  }
}

/// Kategorie-Budget & Wochen-Auswertungs-Karte für die Werkbank.
class WorkbenchBudgetCard extends StatelessWidget {
  const WorkbenchBudgetCard({required this.projects, super.key});

  final List<CraftProject> projects;

  @override
  Widget build(BuildContext context) {
    if (projects.isEmpty) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderStrong = isDark ? Colors.white.withValues(alpha: 0.26) : _pfInk;

    final byCat = <String, double>{};
    var maxCost = 0.0;
    for (final p in projects) {
      final cat = p.category ?? 'Allgemein';
      final next = (byCat[cat] ?? 0) + (p.cost ?? 0);
      byCat[cat] = next;
      if (next > maxCost) maxCost = next;
    }
    final activeCount =
        projects.where((p) => p.status == ProjectStatus.inWork).length;
    final doneCount =
        projects.where((p) => p.status == ProjectStatus.completed).length;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? Theme.of(context).colorScheme.surface : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderStrong, width: 2),
        boxShadow: isDark
            ? null
            : const [
                BoxShadow(color: _pfInk, blurRadius: 0, offset: Offset(0, 4)),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.pie_chart_rounded, color: _pfBlue),
              const SizedBox(width: 8),
              Text(
                'Budget & Aktivität',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w900),
              ),
              const Spacer(),
              Text(
                '$activeCount aktiv · $doneCount fertig',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...byCat.entries.map((e) {
            final ratio = maxCost > 0 ? (e.value / maxCost).clamp(0.0, 1.0) : 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          e.key,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '${e.value.toStringAsFixed(2)} €',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Container(
                    height: 10,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white12 : const Color(0xFFEEF0FF),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: borderStrong, width: 1.5),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: ratio,
                        backgroundColor: Colors.transparent,
                        color: _pfBlue,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
