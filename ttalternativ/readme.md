<p align="center"><img src="marke/banner.png" alt="TTAlternativ von Tafkardarso"></p>

# TTAlternativ

Inhalte und tiptoi-Stift bequem verwalten, auf **Android**, **Linux** und **macOS**.

[**Herunterladen**](https://github.com/dhartmann1979/n8schicht/releases) · [Kurzanleitung](docs/Anleitung.md) ([PDF](docs/Anleitung.pdf)) · [Handbuch](docs/Handbuch.md) ([PDF](docs/Handbuch.pdf)) · [Änderungen](CHANGELOG.md)

<p align="center">
<img src="docs/bilder/katalog.png" width="23%" alt="Katalog"> <img src="docs/bilder/einzelheiten.png" width="23%" alt="Beschreibung"> <img src="docs/bilder/stift.png" width="23%" alt="Mein Stift"> <img src="docs/bilder/album.png" width="23%" alt="Eigenes Album">
</p>

- **Katalog** mit Vorschaubildern, Beschreibung und Reinhören; einzeln oder alles auf einmal auswählen
- **Neues Buch?** Mit dem Stift antippen, anstecken, fertig: Die App lädt es von selbst
- **Mein Stift** mit Platz, Kenndaten, Aktualisieren, Sichern, Löschen und Firmware
- **Selbst machen**: aus eigener Musik wird ein Album mit druckbarem Steuerbogen
- **Autoupdate** über GitHub und **Berechtigungscheck** mit Reparatur, Zwischenspeicher in verschlüsseltem **SQLite**

![Tablet und Rechner](docs/bilder/tablet-quer.png)

## Aufbau

| Ordner | Inhalt |
|---|---|
| `app/` | Flutter-App: `kern` (GME, Punktmuster, Ton), `dienste` (Stift, Katalog, Firmware, Update, Rechte), `ui` |
| `marke/` | [Icon-Set, Logos und Banner](marke/README.md) |
| `docs/` | Handbuch, Anleitung, [Signierung](docs/SIGNIERUNG.md) |
| `packaging/` | Linux-Pakete, Installer, Signier-Skripte für den Release |
| `tools/` | Katalog, Marke und PDFs neu erzeugen, Signier-Assistent |

## Selbst bauen

```bash
cd app
flutter pub get && flutter test
flutter build apk --release      # oder: linux, macos
```

Ein Release startest du unter [*Actions › TTAlternativ Release*](https://github.com/dhartmann1979/n8schicht/actions/workflows/ttalternativ-release.yml) mit **Run workflow**, auch ohne Signierschlüssel, oder mit einem Tag: `git tag ttalternativ-v0.2.0 && git push origin ttalternativ-v0.2.0`. Vorher Version in `app/pubspec.yaml` und Abschnitt im `CHANGELOG.md` ergänzen.

## Rechtliches

Inoffizielles, privates Projekt ohne Verbindung zu Ravensburger. „tiptoi“ ist eine Marke der Ravensburger AG; Produktbilder in den Bildschirmfotos gehören dem Verlag. Dieses Repository enthält keine Audiodateien und keine Firmware. Lizenz: GPL-3.0 (siehe Hauptordner). Format und Punktmuster nach [tttool](https://github.com/entropia/tip-toi-reveng) (MIT), Schriften Exo 2 und IBM Plex Sans (OFL), Datenbank SQLite3 Multiple Ciphers (MIT). [Impressum](../IMPRESSUM.md)
