import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ttalternativ/kern/gme.dart';
import 'package:ttalternativ/kern/oid.dart';
import 'package:ttalternativ/kern/wav.dart';

Uint8List ton(double hz, double s) {
  final x = Float32List.fromList(
      [for (var i = 0; i < 44100 * s; i++) 0.5 * math.sin(2 * math.pi * hz * i / 44100)]);
  return (AdpcmSchreiber()..gib(halbieren(x))).fertig();
}

void main() {
  final ablage = Directory(Platform.environment['TT_TEST_AUS'] ?? Directory.systemTemp.createTempSync('tt').path);

  test('Album bauen und wieder lesen', () async {
    final toene = [ton(440, 1), ton(660, 0.7), ton(880, 1.3)];
    final f = File('${ablage.path}/album.gme');
    f.writeAsBytesSync(albumBauen(produktId: 950, toene: toene, datum: DateTime(2026, 12, 24)));
    final g = await GmeDatei.oeffnen(f.path);
    expect(g.kopf.produktId, 950);
    expect(g.kopf.eigene, isTrue);
    expect(g.kopf.datum, '20261224');
    expect(g.kopf.sprache, '');
    expect(g.medien.length, 3);
    for (var i = 0; i < 3; i++) {
      expect(await g.medium(i), toene[i]);
    }
    File('${ablage.path}/ton.wav').writeAsBytesSync(toene[0]);
  });

  test('Fremde und kaputte Dateien werden abgelehnt', () async {
    expect(() => GmeKopf.lesen(Uint8List(600)), throwsA(isA<GmeFehler>()));
    expect(() => GmeKopf.lesen(Uint8List(4)), throwsA(isA<GmeFehler>()));
    final ganz = albumBauen(produktId: 950, toene: [ton(440, 1)]);
    final f = File('${ablage.path}/kurz.gme')..writeAsBytesSync(ganz.sublist(0, 0x210));
    await expectLater(GmeDatei.oeffnen(f.path), throwsA(isA<GmeFehler>()));
  });

  test('Steuerbogen', () {
    final c = OidCodes(ByteData.sublistView(File('assets/oid_codes.bin').readAsBytesSync()));
    final k = oidKachel(c.roh(950));
    expect(k.kante, 48);
    expect(k.punkte.length, 16 * 4);
    File('${ablage.path}/kachel.txt').writeAsStringSync(k.punkte.map((p) => '${p.$1} ${p.$2}').join('\n'));
    final pdf = steuerbogen(c, 'Täst „Album“', [
      const BogenFeld(950, 'Anmelden'), const BogenFeld(oidAlles, 'Alles'), const BogenFeld(oidZurueck, 'Zurück'), //
      const BogenFeld(oidWeiter, 'Weiter'), const BogenFeld(oidStopp, 'Stopp'),
    ], [for (var i = 0; i < 40; i++) BogenFeld(oidTitel + i, '${i + 1}. Ein Lied (mit Klammer)')]);
    File('${ablage.path}/bogen.pdf').writeAsBytesSync(pdf);
    expect(pdf.length, lessThan(3000000));
  });
}
