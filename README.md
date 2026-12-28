# Bastelprojekt-App — UI-Prototyp

Dieses Grundgerüst enthält eine erste Flutter-Oberfläche für die vereinbarte App: Übersicht, Projekte, Vorrat, Einkaufsliste und Einstellungen. Die Navigation ist responsiv für schmale Android-Bildschirme und breite Mac-Fenster.

## Status

Das ist ein **UI-Prototyp mit Beispieldaten**, keine fertige App. Noch nicht implementiert sind Datenspeicherung, Anmeldung, Synchronisierung, Ende-zu-Ende-Verschlüsselung, echte Projektbearbeitung, Freigaben und Backups. Beispielbestände und Projektnamen sind nur Platzhalter.

## Flutter-Projekt vervollständigen

Die Quell-Dateien wurden vorbereitet. Das Flutter-SDK ist in der aktuellen Arbeitsumgebung nicht installiert, deshalb konnten die nativen `android/`- und `macos/`-Runner hier nicht erzeugt und die App nicht kompiliert werden.

Nach Installation von Flutter auf dem Mac im Terminal in diesem Ordner ausführen:

```bash
flutter create --platforms=android,macos .
flutter pub get
flutter run -d macos
```

Für Android zuerst Emulator starten oder ein Telefon mit USB-Debugging verbinden, dann:

```bash
flutter devices
flutter run -d <geraete-id>
```

Falls Flutter beim Erzeugen eine vorhandene Datei ersetzen möchte, nicht pauschal überschreiben; `lib/main.dart` enthält den vorbereiteten Prototyp.

## Nächster Entwicklungsschritt

Zuerst Flutter auf den Zielplattformen kompilieren und die Oberfläche testen. Danach folgt ein separater technischer Machbarkeitstest für E2E-Verschlüsselung, sichere Einladungen und Offline-Synchronisierung. Bis dieser Test bestanden ist, dürfen keine echten privaten Daten in den Prototyp eingegeben werden.
