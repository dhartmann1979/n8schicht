# Signierung

Aufbau wie bei VerzeichnisOpus: Gebaut wird auf dem jeweils nötigen System, **signiert wird nur unter Linux**. Ohne Geheimnisse läuft der Release trotzdem durch und sagt im Protokoll, was fehlt.

| System | Werkzeug | Ohne Geheimnis |
|---|---|---|
| Android | apksigner | APK heißt `…-android-testsignatur.apk`, kein Autoupdate |
| macOS | rcodesign: Signatur, Notarisierung, Stapling | ad hoc signiert, macOS warnt beim Öffnen |
| Linux, `SHA256SUMS` | GPG | nur Prüfsummen |

**Was heißt Testsignatur?** Die APK lässt sich installieren, trägt aber bei jedem Release eine andere Signatur. Android nimmt deshalb kein Update darüber an: Vor dem Wechsel auf eine andere Fassung muss die App deinstalliert werden, eigene Alben vorher vom Stift sichern. Das Autoupdate bietet Testfassungen nicht an. Mit hinterlegtem Schlüssel entfällt das alles.

## Einrichten

```bash
cd ttalternativ
tools/signierung/werkzeuge.sh     # einmalig: Werkzeuge prüfen
gh auth login                     # einmalig: bei GitHub anmelden
tools/signierung/einrichten.sh    # Assistent
```

Schlüssel und Passwörter liegen in `~/TTAlternativ-Signierung`, nie im Repository.

1. **Android:** vorhandenen Schlüssel übernehmen (siehe unten), nur ohne vorhandenen Schlüssel einen neuen erzeugen.
2. **GPG:** Menüpunkt 2, kostenlos und sofort fertig.
3. **macOS:** Menüpunkt 4, braucht das Apple Developer Program. Der Assistent erzeugt die Zertifikatsanfrage, liest `.cer` und `.p8` ein und sagt, wo du klicken musst.
4. **Prüfen:** Menüpunkt 5.
5. **Hochladen:** Menüpunkt 7 legt die Secrets im Repository an.
6. **Sichern:** Menüpunkt 8, verschlüsselt, auf Wunsch zusätzlich in Google Drive oder OneDrive.

### Android-Schlüssel der Version 0.1.0

Version 0.1.0 trägt bereits den endgültigen Schlüssel. Er muss für alle weiteren Versionen derselbe bleiben. Die Datei `TTAlternativ-Signierung.zip` aus dem Projekt-Chat ins persönliche Verzeichnis entpacken, dann Menüpunkte 5, 7 und 8.

SHA-256 des Zertifikats:

```
8E:24:93:F4:3B:76:29:42:41:94:19:84:8B:A0:DF:52:6D:D1:C0:F5:EA:DF:EB:50:97:C5:EC:94:33:1C:2D:14
```

## Geheimnisse im Repository

`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` ·
`APPLE_CERT_P12_BASE64`, `APPLE_CERT_PASSWORD`, `APPLE_API_ISSUER`, `APPLE_API_KEY_ID`, `APPLE_API_PRIVATE_KEY` ·
`GPG_PRIVATE_KEY`, `GPG_PASSPHRASE`

Unter *Actions › TTAlternativ Signierung pruefen* lässt sich jederzeit testen, ob sie gültig sind.
