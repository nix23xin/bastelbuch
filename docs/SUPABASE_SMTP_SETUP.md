# Custom SMTP in Supabase einrichten (2-Mails/Stunde-Limit entfernen)

Supabase erlaubt beim eingebauten Test-Mailer nur **2 E-Mails pro Stunde**. Für echte Endnutzer (und reine 6-stellige Login-Codes) hinterlegst du einmalig einen kostenlosen SMTP-Dienst:

## Option A: Resend (empfohlen, 3.000 Mails/Monat gratis)
1. Konto bei https://resend.com anlegen → API Key erstellen.
2. Im **Supabase Dashboard** öffnen: **Project Settings → Authentication → SMTP Settings**.
3. **Enable Custom SMTP** aktivieren:
   - **Host:** `smtp.resend.com`
   - **Port:** `465`
   - **Username:** `resend`
   - **Password:** dein Resend API-Key (`re_...`)
   - **Sender email:** z. B. `onboarding@resend.dev` (oder deine verifizierte Domain)
   - **Sender name:** `Bastelbuch`
4. Speichern.
5. Danach unter **Authentication → Email Templates → Magic Link** den Body mit `{{ .Token }}` anpassen, damit 6-stellige Zahlencodes statt Links gesendet werden.

## Option B: Gmail App-Passwort
- **Host:** `smtp.gmail.com` · **Port:** `465`
- **Username:** deine Gmail-Adresse
- **Password:** 16-stelliges Google App-Passwort (2FA aktiv)
