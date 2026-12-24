# TTAlternativ – Handbuch

TTAlternativ verwaltet die Inhalte eines tiptoi-Stifts auf Android, Linux und macOS. Drei Bereiche genügen dafür: **Katalog**, **Mein Stift** und **Selbst machen**.

> TTAlternativ ist ein inoffizielles, privates Projekt und gehört nicht zu Ravensburger. „tiptoi“ ist eine Marke der Ravensburger AG. Audiodateien, Bilder, Beschreibungen und Firmware lädt die App direkt von deren Servern; nichts davon liegt in diesem Projekt.

Die Bilder zeigen einen Vorführstift. Sie entstanden mit der Linux-Fassung in Handy- und Tabletgröße; unter Android steht statt des Laufwerks „Freigabe: Erteilt“.

## 1. Installieren

| System | Datei | So geht es |
|---|---|---|
| Android 7 und neuer | `TTAlternativ-…-android-universal.apk` | Datei öffnen, Installation erlauben |
| Debian, Ubuntu, Mint | `ttalternativ_…_amd64.deb` | `sudo apt install ./ttalternativ_…_amd64.deb` |
| Fedora, openSUSE | `ttalternativ-…x86_64.rpm` | `sudo dnf install ./ttalternativ-…rpm` |
| Jedes Linux | `TTAlternativ-…x86_64.AppImage` | ausführbar machen, starten |
| Jedes Linux | `ttalternativ-install.sh` | wählt selbst das passende Paket |
| macOS | `TTAlternativ-…-macos.dmg` | in „Programme“ ziehen |

Alle Dateien liegen auf der [Release-Seite](https://github.com/dhartmann1979/n8schicht/releases) unter „TTAlternativ“.

**macOS ohne Notarisierung:** Solange kein Apple-Zertifikat hinterlegt ist, meldet macOS einen unbekannten Entwickler. Dann unter *Systemeinstellungen › Datenschutz & Sicherheit* auf *Dennoch öffnen* klicken.

## 2. Den Stift verbinden

![Kein Stift verbunden](bilder/ohne-stift.png)

**Am Handy oder Tablet**

1. Stift mit Kabel und USB-Adapter (OTG) anstecken und einschalten.
2. Unter **Mein Stift** auf **Stift freigeben** tippen.
3. Im Dateifenster das Menü öffnen, das Laufwerk „tiptoi“ wählen und **Diesen Ordner verwenden** antippen.

Die App merkt sich die Freigabe. Ab dann erscheint der Stift nach dem Anstecken von selbst.

**Am Rechner** erkennt die App den Stift nach wenigen Sekunden. Klappt das nicht, wählst du seinen Ordner selbst.

Ein grüner Punkt am Reiter **Mein Stift** heißt verbunden. Ein orangefarbener Punkt heißt: Es gibt neue Fassungen für Inhalte auf dem Stift.

## 3. Katalog

![Katalog am Handy](bilder/katalog.png)

Der Katalog ist nach Rubriken geordnet. Am Handy wischst du jede Reihe zur Seite; **Alle** daneben zeigt die ganze Rubrik. Die Suche findet Titel, Themen und Artikelnummern.

- **Bild antippen:** Beschreibung und Einzelheiten
- **Häkchen antippen:** auswählen
- **Alle auswählen:** nimmt alles, was gerade angezeigt wird
- **Trichter:** nur zeigen, was fehlt, was drauf ist oder was eine neue Fassung hat

Jede Karte sagt, was los ist: Dateigröße, *Auf dem Stift*, *Neue Fassung* oder *Unvollständig*, wenn ein Titel mehrere Dateien hat und eine davon fehlt.

### Einzelheiten

![Einzelheiten zu einem Titel](bilder/einzelheiten.png)

Die Kurzbeschreibung kommt von der Produktseite des Herstellers. Für eingestellte Titel gibt es dort meist keine mehr. **Reinhören** spielt einen zufälligen, größeren Ton aus dem Titel, auch ohne Stift. Geladen wird nur dieser eine Ausschnitt, nicht die ganze Datei. Noch einmal tippen stoppt, ein weiteres Mal spielt einen anderen.

## 4. Inhalte aufspielen

![Drei Titel ausgewählt](bilder/auswahl.png)

Sobald etwas ausgewählt ist, erscheint unten die Aktionsleiste mit Größe und verbleibendem Platz. Reicht der Platz nicht, steht dort, wie viel fehlt, und der Knopf bleibt gesperrt.

![Übertragung läuft](bilder/uebertragung.png)

Beim Übertragen prüft die App jede Datei auf Vollständigkeit und richtiges Produkt. Erst wenn die neue Datei ganz auf dem Stift liegt, ersetzt sie eine ältere. Das Listensymbol zeigt jeden Titel einzeln, das Stoppsymbol bricht ab. Unter Android bleibt der Bildschirm so lange an; lass die App dabei geöffnet.

### Zusammenfassung

![Zusammenfassung nach dem Übertragen](bilder/bericht.png)

Am Ende steht kurz da, was neu oder aktualisiert ist, wie viel übertragen wurde und wie viel Platz bleibt. Ging etwas schief, stehen Titel und Grund ganz oben und **Noch einmal** versucht nur diese.

### Neue Bücher einfach antippen

Du hast ein neues Buch? Tippe mit dem Stift auf das Anmeldezeichen und warte die Ansage ab, dass die Audiodatei fehlt. Steckst du den Stift danach an, lädt die App das Buch von selbst und zeigt in der Zusammenfassung „mit dem Stift angetippt“.

Das geht mit Stiften der dritten und vierten Generation, die sich fehlende Bücher merken. Steht eine Produktnummer nicht im Katalog, siehst du sie unter **Mein Stift**. Abschalten lässt sich das in den Einstellungen; dann erscheint dort stattdessen ein Knopf **Laden**.

## 5. Mein Stift

![Stift und seine Inhalte](bilder/stift.png)

Oben stehen Speicherplatz, Seriennummer, Firmware, Sprache und Prozessor. Darunter folgen die Inhalte.

- **Titel aktualisieren:** erscheint, wenn es neue Fassungen gibt, und lädt alle auf einmal
- **Kopfhörer:** einen zufälligen, größeren Ton vom Stift abspielen
- **Pfeil nach oben:** nur diesen einen Titel erneuern
- **⋯:** alle auswählen, alles sichern oder vorhandene GME-Dateien aufspielen

![Sichern und löschen](bilder/verwalten.png)

Mit dem Häkchen wählst du Dateien zum **Sichern** oder **Löschen**. Titel aus dem Katalog lassen sich jederzeit neu laden, eigene Alben nur aus einer Sicherung.

### Alle Töne ansehen und speichern

![Alle Töne einer Datei](bilder/reinhoeren.png)

Wähle genau eine Datei aus und tippe auf **Alle Töne**. Jeder Ton lässt sich einzeln abspielen und für den eigenen Gebrauch speichern.

## 6. Firmware

![Firmware aktualisieren](bilder/firmware.png)

Die App bietet Firmware nur an, wenn alles eindeutig passt:

- gleiche Stiftgeneration (derzeit Firmware 6GE… und 7GE…)
- deutsche Firmware
- höhere Versionsnummer als installiert

Vor dem Kopieren prüft sie Größe, Prüfsumme und die Version in der Datei. Danach liest sie die Kopie vom Stift zurück und prüft noch einmal. Bei jedem anderen Stift erscheint „Keine passende Firmware bekannt“; nimm dann den Manager von Ravensburger.

**So geht es weiter:** auswerfen, Kabel abziehen, Stift einschalten. Er spielt die Firmware selbst ein.

> Volle Batterien oder voller Akku sind Pflicht. Geht der Stift beim Einspielen aus, kann er dauerhaft kaputtgehen. Du machst das auf eigene Gefahr.

## 7. Selbst machen

![Eigenes Album](bilder/album.png)

Aus MP3, OGG, FLAC oder WAV wird ein Album für den Stift.

1. Namen vergeben und Musik auswählen.
2. Titel umbenennen, mit den Punkten links verschieben oder entfernen.
3. **Auf den Stift** tippen. Die App wandelt die Musik um und kopiert das Album.
4. **Bogen als PDF** speichern und drucken.

![Steuerbogen](bilder/bogen.png)

Auf dem Bogen tippst du zuerst **Anmelden** an, danach einen Titel, **Alles abspielen**, **Zurück**, **Weiter** oder **Stopp**.

**Damit der Stift den Druck erkennt:** Laserdrucker, 1200 dpi, nur Schwarz, 100 % ohne „An Seite anpassen“, mattes Papier. Nicht jeder Drucker trifft die feinen Punkte; probiere im Zweifel einen anderen.

Album und Bogen gehören zusammen. Änderst du Reihenfolge oder Anzahl, brauchst du einen neuen Bogen.

Eigene Alben sind nur für Musik gedacht, die du dafür nutzen darfst.

## 8. Einstellungen, Updates und Berechtigungen

![Einstellungen](bilder/einstellungen.png)

**Autoupdate über GitHub:** Die App prüft beim Start und stündlich, ob es ein neues Release gibt, lädt es und vergleicht die Prüfsumme. Installiert wird erst, wenn du zustimmst. Unter Android zeigt das System die Installation an, Linux tauscht das Paket aus und startet neu, macOS öffnet das DMG.

**Zwischenspeicher:** Katalog, Vorschaubilder, Beschreibungen und Hörproben liegen in einer verschlüsselten SQLite-Datenbank auf deinem Gerät. So öffnet der Katalog sofort und funktioniert auch ohne Internet. Die Bilder holt die App nach dem ersten Start im Hintergrund (rund 12 MB). Hörproben belegen höchstens 150 MB, danach weichen die ältesten. **Leeren** räumt alles bis auf die Katalogliste weg. Audiodateien fürs Aufspielen kommen immer frisch vom Server und werden nicht aufgehoben.

![Berechtigungen prüfen](bilder/rechte.png)

**Berechtigungen prüfen** testet vier Dinge und bietet bei Bedarf gleich die passende Abhilfe an:

| Prüfung | Abhilfe |
|---|---|
| Stift lesen und beschreiben | Freigabe erneuern (Android), Schreibschutz aufheben (Linux) |
| Eigener Speicher | Besitzer und Rechte des App-Ordners korrigieren |
| App-Updates installieren | Android-Einstellung öffnen, Rechte des Programmordners korrigieren |
| Katalog und GitHub erreichbar | zeigt, welcher Server nicht antwortet |

Unter Linux geht das auch im Terminal: `sh ttalternativ-install.sh --rechte`

## 9. Tablet und Rechner

![Tablet hochkant](bilder/tablet-hoch.png)

![Tablet quer und Rechner](bilder/tablet-quer.png)

Hochkant sitzt links eine schmale Leiste, dazu kommen große Karten. Quer und am Rechner zeigt die Leiste zusätzlich den Stift und seinen freien Platz.

## 10. Wenn etwas nicht klappt

| Problem | Lösung |
|---|---|
| Stift erscheint nicht am Handy | Einschalten, OTG-Adapter prüfen, in den Android-Einstellungen OTG einschalten (manche Hersteller), dann neu freigeben |
| „Hier fehlen die Kenndaten des Stifts“ | Es wurde ein Unterordner oder ein anderes Laufwerk gewählt. Den Hauptordner des Stifts freigeben |
| „Auf dem Stift ist zu wenig Platz“ | Unter **Mein Stift** etwas löschen |
| Buch wird nicht erkannt | Prüfen, ob der Titel *Auf dem Stift* zeigt, danach das Anmeldezeichen antippen |
| Eigener Bogen wird nicht erkannt | Mit 1200 dpi und 100 % drucken, anderen Drucker probieren |
| Android-Update lässt sich nicht installieren | **Berechtigungen prüfen** und die Installation erlauben |
| Angetipptes Buch wird nicht geladen | Anmeldezeichen noch einmal antippen und die Ansage ganz abwarten, dann neu anstecken |
| Katalog lädt nicht | Internet prüfen. Ohne Verbindung zeigt die App den zuletzt geladenen Stand |

## 11. Datenschutz und Impressum

Die App hat kein Konto, keine Werbung und sammelt nichts. Seriennummer und Inhalt des Stifts verlassen dein Gerät nicht. Welche Server sie anspricht, steht unter *Einstellungen › Datenschutz*.

Impressum: Dennis Prohl, info(at)auf-der-nachtschicht.de

**Dank:** Das Dateiformat und die Punktmuster hat das Projekt [tttool](https://github.com/entropia/tip-toi-reveng) entschlüsselt (MIT-Lizenz).
