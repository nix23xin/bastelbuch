# Datenschutzerklärung / Privacy Policy — Bastelbuch

Stand / Effective Date: 2026-12-29  
Verantwortlich / Controller: nix23xin (<https://github.com/nix23xin/bastelbuch>)

---

## Deutsch

### 1. Grundsatz (Local-First)
Bastelbuch speichert deine Projekte, Materialien, Notizen, Vorlagen und Einstellungen standardmäßig **lokal auf deinem Gerät**. Es gibt keine Werbung, kein Tracking und keine Weitergabe von Daten an Dritte.

### 2. Optionale Cloud-Synchronisation (Supabase)
Wenn du dich freiwillig in den Einstellungen mit deiner E-Mail-Adresse (OTP-Code) anmeldest, werden:
- **E-Mail-Adresse & Nutzer-ID** zur Authentifizierung über Supabase Auth verarbeitet.
- **Projekt- & Materialdaten sowie Fotos** vor dem Upload **clientseitig auf deinem Gerät** mit deinem persönlichen Wiederherstellungsschlüssel (PBKDF2-HMAC-SHA256 + AES-256) verschlüsselt, bevor sie in Supabase Postgres bzw. im privaten Storage-Bucket `bastelbuch-photos` gespeichert werden. Der Betreiber hat keinen Zugriff auf deinen Schlüssel oder Klartextdaten.

### 3. Berechtigungen
- **Kamera / Fotomediathek**: Nur zur Auswahl oder Aufnahme von Projekt- und Materialfotos.
- **Benachrichtigungen**: Nur für optionale Erinnerungen an fällige Arbeitsschritte (lokale Benachrichtigungen).
- **Netzwerk / Internet**: Nur für optionale Cloud-Synchronisation und den optionalen GitHub-Projektimport.

### 4. Kontolöschung & Datenlöschung
Du kannst in der App unter **Einstellungen → Konto & Daten löschen** jederzeit alle lokalen Daten sowie dein Cloud-Konto samt aller gespeicherten Tabellenzeilen und verschlüsselten Storage-Fotos vollständig und unwiderruflich löschen.

---

## English

### 1. Local-First Principle
By default, Bastelbuch stores your projects, materials, notes, templates, and preferences **locally on your device**. There are no ads, no analytics trackers, and no third-party data sharing.

### 2. Optional Cloud Sync (Supabase)
If you choose to sign in via email OTP in Settings:
- Your **email address and user ID** are processed by Supabase Auth for authentication.
- **Project/material data and photos** are **encrypted client-side on your device** using your personal recovery key (PBKDF2-HMAC-SHA256 + AES-256) before being uploaded to Supabase Postgres or the private `bastelbuch-photos` Storage bucket.

### 3. Permissions
- **Camera / Photo Library**: Used solely to attach project and material photos.
- **Notifications**: Used solely for optional local step reminders.
- **Network / Internet**: Used solely for optional cloud sync and optional GitHub project import.

### 4. Account & Data Deletion
You can permanently delete all local data, your Supabase account, all database rows, and all encrypted storage photos directly inside the app via **Settings → Delete account & data**.
