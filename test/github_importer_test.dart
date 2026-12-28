import 'package:flutter_test/flutter_test.dart';
import 'package:bastelprojekt_app/github_importer.dart';

void main() {
  group('GitHubRepoRef.parse', () {
    test('parses standard github.com URLs and .git', () {
      final a = GitHubRepoRef.parse('https://github.com/maker/led-lamp');
      expect(a, isNotNull);
      expect(a!.owner, 'maker');
      expect(a.repo, 'led-lamp');
      expect(a.branch, isNull);

      final b = GitHubRepoRef.parse('https://github.com/maker/led-lamp.git');
      expect(b!.repo, 'led-lamp');
    });

    test('parses tree/blob subpaths and owner/repo shorthand', () {
      final a = GitHubRepoRef.parse(
        'https://github.com/maker/cnc/tree/main/hardware/v2',
      );
      expect(a!.branch, 'main');
      expect(a.subpath, 'hardware/v2');

      final b = GitHubRepoRef.parse('maker/wood-desk');
      expect(b!.owner, 'maker');
      expect(b.repo, 'wood-desk');
    });

    test('rejects invalid URLs', () {
      expect(GitHubRepoRef.parse(''), isNull);
      expect(GitHubRepoRef.parse('https://example.com/a/b'), isNull);
    });
  });

  group('GitHubProjectImporter.parseMarkdownAndBom', () {
    test('extracts title, Markdown BOM table, steps, and Elektronik category', () {
      const readme = '''
# ESP32 Matrix Uhr

Eine smarte LED-Uhr.

## Bill of Materials

| Part | Qty | Unit |
| --- | --- | --- |
| ESP32 DevKit | 1 | Stk. |
| WS2812B LED Strip | 2.5 | m |
| M3x10 Schraube | 8 | pcs |

## Assembly

1. Gehäuse drucken
2. LEDs verlöten
3. Firmware flashen
''';

      final res = GitHubProjectImporter.parseMarkdownAndBom(
        repoRef: const GitHubRepoRef(owner: 'da', repo: 'matrix-clock'),
        repoName: 'matrix-clock',
        topics: const ['esp32', 'led'],
        readmeMarkdown: readme,
      );

      expect(res.title, 'ESP32 Matrix Uhr');
      expect(res.category, 'Elektronik');
      expect(res.tags, containsAll(['esp32', 'led', 'github']));
      expect(res.parts.length, 3);
      expect(res.parts[0].name, 'ESP32 DevKit');
      expect(res.parts[0].quantity, 1);
      expect(res.parts[1].name, 'WS2812B LED Strip');
      expect(res.parts[1].quantity, 2.5);
      expect(res.parts[1].unit, 'm');
      expect(res.steps.map((s) => s.title), [
        'Gehäuse drucken',
        'LEDs verlöten',
        'Firmware flashen',
      ]);
    });

    test('extracts bulleted Teileliste and CSV BOM without duplicates', () {
      const readme = '''
# Eichenhocker

## Teileliste
- 4x Eichenbein 45cm
- [ ] Holzleim (x1)
''';
      const csv = '''
Part,Quantity,Unit
Eichenbein 45cm,4,Stk.
Sitzplatte Eiche,1,Stk.
''';

      final res = GitHubProjectImporter.parseMarkdownAndBom(
        repoRef: const GitHubRepoRef(owner: 'da', repo: 'stool'),
        repoName: 'stool',
        readmeMarkdown: readme,
        bomContent: csv,
        bomSource: 'bom.csv',
      );

      expect(res.category, 'Holz');
      expect(res.parts.length, 3);
      expect(res.parts.map((p) => p.name), [
        'Eichenbein 45cm',
        'Holzleim',
        'Sitzplatte Eiche',
      ]);
    });
  });
}
