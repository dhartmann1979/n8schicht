# Änderungen

## 0.2.0 – 2026-12-24

Erste Version mit Release auf GitHub. Alles aus 0.1.0 (siehe unten) ist enthalten: Katalog, Stiftverwaltung, Firmware, eigene Alben, Berechtigungscheck.

**Angetippte Bücher laden sich selbst**

* Tippst du mit dem Stift ein Buch an, dessen Audiodatei fehlt, lädt die App es beim nächsten Anstecken automatisch auf den Stift
* Grundlage ist der Merkzettel `system/download.log`, den Stifte der dritten und vierten Generation führen; Erledigtes wird davon gestrichen
* Unbekannte Produktnummern zeigt *Mein Stift* an; abschaltbar in den Einstellungen

**Zusammenfassung nach dem Übertragen**

* Neue und aktualisierte Titel, Datenmenge, Dauer und freier Platz auf einen Blick
* Fehler stehen mit Grund ganz oben, *Noch einmal* wiederholt nur diese; *Auswerfen* direkt von dort

**Reinhören**

* Spielt sofort einen zufälligen, größeren Ton statt einer langen Liste
* Lädt nur diesen Ausschnitt: meist 50 bis 500 kB statt der ganzen Datei mit 5 bis 80 MB
* Am Stift liest es direkt aus der Datei, ohne sie vorher zu kopieren; die vollständige Liste gibt es weiter unter *Alle Töne*

**Zwischenspeicher in SQLite**

* Katalog, Vorschaubilder, Beschreibungen, Tontabellen und Hörproben liegen in einer verschlüsselten Datenbank
* Alle Vorschaubilder werden im Hintergrund geholt, der Katalog funktioniert danach vollständig offline
* Größe und *Leeren* in den Einstellungen; eine beschädigte Datenbank legt die App selbst neu an

**Noch nicht erprobt:** Getestet wurde an einem nachgestellten Stift unter Linux. Das Format des Merkzettels stammt aus der Firmware 6GE027 und 7GE026.

## 0.1.0 – 2026-12-24

Erste Veröffentlichung für Android (Handy und Tablet), Linux und macOS im Tafkardarso-Design.

**Katalog**

* 285 Titel mit Vorschaubildern, nach Rubriken geordnet, mit Suche nach Titel und Artikelnummer
* Antippen öffnet ein Popup mit Kurzbeschreibung, Größe, Stand und Reinhören
* Einzelne, mehrere oder alle Titel auswählen; die Aktionsleiste zeigt den verbleibenden Platz
* Adressen, Versionen und Größen kommen live aus der Liste von Ravensburger; ohne Internet gilt der letzte Stand

**Mein Stift**

* Speicherplatz, Seriennummer, Firmware, Sprache und Prozessor auf einen Blick
* Inhalte aktualisieren, sichern, löschen, anhören und eigene GME-Dateien aufspielen
* Firmware-Update für passende Stifte (6GE und 7GE, deutsch) mit Prüfung von Größe, Prüfsumme und Version vor und nach dem Kopieren

**Selbst machen**

* Eigene Alben aus MP3, OGG, FLAC und WAV, dazu ein druckfertiger Steuerbogen als PDF

**Rundherum**

* Autoupdate über GitHub mit Prüfsumme
* Berechtigungscheck mit Reparatur, in der App und im Linux-Installer
* Eigene Ansichten für Handy, Tablet hochkant, Tablet quer und Rechner
* Signierung für Android, macOS und Linux vorbereitet, dazu ein Einrichtungsassistent
* Handbuch und Kurzanleitung als Webseite und PDF, vollständiges Icon-Set, Logos und Banner
* Release per Knopfdruck auf GitHub, auch ohne hinterlegte Signierschlüssel

**Noch nicht erprobt:** Getestet wurde an einem nachgestellten Stift unter Linux. Rückmeldungen mit echtem Stift und von Android-Geräten sind willkommen.
