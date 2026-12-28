# Lokaler Projekt-MVP – Kurzdesign

**Ziel:** Die macOS-App wird vom statischen UI-Prototyp zu einer lokal nutzbaren Projektliste: Projekte können angelegt, bearbeitet und gelöscht werden; Status und Arbeitsschritte lassen sich verwalten und Fortschritt ist sichtbar.

**Nutzung:** Zunächst Einzelperson, offline auf dem Mac. Projektdaten bleiben lokal in den App-Einstellungen und werden nicht synchronisiert.

**Ansatz:** Bestehende Flutter-Oberfläche behalten und die hartcodierten Beispielprojekte durch ein kleines Modell und einen lokalen Store ersetzen. `shared_preferences` speichert eine JSON-Liste unter einem versionierten Schlüssel; SQLite wäre für diesen kleinen Datensatz unnötig, reiner Arbeitsspeicher würde Neustarts nicht überleben.

**Datenschutz:** Kein App-eigenes Verschlüsseln und kein Cloud-Sync in diesem MVP. Der App-Speicher fällt unter die Geräteschutzmechanismen; bis eine passende Verschlüsselung ergänzt ist, keine Geheimnisse oder besonders sensiblen Inhalte eintragen.

**Nicht enthalten:** Vorrat, Vorlagen, Kosten, Teilen, Anmeldung, Synchronisierung, Backups, Erinnerungen und individuelle Menüs.

**Abnahme:** CRUD, Status und erledigte Schritte funktionieren; Daten bleiben nach Neustart erhalten; leere Projektnamen werden abgewiesen; `flutter test` und `flutter analyze` laufen mit höchstens bereits bekannten Flutter-Material-Deprecation-Hinweisen.
