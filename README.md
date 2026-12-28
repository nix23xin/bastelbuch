<p align="center">
  <img src="docs/logo.png" alt="Bastelbuch Logo" width="140" />
</p>

# Bastelbuch

**Bastelbuch** ist eine ruhige, offline-fähige Flutter-App für **macOS** und **Android** zur Verwaltung von Bastel-, Holz-, Elektronik-, Näh- und Werkstattprojekten – inklusive Materialvorrat, automatischer Einkaufsliste, GitHub-Projektimport und optionaler Ende-zu-Ende-verschlüsselter Cloud-Synchronisation.

---

## Download (Plug & Play)

Fertige Builds für **macOS** (`Bastelbuch-macOS.zip`) und **Android** (`Bastelbuch-Android.apk`) gibt es direkt unter:

👉 **[Neuestes Release herunterladen](https://github.com/nix23xin/bastelbuch/releases/latest)**

- **macOS:** ZIP entpacken, `Bastelbuch.app` in *Programme* ziehen. Beim ersten Start (da nicht über den Mac App Store signiert) ggf. per **Rechtsklick → Öffnen** starten.
- **Android:** `Bastelbuch-Android.apk` herunterladen und auf dem Gerät installieren (*Installation aus unbekannten Quellen* zulassen).

*(Die öffentlichen Release-Builds laufen komplett lokal ohne Account oder Server. Optionaler Cloud-Sync über ein eigenes Supabase-Projekt ist unten beschrieben.)*

---

## Features

- **Projektverwaltung mit Stil**
  - Visuelle Projektkarten mit Cover-Foto oder Paletten-Gradient, Status-Wechsel (`Geplant`, `In Arbeit`, `Pausiert`, `Abgeschlossen`) und Status-Filterleiste, Suche, Kategorie- und Tag-Filtern.
  - Eigene **Projekt-Innenansicht** (kein Popup) mit Hero-Banner, sichtbaren Scrollbars und 4 Tabs:
    - **Übersicht:** *„Wo ich aufgehört habe“*-Anker, integrierter **Session-Timer** (übernimmt gestoppte Zeit direkt ins Projekt), großer **Reihen-/Wiederholungs-Zähler**, abhakbare Arbeitsschritte mit Fälligkeitsdatum, Materialzuordnung und Fotogalerie.
    - **Notizen:** Erstellen, bearbeiten und löschen.
    - **Anmerkungen:** Kommentare projektbezogen oder direkt zu einzelnen Arbeitsschritten.
    - **Timeline:** Chronologische Übersicht aus Notizen, Anmerkungen und Projekt-Updates.
- **GitHub-Import**
  - Öffentliche GitHub-Repositories (URL, `owner/repo` oder direkt eingefügtes README) auslesen.
  - Erkennt automatisch Titel, Kategorie, Topics (Tags), **Teilelisten / Stücklisten (BOM)** aus Markdown-Tabellen, Listen oder `bom.csv`/`parts.csv` sowie Arbeitsschritte.
  - Fehlende Teile werden mit Bestand `0` im Vorrat angelegt und erscheinen direkt auf der Einkaufsliste.
- **Materialvorrat & Einkaufsliste**
  - Mengen, Einheiten (inkl. Schnellauswahl), Aufbewahrungsort, Kategorie, Farbe, Größe, Marke, Mindestbestand und lokales Foto.
  - Automatische Einkaufsliste aus Fehlmengen über alle Projekte hinweg, mit Bestätigungsdialog zum Einbuchen der tatsächlich gekauften Menge.
  - Automatische Bestandsabbuchung beim Projektabschluss (nach Bestätigung).
- **Vorlagen & JSON-Backup**
  - Projektvorlagen mit eigenen Arbeitsschritten und typischen Materialien.
  - Kompletter JSON-Export und -Import in den Einstellungen.
- **Freie Farbpalette & Design**
  - 6 fertige Farbpaletten (*Werkstatt*, *Wald*, *Terrakotta*, *Schiefer*, *Lavendel*, *Meer*) sowie frei wählbare Primär-, Akzent- und Hintergrundfarbe für Light & Dark Mode.
  - Anpassbare Übersichtsseite (Bereiche ein-/ausblenden und umsortieren) und DE/EN-Umschaltung.
- **Sicherheit, Sync & Teilen (optional über Supabase)**
  - Client-seitige AES-256-Verschlüsselung (`ENC2:` mit PBKDF2-HMAC-SHA256 und zufälligem Salt; abwärtskompatibel zu `ENC:`).
  - Sichere Ablage des Wiederherstellungsschlüssels in **macOS Keychain** bzw. **Android Keystore** (`flutter_secure_storage`) inkl. QR-Code und Schlüssel-Eingabe für Zweitgeräte.
  - Cloud-Sync, Konfliktlösungs-Dialog, Magic-Link-Login und Rollenfreigaben (`view`, `comment`, `edit`) über Supabase.

---

## Schnellstart (Lokal)

Voraussetzung: [Flutter SDK](https://docs.flutter.dev/get-started/install) (`>= 3.3.0`).

```bash
flutter pub get
flutter test
flutter run -d macos
```

Für Android (Gerät mit USB-Debugging oder Emulator):

```bash
flutter devices
flutter run -d <geraete-id>
```

---

## Cloud-Sync mit Supabase einrichten (optional)

Ohne Supabase-Keys läuft **Bastelbuch** vollständig lokal auf dem Gerät. Für Cloud-Synchronisation und Freigaben:

1. **Supabase-Tabellen & RLS anlegen:** Den Inhalt von [docs/supabase_schema.sql](docs/supabase_schema.sql) einmal im Supabase SQL Editor ausführen.
2. **Umgebungsvariablen anlegen:**
   ```bash
   cp .env.example .env
   ```
   und `SUPABASE_URL` sowie `SUPABASE_ANON_KEY` in `.env` eintragen (`.env` wird von Git ignoriert).
3. **Release-Builds für macOS & Android mit `.env` bauen:**
   ```bash
   ./scripts/build_with_supabase.sh
   ```

---

## Projektstruktur

- `lib/main.dart` – App-Shell, Navigation, Übersicht, Projekte, Vorrat, Einkauf, Vorlagen, Einstellungen & Farbpaletten-Picker
- `lib/project_detail_page.dart` – Vollseitige Projekt-Innenansicht (Hero, Timer, Zähler, Schritte, Notizen, Anmerkungen, Timeline)
- `lib/project_store.dart` – Datenmodelle, lokale Persistenz, PBKDF2/AES-Verschlüsselung, Keychain/Keystore, Supabase-Sync & Backup
- `lib/github_importer.dart` – GitHub-Repo-Fetcher und Parser für README, BOM-Tabellen, CSVs & Checklisten
- `lib/notification_service.dart` – Lokale Erinnerungen (fällige Schritte, überfällige Projekte, Material unter Minimum)
- `docs/supabase_schema.sql` – Postgres-Schema inkl. Row-Level-Security-Policies
- `docs/WIEDERHERSTELLUNGSSCHLÜSSEL.md` – Hinweise zum Wiederherstellungsschlüssel
- `test/` – 88 Unit- und Widget-Tests

---

## Lizenz

Dieses Projekt steht unter der **PolyForm Noncommercial License 1.0.0** (siehe [LICENSE](LICENSE)).  
Der Quellcode ist öffentlich einsehbar und darf für private, nicht-kommerzielle Zwecke genutzt und angepasst werden. Jede kommerzielle Nutzung bleibt ausschließlich **nix23xin** vorbehalten.
