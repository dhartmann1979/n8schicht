import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ttalternativ/dienste/bilder.dart';
import 'package:ttalternativ/dienste/netz.dart';
import 'package:ttalternativ/dienste/speicher.dart';
import 'package:ttalternativ/kern/gme.dart';

void main() {
  late Directory d;
  setUp(() => d = Directory.systemTemp.createTempSync('speicher'));
  tearDown(() => d.deleteSync(recursive: true));

  test('merkt sich alles über einen Neustart und ist verschlüsselt', () {
    var s = Speicher.oeffnen(d);
    s.merkeListe('csv', 'GEHEIMTEST ä');
    s.merkeBild('00001', Uint8List.fromList([1, 2, 3]));
    s.merkeBild('00002', null);
    s.merkeText('00001', 'Text');
    s.schliessen();
    final roh = latin1.decode(File('${d.path}/speicher.db').readAsBytesSync());
    expect(roh, isNot(startsWith('SQLite format 3')));
    expect(roh, isNot(contains('GEHEIMTEST')));
    s = Speicher.oeffnen(d);
    expect(s.liste('csv')!.$1, 'GEHEIMTEST ä');
    expect(s.bild('00001').daten, [1, 2, 3]);
    expect(s.bild('00002'), (bekannt: true, daten: null));
    expect(s.bild('00003').bekannt, isFalse);
    expect(s.text('00001'), 'Text');
    expect(s.text('00009'), isNull);
    s.leeren();
    expect(s.bild('00001').bekannt, isFalse);
    expect(s.liste('csv'), isNotNull);
    s.schliessen();
  });

  test('Bilder: gleichzeitige Wünsche laden einmal und werden fertig, Vorladen übersteht Aussetzer', () async {
    final s = Speicher.oeffnen(d);
    var n = 0;
    final b = Bilder(s, lader: (u) async {
      n++;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      if (u.contains('00404')) throw HttpFehler(404);
      if (u.contains('00500')) throw HttpFehler(500);
      return Uint8List.fromList([n]);
    });
    final r = await Future.wait([for (var i = 0; i < 3; i++) b.hole(['00001'])]).timeout(const Duration(seconds: 2));
    expect([n, r[0], r[2]], [1, [1], [1]]);
    expect(await b.hole(['00404', '00002']).timeout(const Duration(seconds: 2)), [3]);
    expect(await b.hole(['00500']), isNull);
    expect(s.bild('00500').bekannt, isFalse);
    await b.vorladen([['00500'], [], for (var i = 10; i < 40; i++) ['000$i']]).timeout(const Duration(seconds: 5));
    expect(s.bild('00039').daten, isNotNull);
    s.schliessen();
  });

  test('beschädigte Datei oder fremder Schlüssel: neu anlegen', () {
    Speicher.oeffnen(d)
      ..merkeText('1', 'a')
      ..schliessen();
    File('${d.path}/speicher.schluessel').deleteSync();
    final s = Speicher.oeffnen(d);
    expect(s.text('1'), isNull);
    s
      ..merkeText('1', 'b')
      ..schliessen();
    File('${d.path}/speicher.db').writeAsStringSync('Müll' * 2000);
    final t = Speicher.oeffnen(d);
    expect(t.text('1'), isNull);
    t.schliessen();
  });

  test('Hörproben: Obergrenze, die ältesten weichen, neue Version räumt auf', () async {
    final s = Speicher.oeffnen(d);
    for (var i = 0; i < 5; i++) {
      s.merkeTon('a.gme', '1', i, Uint8List(100), hoechstens: 300);
      await Future<void>.delayed(const Duration(milliseconds: 3));
      if (i == 2) s.ton('a.gme', '1', 0); // eben gehört, bleibt länger
      await Future<void>.delayed(const Duration(milliseconds: 3));
    }
    expect(s.gemerkteToene('a.gme', '1')..sort(), [0, 3, 4]);
    s.merkeVerzeichnis('a.gme', '2', Uint8List(4));
    expect(s.gemerkteToene('a.gme', '1'), isEmpty);
    expect(s.verzeichnis('a.gme', '1'), isNull);
    s.schliessen();
  });

  test('Tontabelle aus Teilabrufen, Auswahl der größeren Töne', () async {
    final toene = [for (var i = 0; i < 80; i++) Uint8List(1000 + i * 100)..setAll(0, ascii.encode('OggS'))];
    final g = albumBauen(produktId: 900, toene: toene);
    var geladen = 0;
    final v = await GmeVerzeichnis.lesen(g.length, (ab, n) async {
      geladen += n;
      return Uint8List.sublistView(g, ab, ab + n);
    });
    expect(geladen, lessThan(13000));
    expect(v.medien.length, 80);
    final m = v.medien[79];
    expect(GmeVerzeichnis.entschluesseln(Uint8List.sublistView(g, m.start, m.start + m.laenge)), toene[79]);
    expect(v.groessere(), [79, 78, 77, 76, 75, 74, 73, 72]);
    expect(v.groessere(hoechstens: 2000).first, 10);
    expect(v.groessere(hoechstens: 10), [0]);
    final w = GmeVerzeichnis.ausBytes(v.alsBytes());
    expect((w.medien.length, w.medien[5]), (80, v.medien[5]));
    await expectLater(GmeVerzeichnis.lesen(600, (ab, n) async => Uint8List(n)), throwsA(isA<GmeFehler>()));
  });
}
