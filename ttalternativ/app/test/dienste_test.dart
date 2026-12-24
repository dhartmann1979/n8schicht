import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ttalternativ/dienste/beschreibung.dart';
import 'package:ttalternativ/dienste/firmware.dart';
import 'package:ttalternativ/dienste/katalog.dart';
import 'package:ttalternativ/dienste/netz.dart';
import 'package:ttalternativ/dienste/stift.dart';
import 'package:ttalternativ/dienste/update.dart';
import 'package:ttalternativ/dienste/zentrale.dart';
import 'package:ttalternativ/kern/gme.dart';

StiftInfo stift(String fw, {String sprache = 'GERMAN'}) => StiftInfo(firmware: fw, sprache: sprache);

void main() {
  group('Stift', () {
    test('Kenndaten aus .tiptoi.log', () {
      List<int> z(String s) => [...ascii.encode(s), ...List.filled(10 - s.length, 0), ...List.filled(6, 0xff)];
      final i = StiftInfo.lesen(Uint8List.fromList([...z('AB123456'), ...z('N0038'), ...z('GERMAN'), ...z('3202N')]), 100, 40);
      expect((i.seriennummer, i.firmware, i.sprache, i.prozessor, i.belegt), ('AB123456', 'N0038', 'GERMAN', '3202N', 60));
      expect(StiftInfo.lesen(Uint8List(0), 0, 0).firmware, '');
      expect(StiftInfo.lesen(Uint8List.fromList([65, 66]), 0, 0).seriennummer, 'AB');
    });

    test('Dateinamen bleiben im Stiftordner', () {
      expect(sichererName('Bilderlexikon Tiere.gme'), 'Bilderlexikon Tiere.gme');
      for (final n in ['', '../x.gme', 'a/b.gme', r'a\b.gme', '.tiptoi.log', 'x:y']) {
        expect(() => sichererName(n), throwsA(isA<GmeFehler>()), reason: n);
      }
    });

    test('Merkzettel der angetippten Bücher', () async {
      expect(merkzettelLesen([0, 0, 0x32, 0x01, 0x32, 0x01, 42, 0, 0xff, 0xff, 7]), [306, 42]);
      expect(merkzettelLesen(merkzettelBytes([306, 42])), [306, 42]);
      final d = Directory.systemTemp.createTempSync('stift');
      final s = LaufwerkStift(d.path);
      expect(await s.angetippt(), isEmpty);
      final f = File('${d.path}/system/download.log')
        ..createSync(recursive: true)
        ..writeAsBytesSync([42, 0]);
      expect(await s.angetippt(), [42]);
      await s.angetipptSetzen([7]);
      expect(await s.angetippt(), [7]);
      await s.angetipptSetzen([]);
      expect(f.existsSync(), isFalse);
      d.deleteSync(recursive: true);
    });

    test('Zusammenfassung', () {
      Auftrag a(int g, Schritt s, {bool alt = false}) => Auftrag('x', 'X', g)
        ..schritt = s
        ..ersetzt = alt;
      final b = Bericht([a(1000000, Schritt.fertig), a(2000000, Schritt.fertig, alt: true), a(5, Schritt.fehler)], const Duration(seconds: 75), 1800000000);
      expect(b.kopf, '1 neuer Titel, 1 aktualisiert');
      expect(b.zeile, '3,0 MB in 1:15 Minuten · noch 1,8 GB frei');
      expect(Bericht([a(5, Schritt.fehler)], Duration.zero, 0).kopf, 'Nichts übertragen');
    });

    test('Kopieren, lesen, löschen', () async {
      final d = Directory.systemTemp.createTempSync('stift');
      File('${d.path}/tiptoi.ico').writeAsStringSync('x');
      final s = LaufwerkStift(d.path);
      final q = File('${d.path}/quelle')..writeAsBytesSync(albumBauen(produktId: 901, toene: [Uint8List.fromList(ascii.encode('RIFFtest'))]));
      await s.hin(q, 'Album.gme', (_) {});
      final l = await s.liste();
      expect(l.single.kopf!.produktId, 901);
      expect(l.single.kopf!.eigene, isTrue);
      expect(File('${d.path}/Album.gme.part').existsSync(), isFalse);
      await s.loeschen('Album.gme');
      expect(await s.liste(), isEmpty);
      expect(await s.da(), isTrue);
      d.deleteSync(recursive: true);
    });
  });

  group('Firmware', () {
    final a7 = FirmwareAngebot('7GE026', 0, 'https://cdn.ravensburger.de/x/Update7GE.upd', null);
    final a6 = FirmwareAngebot('6GE027', 0, 'https://cdn.ravensburger.de/x/Update6E.upd', null);
    test('nur gleiche Generation, deutsche Sprache, höhere Nummer', () {
      expect(pruefeFirmware(stift('7GE025'), [a7, a6]), (FirmwareLage.neuere, a7));
      expect(pruefeFirmware(stift('6GE020'), [a7, a6]), (FirmwareLage.neuere, a6));
      expect(pruefeFirmware(stift('7GE026'), [a7, a6]).$1, FirmwareLage.aktuell);
      expect(pruefeFirmware(stift('7GE030'), [a7, a6]).$1, FirmwareLage.aktuell);
      for (final fw in ['N0038', '2G0042', '5GE010', 'N0038MT', '', '7FR020']) {
        expect(pruefeFirmware(stift(fw), [a7, a6]), (FirmwareLage.unbekannt, null), reason: fw);
      }
      expect(pruefeFirmware(stift('7GE025', sprache: 'FRENCH'), [a7]).$1, FirmwareLage.unbekannt);
    });
    test('Datei muss Prüfsumme, Größe und Version treffen', () {
      final b = Uint8List(1 << 21)..setAll(0, ascii.encode('ANYKA106'));
      b.setAll(b.length - 100, ascii.encode('ANYKA_IDRAV7GE026'));
      FirmwareAngebot mit({String v = '7GE026', int plus = 0, int? groesse}) => FirmwareAngebot(v, byteSumme(b) + plus, a7.url, groesse);
      pruefeFirmwareDatei(b, mit(groesse: b.length));
      expect(() => pruefeFirmwareDatei(b, mit(plus: 1)), throwsA(anything));
      expect(() => pruefeFirmwareDatei(b, mit(v: '7GE027')), throwsA(anything));
      expect(() => pruefeFirmwareDatei(b, mit(groesse: 5)), throwsA(anything));
      expect(() => pruefeFirmwareDatei(Uint8List(1 << 21), FirmwareAngebot('7GE026', 0, a7.url, null)), throwsA(anything));
    });
  });

  group('Katalog', () {
    final zeilen = [
      'CSV file version,Firmware version,Firmware checksum,Firmware download address,Firmware size',
      '1,7GE026,99,https://cdn.ravensburger.de/U.upd,5',
      'Items._id,Items._version,Items._url,Items._fileName,Items._fileSize',
      '0,1,https://cdn.ravensburger.de/ota.bin,ota,5',
      '14999,1,https://cdn.ravensburger.de/WissenManage.gme,WissenManage,5',
      for (var i = 1; i < 25; i++) '$i,20240101,https://cdn.ravensburger.de/db/applications/Datei%20$i.gme,Datei $i,${i}000',
      '"",,,,Ravensburger',
    ];
    test('Liste lesen und mit den Titeln verbinden', () {
      final c = CsvInhalt.lesen(zeilen.join('\r\n'));
      expect(c.firmware!.dateiname, 'U.upd');
      expect(c.dateien['datei 3.gme']!.groesse, 3000);
      final p = Katalog.zusammenstellen([
        {'titel': 'Adventskalender Zug', 'nummern': ['00001'], 'kategorie': 'Bücher', 'dateien': ['Datei 1.gme', 'Datei 2.gme']},
        {'titel': 'Weg', 'nummern': <String>[], 'kategorie': 'Bücher', 'dateien': ['gibtsnicht.gme']},
      ], c);
      expect(p.where((x) => x.titel == 'Weg'), isEmpty);
      expect(p.first.kurz, 'Zug');
      expect(p.first.groesse, 3000);
      expect(p.where((x) => x.kategorie == 'Weitere').length, 22);
      expect(p.any((x) => x.titel.contains('WissenManage')), isFalse);
    });
    test('Mitgelieferte Titel sind vollständig', () {
      final l = jsonDecode(File('assets/katalog.json').readAsStringSync()) as List;
      expect(l.length, greaterThan(250));
      for (final e in l) {
        expect((e as Map)['titel'], isNotEmpty);
        expect(e['dateien'], isNotEmpty);
      }
    });
    test('Fremde Formate werden abgelehnt', () => expect(() => CsvInhalt.lesen('<html>'), throwsA(anything)));
    test('Neue Fassung erkennen', () {
      final d = KatalogDatei(5, '20240517', '', 'a.gme', 10);
      StiftDatei s(String datum, int g) => StiftDatei('a.gme', g, GmeKopf(5, '', datum, ''));
      expect(Zentrale.dateiVeraltet(d, s('20240517', 10)), isFalse);
      expect(Zentrale.dateiVeraltet(d, s('20230101', 10)), isTrue);
      expect(Zentrale.dateiVeraltet(d, s('20250101', 10)), isFalse);
      expect(Zentrale.dateiVeraltet(d, s('20240517', 9)), isTrue);
      expect(Zentrale.dateiVeraltet(d, StiftDatei('a.gme', 10, null)), isTrue);
    });
  });

  test('Nur bekannte Server', () {
    pruefeAdresse('https://cdn.ravensburger.de/a.gme');
    for (final u in ['http://cdn.ravensburger.de/a', 'https://cdn.ravensburger.de.example.org/a', 'https://example.org/']) {
      expect(() => pruefeAdresse(u), throwsA(anything), reason: u);
    }
  });

  test('Kurzbeschreibung', () {
    const s = '<script type="application/ld+json">{"@type":"Product","sku":"49301","description":"Ein <b>Satz</b>.  Noch einer."}</script>';
    expect(Beschreibungen.ausSeite(s, '49301'), 'Ein Satz . Noch einer.');
    expect(Beschreibungen.ausSeite(s, '00001'), isNull);
    final lang = Beschreibungen.kuerzen('Dies ist ein Satz mit etwas Inhalt. ' * 20);
    expect(lang.length, lessThanOrEqualTo(260));
    expect(lang, endsWith('.'));
  });

  group('App-Update', () {
    Map<String, dynamic> r(String t, {bool draft = false, bool pre = false}) => {'tag_name': t, 'draft': draft, 'prerelease': pre};
    test('nimmt nur eigene, fertige Releases', () {
      expect(
        UpdateService.neuestes([r('v9.0.0'), r('ttalternativ-v0.1.0'), r('ttalternativ-v0.10.0'), r('ttalternativ-v0.9.0'), r('ttalternativ-v1.0.0', draft: true), r('ttalternativ-v2.0.0', pre: true)])!['tag_name'],
        'ttalternativ-v0.10.0',
      );
      expect(UpdateService.neuestes([r('v1.0.0')]), isNull);
    });
    test('Dateinamen passen zum Release-Workflow', () {
      expect(UpdateService.assetFor(InstallKind.android, '0.2.0'), 'TTAlternativ-0.2.0-android-universal.apk');
      expect(UpdateService.assetFor(InstallKind.deb, '0.2.0'), 'ttalternativ_0.2.0_amd64.deb');
      expect(UpdateService.assetFor(InstallKind.linuxPortable, '0.2.0'), 'TTAlternativ-0.2.0-linux-x86_64.tar.gz');
      expect(UpdateService.assetFor(InstallKind.macos, '0.2.0'), 'TTAlternativ-0.2.0-macos.dmg');
    });
  });
}
