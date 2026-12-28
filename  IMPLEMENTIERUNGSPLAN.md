# Implementierungsplan für Rest-Features
## Basierend auf der Feature-Lückenanalyse (21.12.2026)

## Übersicht
Dieser Plan gliedert die noch fehlende Umsetzung in logische Phasen. Jede Phase enthält konkrete Aufgaben, abhängig von vorherigen Phasen, und endet mit einer "Done-Definition", die überprüfbare Ergebnisse nennt.

**Voraussetzungen**
- Flutter-Projekt in `/Users/da/Documents/CLAUDEPROJEKTA/bastelprojekt_app`
- `flutter doctor -v` erfolgreich verlaufen
- Xcode für macOS-Build, Android Studio/Android SDK für Android-Build
- Der bestehende Code basiert auf `shared_preferences`, `encrypt` (AES) und lokaler `shared_preferences`-Speicherung

---

## Phase 1: Cloud-Synchronisation & E2E-Verschlüsselung
**Ziel**: Echte Synchronisation zwischen Android und Mac mit Ende-zu-Ende-Verschlüsselung, bei der der Server nur verschlüsselte Nutzdaten sieht.

### Aufgaben
1. **Supabase-Projekt einrichten**
   - Supabase-Projekt erstellen, EU-Region auswählen (z.B. `eu-central-1`)
   - Datenbank-Tables für `projects`, `materials`, `templates` erstellen (Spalten für ID, JSON-Daten, Metadaten, Verschlüsselungs-Flag)
   - API-Keys (`SUPABASE_URL`, `SUPABASE_ANON_KEY`) in Flutter-Projekt hinterlegen (`.env` Datei, nicht ins Git!)

2. **Cloud-Speicher-Logik im `ProjectStore` erweitern**
   - `loadProjects()`: Zuerst Cloud-Download versuchen, bei Erfolg local überschreiben; bei Fehler lokal beibehalten
   - `saveProjects()`: Projekt-Daten nach Cloud pushen (Verschlüsselung bereits lokal per `encrypt` geschehen)
   - gleiche Ergänzungen für `MaterialStore` und `TemplateStore`

3. **Verschlüsselungsschlüssel-Management**
   - Pro Gerät generiertes Schlüsselpaar (öffentlicher/privater Schlüssel) oder abgeleiteter AES-Schlüssel aus Recovery-Key
   - Daten vor dem Upload clientseitig nochmals verschlüsseln (Layer-2-Verschlüsselung)
   - Recovery-Key never an Server senden; nur lokal in `shared_preferences` sichern

4. **Konfliktlösung (Conflict Resolution)**
   - Einfaches "letzte Schreiberin/letzter Schreiber gewinnt" als MVP starten
   - Oder vector clocks minimal implementieren: jeder Änderung einen Timestamp und Geräte-ID beiweisen
   - Bei Sync: Wenn Versionen unterschiedlich sind, Both-Versionen im UI anzeigen und User zur Wahl stellen

5. **Tests**
   - Auf Android und macOS: Projekt ändern, offline gehen, ändern, wieder online gehen → Daten sollen synchronisiert sein
   - Verschlüsselung testen: Ohne Recovery-Key darf der Server-Inhalt nicht gelesen werden

### Done-Definition
- `flutter run -d macos` und `flutter run -d <android-emulator>` zeigen identische Projektdaten nach Sync
- Server-Rohdaten sind ohne Schlüssel unlesbar
- Konfliktfall löst sich entweder automatisch oder nach User-Entscheidung

---

## Phase 2: Teilen & Berechtigungen (Einladungen)
**Ziel**: Eingeladene Personen können per E-Mail-Link auf Projekte zugreifen; Rechte (Ansehen/Bearbeiten/Kommentieren) sind pro Einladung einstellbar.

### Aufgaben
1. **Authentifizierung via E-Mail-Link**
   - Supabase Auth verwenden: Magic Link an E-Mail senden
   - Nach Anmeldung `user.id` im Token verfügbar machen
   - Prüfen, ob eingeladene Person für Projekt/ Material berechtigt ist

2. **Berechtigungsmodell**
   - Projekte: `view`, `edit`, `comment`
   - Materialvorrat: `view`, `edit` (separat von Projekt-Rechten)
   - Speicherung: `project_permissions` Tabelle (project_id, user_id, role)
   - gleiche Tabelle für `material_permissions`

3. **Einladungs-Flow**
   - In Settings: "Projekt einladen" → E-Mail eingeben → Rolle wählen (Ansehen/Bearbeiten)
   - System sendet Magic Link an Eingeladene
   - Link enthält Projekt-ID und berechtigtes Rolle-Token
   - Bei erstmaligem Öffnen: E-Mail erfassen, Rolle prüfen, Zugang gewähren

4. **Widerruf**
   - Eintrag in `project_permissions` / `material_permissions` löschen
   - Künftiger Zugriff gesperrt; bereits entschlüsselte Inhalte bleiben (kann nicht rückgängig gemacht werden – ist im Plan explizit vermerkt)

### Done-Definition
- Eingeladene Person erhält Magic Link, meldet sich an, kann Projekt entsprechend Rolle nutzen
- Selbst eingeladene Personen ohne Anmeldung erhalten nur "Access Denied"
- Berechtigungen können von Inhaber:in jederzeit widerrufen werden

---

## Phase 3: Offline & Konfliktlösung
**Ziel**: Änderungen, die beide Geräte offline getätigt haben, werden beim Wiederverbinden sauber zusammengeführt oder zur Entscheidung gestellt.

### Aufgaben
1. **Change Journal / Protokoll**
   - Jede lokale Änderung (Projekt-Status, Materialmenge, Schritt-Status) protokollieren mit:
     - `timestamp`, `geräte-id`, `änderungstyp`, `old-value`, `new-value`
   - Protokoll in `shared_preferences` zwischenspeichern

2. **Sync-Prozess erweitern**
   - Beim Online-gehen: Cloud-Daten laden, mit lokalem Journal abgleichen
   - Wenn lokal newer als Cloud: Cloud aktualisieren, Journal clearen
   - Wenn Cloud newer als lokal: Lokale Daten überschreiben (oder nach User fragen)

3. **Konflikt-Detection**
   - Wenn beide Geräte dieselbe Projekt-Änderung vorgenommen haben: Both-Versionen im Dialog anzeigen
   - User wählt "Lokale Version behalten", "Cloud-Version behalten" oder "Benutzerdefinierte Kombination"

### Done-Definition
- Szenario: Gerät A ändert Status auf "In Arbeit", Gerät B ändert Fortschritt prozentual; beide offline; nach Verbinden zeigt App beide Änderungen und fragt nach Priorisierung – Daten gehen nicht verloren.

---

## Phase 4: Erinnerungen & Benachrichtigungen
**Ziel**: Konkrete Auslöser für Benachrichtigungen (Schritt fällig, Material unter Minimum, Projekt überfällig) werden definiert und systemweite Benachrichtigungen können ein-/ausgeschaltet werden.

### Aufgaben
1. **Trigger definieren**
   - `Schritt fällig`: Wenn `ProjectStep.isDueDateSet == true` und `dueDate <= jetzt + 2 Tage`
   - `Material unter Minimum`: Wenn `material.quantity - reserved <= material.minimum_threshold`
   - `Projekt überfällig`: Wenn `project.targetDate <= jetzt + 3 Tage` und `project.status != completed`

2. **Benachrichtigungs-Service**
   - `flutter_native_sessions`-Package (oder ähnlicher) für lokale Notifications einbinden
   - iOS: `flutter_alarms` oder native API für Permission anfordern
   - Android: `local_notification`-Package, Permission bei erstmaligem Gebrauch anfordern

3. **Einbindung in Settings**
   - Schalter "Erinnerungen aktivieren" bereits da – nun echte Permission + Trigger hinzufügen
   - Pro Trigger Checkbox im Settings (optional)
   - `onChanged`-Handler rufen `setNotificationsEnabled` auf und starten/stoppen den Timer/Service

4. **Testen**
   - Foreground und Background: Notification erscheint bei Klick App-Start oder Navigation zur relevanten Ansicht

### Done-Definition
- Schalter in Settings aktiviert Permission-Abfrage
- Nach Klick "Schritt fällig in 2 Tagen" erscheint Notification (Test auf beiden Plattformen)
- Deaktivieren des Schalters unterbindet weitere Notifications

---

## Phase 5: Einkaufsspeicherung
**Ziel**: Wenn User im Shopping-Item "Bestätigen" drückt, wird die tatsächlich gekaufte Menge in den Materialvorrat übernommen.

### Aufgaben
1. **Shopping-Item Status erweitern**
   - `ShoppingItem` um `status: 'pending' | 'confirmed' | 'cancelled'` erweitern
   - UI: CheckboxListTile hat nun drei Zustände oder einen "Bestätigen"-Button

2. **Bestätigungs-Dialog**
   - Beim Antippen eines Einkaufs-Items: Dialog "Menge übernommen: X von Y"? [Bestätigen] [Abbrechen]
   - Nach Bestätigung: `MaterialStore.deductMaterials()` aufrufen mit der bestätigten Menge
   - `ShoppingItem` auf `confirmed` setzen und lokal speichern

3. **Doppelte-Eintrag-Vermeidung**
   - Wenn User Artikel bereits einmal bestätigt hat, darf keine Doppelbuchung erfolgen
   - Check: `shoppingList()` nur Artikel mit `status == 'pending'` zurückliefern

### Done-Definition
- User kann im Shopping-Item die tatsächliche Menge eintragen und bestätigen
- Nach Bestätigung aktualisiert sich der Materialvorrat sofort
- Neustart der App: bestätigte Einträge sind persistiert,pending-Eträge erscheinen weiterhin

---

## Phase 6: Kommentare an Projekten und Schritten
**Ziel**: User können Kommentare hinterlassen; sichtbar für alle mit Projekt-Zugang.

### Aufgaben
1. **Datenmodelle**
   - `Comment` Klasse: `id`, `projectId` (optional), `stepId` (optional), `authorName`, `authorEmail`, `content`, `createdAt`, `likes`
   - `Comment` lokal in `shared_preferences` pro Projekt speichern (oder später Cloud-Tabelle)

2. **UI-Elemente**
   - In `_ProjectCard`: Comment-Icon hinzufügen, beim Antippen Comment-Flow öffnen
   - In `ProjectDetailDialog`: Comments list unten anzeigen
   - Schreib-Floating-Action-Button oder BottomSheet für neuen Kommentar

3. **Berechtigungs-Check**
   - Nur eingeladene Personen (oder Projektbesitzer) dürfen Kommentare schreiben
   - Anzeige: "Nur Projektbesitzer können kommentieren" bei ungerechtfertigtem Zugriff

### Done-Definition
- User kann auf "Kommentar schreiben" tippen, Text absenden
- Kommentar erscheint unter Projekt/Schritt mit Autor und Zeitstempel
- Ohne gültigen Zugang: Button "Kommentar schreiben" ist ausgeblendet / deaktiviert

---

## Phase 7: Sicherheit & Wiederherstellungsschlüssel
**Ziel**: Nutzerführung beim Recovery-Key, Backup und Verlust-Szenarien.

### Aufgaben
1. **UI verbessern**
   - Recovery-Key sichtbar machen (copy-to-clipboard)
   - Erklärungstext: "Ohne diesen Schlüssel verlieren Sie den Zugang zu Ihren Daten bei Geräteverlust"
   - Optional: Schlüssel als QR-Code anzeigen zum Ausdrucken

2. **Wiederherstellungstest**
   - Szenario: App deinstallieren, neue Installation, Recovery-Key eingeben → Alle Daten sollten wieder verfügbar sein
   - Szenario: Schlüssel verloren → Daten sind unwiederbringlich verloren (klares UI-Warning)

3. **Dokumentation**
   - Interne DOK oder Kommentar im Code hinterlegen: "Wichtige Hinweise zur Schlüssel-Verwaltung"
   - User-facing Text in Settings über Recovery-Key pflegen

### Done-Definition
- User kann Key kopieren und sicher aufbewahren
- Wiederherstellungstest erfolgreich: Neues Gerät, alte Daten da
- Verlust-Szenario klar kommuniziert: "Ohne Schlüssel: Daten verlieren"

---

## Phasen-Übersicht & Reihenfolge

| Phase | Schwerpunktthema | Abhängigkeiten |
|------|----------------|---------------|
| 1 | Cloud-Sync & E2E-Verschlüsselung | Flutter-Setup, ProjectStore/MaterialStore/TemplateStore Grundgerüst |
| 2 | Teilen & Berechtigungen | Phase 1 (Cloud vorhanden), Supabase Auth |
| 3 | Offline & Konfliktlösung | Phase 1 (Cloud & Journal), UI-Fähigkeit zum Dialog |
| 4 | Erinnerungen | Grundgerüst Benachrichtigungen |
| 5 | Einkaufsspeicherung | MaterialStore deduct logic bereits da, UI-Flow fehlt |
| 6 | Kommentare | UI-Platzhalter existieren, Datenmodell fehlt |
| 7 | Sicherheit & Recovery | Existing Code vorhanden, UI-Polierung |

**Empfohlener Einstieg**: Phase 1 (ohne echte Sync funktionieren auch die übrigen Features nur lokal). Danach nacheinander Phase 2 bis 7, jeweils "Done-Definition" prüfen, bevor weitergemacht wird.

---

## Ausführungshinweise für Claude Code

1. **Immer `pub get` nach `pubspec.yaml`-Änderungen ausführen** (neue Packages: `supabase`, `flutter_native_sessions`, `local_notification` etc.)
2. **Für Tests beide Plattformen nutzen**: `flutter run -d macos` und `flutter run -d <android-emulator-id>`
3. **Nach jeder Phase die "Done-Definition" überprüfen** – erst wenn sie erfüllt ist, zur nächsten Phase übergehen
4. **Recovery-Key sorgfältig behandeln**: NIE echte Schlüssel in Protokollen oder Fehlermeldungen ausschütten
5. **Supabase RLS (Row Level Security)** richtig konfigurieren, damit nur berechtigte User auf ihre Daten zugreifen können

Der vollständige Plan liegt als Markdown-Datei `IMPLEMENTIERUNGSPLAN.md` im App-Ordner. Claude Code kann nun phasenweise arbeiten – beginnend mit Phase 1.
