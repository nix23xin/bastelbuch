# Wiederherstellungsschlüssel — Bastelprojekt-App

## Zweck

Der Wiederherstellungsschlüssel ist das einzige Mittel, um verschlüsselte Projektdaten wiederherzustellen, wenn das Gerät verloren geht, die App neu installiert wird oder der lokale Speicher gelöscht wird.

Die App verschlüsselt alle Projekte, Materialien und Vorlagen client-seitig mit AES-256, abgeleitet aus dem Wiederherstellungsschlüssel. Ohne den Schlüssel sind die verschlüsselten Daten **unwiederbringlich** — es gibt keinen "Passwort vergessen"-Reset und keinen Server-seitigen Zugriff.

## Wichtige Regeln

- **Den Schlüssel niemals teilen.** Wer den Schlüssel hat, kann alle verschlüsselten Daten lesen.
- **Den Schlüssel sicher hinterlegen.** Gedruckt in einem Tresor, in einem Passwort-Manager oder an einem anderen sicheren Ort.
- **Der Schlüssel verlässt nie das Gerät.** Er wird nicht an Supabase oder einen anderen Server gesendet. Die Server speichern nur bereits verschlüsselte Daten-Blobs.
- **Beim Neu generieren** wird der alte Schlüssel ungültig. Daten, die mit dem alten Schlüssel verschlüsselt wurden, können danach nicht mehr entschlüsselt werden.

## In der App

Die Einstellung "Wiederherstellungsschlüssel" befindet sich auf der Einstellungsseite:

1. **Schlüssel erstellen** — Generiert einen neuen Schlüssel und speichert ihn lokal.
2. **Schlüssel anzeigen / verbergen** — Blendet den Klartext ein oder aus (standardmäßig maskiert, nur die letzten vier Stellen sichtbar).
3. **In Zwischenablage kopieren** — Kopiert den Schlüssel, damit er an anderer Stelle eingefügt und gesichert werden kann.
4. **QR-Code anzeigen** — Zeigt den Schlüssel als scannbaren QR-Code, z. B. um ihn mit einem anderen Gerät zu fotografieren oder auszudrucken.
5. **Neu generieren** — Ersetzt den aktuellen Schlüssel durch einen neuen (vorheriger Schlüssel wird ungültig).

## Wiederherstellung

Bei Neuinstallation oder Gerätewechsel:

1. App installieren und starten.
2. In den Einstellungen den bestehenden Wiederherstellungsschlüssel eingeben.
3. Die App entschlüsselt die lokal gespeicherten (oder aus der Cloud heruntergeladenen) Daten mit diesem Schlüssel.

Ohne hinterlegten Schlüssel gibt es keinen Weg, auf die Daten zuzugreifen.

## Cloud-Synchronisation

Wird Cloud-Sync mit Supabase verwendet, bleiben die Daten auf dem Server verschlüsselt gespeichert. Der Wiederherstellungsschlüssel wird nicht übertragen. Beim Abgleich auf einem neuen Gerät muss derselbe Schlüssel eingegeben werden, mit dem die Daten ursprünglich verschlüsselt wurden.
