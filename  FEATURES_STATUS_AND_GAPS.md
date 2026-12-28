# Bastelprojekt-App: Implementierter Status und offene Punkte

Stand: 21.12.2026 – Analyse des Flutter-Prototyps im Ordner `bastelprojekt_app`.

## ⏦ Bereits implementiert (Code vorhanden & UI funktional)

### Projekt- & Materialverwaltung
- **Projekte** mit Titel, optionalem Fortschritt, Fotos, Notizen, Kosten, Zeitaufwand.
- **Status** pro Projekt: Geplant, In Arbeit, Pausiert, Abgeschlossen. Automatischer Statuswechsel im Kreis.
- **Arbeitsschritte** pro Projekt mit ✅ Fertig- / ⭐ Nicht-Status und Anzeige als Prozentzahl.
- **Materialvorrat** mit Mengen, Einheiten, optionalem Aufbewahrungsort, Farbe, Größe, Marke und Foto.
- **Materialzuordnung** zu Projekten mit Mengen und Anzeige von frei / reserviert / fehlend.
- **Einkaufsliste** aus Fehlmengen über alle Projekte hinweg (addiert gleiche Artikel).
- **Projektvorlagen** mit wiederverwendbaren Arbeitsschritten und typischen Materialien/Mengen.
- **Kategorien und Tags** für Projekte (Holz, Nähen, Werkstatt, Elektronik, Allgemein).
- **Such- und Filterfunktion** nach Status, Kategorie und Tag.

### Benutzeroberfläche
- **Anpassbares Menü** (NavigationRail auf Mac/größer, NavigationBar auf Android/Kleines).
- **Übersichtsseite** mit anordnungs- und ausblendbaren Karten, Schnellaktionen (Projekt anlegen, Material hinzufügen).
- **Projektlisten** mit Karten, die fortgeschrittenen Status, Kategorie-Tag und Fortschrittsbalken zeigen.
- **Materialverwaltung** mit Liste, Kategorie-Filter, Fotos per ImagePicker, Bearbeiten/Löschen.
- **Einkaufsliste** mit Checkbox-Listen-Elementen (Hinweis: Im Prototyp nicht speicherbar).
- **Einstellungsseite** mit Themen-Wechsel (Hell/Dunkel/System), Sprach-Auswahl (Deutsch/English), Benachrichtigungen ein/aus, Cloud-Sync ein/aus, Wiederherstellungsschlüssel-Eingabe.
- **Projektbearbeitungs-Dialoge** (Erstellen, Material zuweisen, Material bearbeiten/ löschen, Schritte umschalten).
- **Responsive Layout** für schmale Android-Bildschirme und breite Mac-Fenster (NavigationRail + Detailbereich nebeneinander).

### Lokaler Datenhaltung
- **SharedPreferences** als lokale Speicher-Engine.
- **AES-Verschlüsselung** (Package `encrypt`) mit optionalem Wiederherstellungsschlüssel. Wird bei Schlüssel-Einstellung Daten vor Schreiben verschlüsselt und beim Lesen wieder entschlüsselt.
- **Autosave** alle 30 Sekunden bei veränderten Projekten/Materialien.
- **Datenmodelle**: `CraftProject`, `CraftMaterial`, `ProjectTemplate`, `ProjectStep`, `ProjectMaterialUsage`, `ShoppingItem`.

## ⨉ Offene Punkte / fehlt komplett (gegenüber Anforderungen)

### Sicherheit & Verschlüsselung (Kernlücke)
- **Ende-zu-Ende-Verschlüsselung gegen Cloud-Speicher** ist nur teilweise da: Der Code nutzt `encrypt` lokal mit AES und einem vom Nutzer vergebenen Recovery-Key. Aber:
  - Es gibt **keinen Cloud-Anbieter**, der verschlüsselte Daten speichert. `useCloudSync` ist ein Flag, aber die Sync-Logik ist ein `// TODO` und bleibt lokal.
  - Es gibt **keinen sicheren Schlüssel-Austausch** für Freigaben. Der Recovery-Key sichert nur vor Verlust des Zugangs auf demselben Gerät.
  - Es gibt **keine plattformübergreifende Schlüsselverwaltung** (Keychain auf iOS/macOS, Android Keystore).
- **Wiederherstellungsschlüssel** wird lokal in `shared_preferences` gespeichert – bei Gerätewechseln geht der Schlüssel verloren und die Daten sind unlesbar.

### Synchronisation zwischen Geräten
- **Keine echte Synchronisation** zwischen Android und Mac. Das `useCloudSync`-Flag existiert, aber die Cloud-Anbindung (Supabase) ist nicht implementiert. Änderungen auf dem einen Gerät erscheinen auf dem anderen nicht.
- **Offline- Konfliktlösung** gibt es nicht: Es gibt keine Strategie für das Zusammenführen von Änderungen, die beide Geräte offline getätigt haben.

### Teilen & Freigabe
- **Einladungs-Link / E-Mail-Anmeldung** ist im UI-Entwurf (SettingsPage zeigt einen Link an), aber es fehlt die echte Authentifizierungs-Logik.
- **Getrennte Rechte** (Projekt ansehen, bearbeiten, kommentieren; Vorrat separat) sind im Code-Design enthalten, aber nicht funktionsfähig.
- **Freigabe widerrufen** ist nicht implementiert.
- **Kommentare** an Projekten und Schritten sind im UI-Design vorgesehen (z.B. `_ProjectCard` hat IconButton für Kommentare?), aber die Datenmodelle und Logik fehlen.

### Erinnerungen & Benachrichtigungen
- **Benachrichtigungen ein/aus** Schalter in den Settings vorhanden und verbindet sich mit `widget.store.setNotificationsEnabled`.
- **Konkrete Auslöser** (Schritt fällig, Material fehlt, Projekt fertig) sind **nicht implementiert**. Es bleibt beim generischen Schalter.
- Es fehlt die Integration in das System von Android / macOS für echte Push-Benachrichtigungen.

### Materialverwaltung Details
- **Automatische Abbuchung** beim Projektabschluss ist im `_deductProjectMaterials` implementiert und aufgerufen bei Statuswechsel auf "Abgeschlossen".
- **Manuelle Anpassung** nach Einkauf ist im UI-Entwurf (Einkaufsliste mit Anpassung vor dem Einbuchen) da, aber die Logik, den Vorrat nachBestätigung tatsächlich zu erhöhen, fehlt – der SnackBar sagt "Einkäufe sind im Prototyp noch nicht speicherbar".
- **Eigene Einheiten** werden unterstützt (Text-Field in Material-Editor), aber eine Validierungs-Liste (Stück, Gramm, Liter etc.) fehlt weitgehend.
- **Foto an Material** ist über `ImagePicker` im UI da, aber die Fotos werden nur als Dateipfad gespeichert, nicht verschlüsselt oder in die Cloud gesync.

### Vorlagen
- **Projekt aus Vorlage erstellen** ist im UI (TemplatePage mit "Aus Vorlage erstellen"-Button) und im Code (`_createProjectFromTemplate`) vorhanden – aber es werden nur Grunddaten (Name, Kategorie, Schritte, Materialien) übertragen, keine echten Projekt-Details wie Kosten oder Zeitaufwand.

### Weitere kleinere Lücken
- **Datenexport / -import** (Backup) jenseits der lokalen `shared_preferences` Sicherung fehlt.
- **Passwort-Authentifizierung** neben dem Recovery-Key fehlt.
- **Test-Daten bereinigen** – es sind keine echten Projektdaten enthalten, aber die Speichermodi sind für Produktion nicht geprüft.

## ✅ Priorisierte nächste Entwicklungsschritte (MVP-fähig)

1. **Echte Synchronisation nachrüfen**: Supabase (oder alternativer Backend-Dienst) anbinden, echte E2E-verschlüsselte Datenreplikation zwischen Android und Mac ermöglichen. Der `useCloudSync`-Schalter sollte dann wirklich funktionieren.
2. **Freigabe & Berechtigungen**: Authentifizierung via E-Mail-Link einbauen, getrennte Rechte (Ansehen/Bearbeiten/ Kommentieren) für Projekt und Materialvorrat implementieren. Testen: eingeladene Personen können Projekte sehen/bearbeiten, ohne eigenes Konto bei Anbieter X.
3. **Offline- und Konfliktstrategie**: Änderungsprotokoll führen, echte Konflikte bei Wiederverbindung erkennen und zur Entscheidung stellen (letzte Schreiberin/letzter Schreiber gewinnen vs. beide Versionen behalten).
4. **Erinnerungen konkretisieren**: Auslöser für Benachrichtigungen definieren (Schritt fällig in X Tagen, Material liegt unter Minimum, Projekt überfällig). System-Push-Benachrichten auf Android / macOS einbinden.
5. **Einkauf wirklich speichern**: Die Logik hinter "Einkauf bestätigen & Vorrat erhöhen" funktionsfähig machen (shared_preferences aktualisieren).
6. **Wiederherstellungsschlüssel abseits des Geräts**: UI verbessern, Schlüssel-Eingabe validieren, und Dokumentation schreiben, was passiert, wenn Schlüssel verloren geht.
7. **Kommentare implementieren**: Datenmodelle für Kommentare an Projekten und Schritten hinzufügen, UI-Elemente bauen.

## Quellen & Referenzen im Code

- `lib/project_store.dart` – lokale Verschlüsselung, Speichermodelle, Sync-Flag, Recovery-Key-Verwaltung.
- `lib/main.dart` – UI-Implementierung, Store-Integration, Settings-Seite.
- `pubspec.yaml` – Dependencies: `flutter`, `shared_preferences`, `encrypt`, `image_picker`.
- UI-Design: Material Design 3, angepasste ColorScheme (_ink, _blue, _blueWash, _canvas, _line, _thread, _muted).
