/// Punktmuster für den Stift und der druckfertige Steuerbogen als PDF.
///
/// Mustergeometrie und Codetabelle stammen aus tttool (MIT-Lizenz).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class OidCodes {
  OidCodes(ByteData d) : _codes = Uint16List(d.lengthInBytes ~/ 2) {
    for (var i = 0; i < _codes.length; i++) {
      _codes[i] = d.getUint16(i * 2, Endian.little);
    }
  }
  final Uint16List _codes;

  /// Rohcode, wie er gedruckt wird
  int roh(int oid) => _codes[oid];
}

/// Schwarze Bildpunkte einer Kachel. 1200 dpi: 48 Punkte je Kachel, rund 1 mm.
({int kante, List<(int, int)> punkte}) oidKachel(int roh, {int dpi = 1200, int punkt = 2}) {
  int teil(int a, int b) => (a - 1) ~/ b + 1;
  final raster = teil(dpi, 100), s = teil(dpi, 600), ss = teil(dpi, 400);
  final mitte = (raster - punkt) ~/ 2 - 1;
  final c1 = ((roh >> 2) ^ (roh >> 8) ^ (roh >> 12) ^ (roh >> 14)) & 1;
  final c2 = c1 << 1 | ((roh ^ (roh >> 4) ^ (roh >> 6) ^ (roh >> 10)) & 1);
  final pruef = c2 ^ 2;
  final p = <(int, int)>[];
  void setze(int spalte, int zeile, int dx, int dy) {
    for (var y = 1; y <= punkt; y++) {
      for (var x = 1; x <= punkt; x++) {
        p.add((spalte * raster + dx + mitte + x, zeile * raster + dy + mitte + y));
      }
    }
  }

  var n = 0;
  for (final zeile in [3, 2, 1]) {
    for (final spalte in [3, 2, 1]) {
      final w = n == 8 ? pruef : roh >> (2 * n) & 3;
      final (dx, dy) = [(s, s), (-s, s), (-s, -s), (s, -s)][w];
      setze(spalte, zeile, dx, dy);
      n++;
    }
  }
  for (final (x, y) in [(0, 0), (1, 0), (2, 0), (3, 0), (0, 1), (0, 3)]) {
    setze(x, y, 0, 0);
  }
  setze(0, 2, ss, 0);
  return (kante: 4 * raster, punkte: p);
}

/// Ein Feld voller Muster als 1-Bit-Bild (1 = Tinte).
Uint8List _feld(int roh, int b, int h, int punkt) {
  final k = oidKachel(roh, punkt: punkt);
  final zeile = (b + 7) ~/ 8;
  final bild = Uint8List(zeile * h);
  for (final (px, py) in k.punkte) {
    for (var y = py; y < h; y += k.kante) {
      for (var x = px; x < b; x += k.kante) {
        bild[y * zeile + (x >> 3)] |= 0x80 >> (x & 7);
      }
    }
  }
  return bild;
}

class BogenFeld {
  const BogenFeld(this.oid, this.text);
  final int oid;
  final String text;
}

/// A4-Bogen: oben Anmeldefeld und Bedienung, darunter je Titel ein Feld.
Uint8List steuerbogen(OidCodes codes, String titel, List<BogenFeld> bedienung, List<BogenFeld> stuecke,
    {int punkt = 2}) {
  const mm = 72 / 25.4, breite = 595.28, hoehe = 841.89;
  final pdf = _Pdf();
  final bilder = <String, int>{};
  int bild(int oid, double bMm, double hMm) {
    final b = (bMm / 25.4 * 1200).round(), h = (hMm / 25.4 * 1200).round();
    return bilder.putIfAbsent('$oid/$b/$h', () => pdf.maske(_feld(codes.roh(oid), b, h, punkt), b, h));
  }

  var inhalt = StringBuffer();
  var benutzt = <int>{};
  void feld(BogenFeld f, double x, double y, double b, double h) {
    final id = bild(f.oid, b, h);
    benutzt.add(id);
    final l = x * mm, u = hoehe - (y + h) * mm;
    // Grau statt Schwarz für Rahmen und Text, damit der Stift nur das Muster liest
    inhalt.writeln('0.62 0.74 0.90 RG 0.8 w $l $u ${b * mm} ${h * mm} re S');
    inhalt.writeln('0 g q ${b * mm} 0 0 ${h * mm} $l $u cm /B$id Do Q');
    inhalt.writeln('BT 0.25 0.35 0.6 rg /F1 9 Tf $l ${u - 11} Td (${_pdfText(f.text, 9, b * mm)}) Tj ET');
  }

  void kopf() {
    inhalt.writeln('BT 0.05 0.10 0.35 rg /F2 20 Tf ${15 * mm} ${hoehe - 20 * mm} Td (${_pdfText(titel, 20, 180 * mm)}) Tj ET');
    inhalt.writeln('BT 0.4 0.4 0.5 rg /F1 8 Tf ${15 * mm} ${10 * mm} Td '
        '(${_pdfText('Mit 1200 dpi in Schwarz drucken, 100 %, ohne Anpassen. Zuerst das Anmeldefeld antippen.', 8, 180 * mm)}) Tj ET');
  }

  void seite() {
    pdf.seite(inhalt.toString(), benutzt, breite, hoehe);
    inhalt = StringBuffer();
    benutzt = {};
  }

  kopf();
  for (var i = 0; i < bedienung.length; i++) {
    feld(bedienung[i], 15 + i * 37.0, 28, 32, 22);
  }
  var spalte = 0, y = 62.0;
  for (final s in stuecke) {
    if (y + 26 > 280) {
      seite();
      kopf();
      y = 28;
      spalte = 0;
    }
    feld(s, 15 + spalte * 46.0, y, 41, 18);
    if (++spalte == 4) {
      spalte = 0;
      y += 26;
    }
  }
  seite();
  return pdf.fertig();
}

String _pdfText(String s, double groesse, double breite) {
  final max = (breite / (groesse * 0.52)).floor();
  final kurz = s.length > max ? '${s.substring(0, max - 1).trimRight()}.' : s;
  final b = StringBuffer();
  for (final c in kurz.codeUnits) {
    final z = switch (c) { 0x2013 || 0x2014 => 0x2d, 0x201e || 0x201c || 0x201d => 0x22, 0x2019 => 0x27, _ => c };
    if (z > 255 || z < 32) {
      b.write('?');
    } else if (z > 126 || z == 0x28 || z == 0x29 || z == 0x5c) {
      b.write('\\${z.toRadixString(8).padLeft(3, '0')}');
    } else {
      b.writeCharCode(z);
    }
  }
  return b.toString();
}

/// Gerade so viel PDF, wie der Bogen braucht.
class _Pdf {
  final _objekte = <List<int>>[[], []]; // 1 Katalog, 2 Seitenbaum
  final _seiten = <int>[];

  _Pdf() {
    for (final f in ['Helvetica', 'Helvetica-Bold']) {
      _neu(latin1.encode('<</Type/Font/Subtype/Type1/BaseFont/$f/Encoding/WinAnsiEncoding>>'));
    }
  }
  int _neu(List<int> b) {
    _objekte.add(b);
    return _objekte.length;
  }

  int _strom(String kopf, List<int> daten) {
    final z = zlib.encode(daten);
    return _neu([
      ...latin1.encode('<<$kopf/Filter/FlateDecode/Length ${z.length}>>stream\n'),
      ...z,
      ...latin1.encode('\nendstream'),
    ]);
  }

  int maske(Uint8List bits, int b, int h) => _strom(
      '/Type/XObject/Subtype/Image/ImageMask true/BitsPerComponent 1/Decode[1 0]/Interpolate false/Width $b/Height $h', bits);

  void seite(String inhalt, Set<int> bilder, double b, double h) {
    final i = _strom('', latin1.encode(inhalt));
    final x = bilder.map((n) => '/B$n $n 0 R').join();
    _seiten.add(_neu(latin1.encode('<</Type/Page/Parent 2 0 R/MediaBox[0 0 $b $h]/Contents $i 0 R'
        '/Resources<</Font<</F1 3 0 R/F2 4 0 R>>/XObject<<$x>>>>>>')));
  }

  Uint8List fertig() {
    _objekte[0] = latin1.encode('<</Type/Catalog/Pages 2 0 R/ViewerPreferences<</PrintScaling/None>>>>');
    _objekte[1] = latin1.encode('<</Type/Pages/Count ${_seiten.length}/Kids[${_seiten.map((s) => '$s 0 R').join(' ')}]>>');
    final aus = BytesBuilder()..add(latin1.encode('%PDF-1.5\n%\xe2\xe3\xcf\xd3\n'));
    final orte = <int>[];
    for (var i = 0; i < _objekte.length; i++) {
      orte.add(aus.length);
      aus
        ..add(latin1.encode('${i + 1} 0 obj\n'))
        ..add(_objekte[i])
        ..add(latin1.encode('\nendobj\n'));
    }
    final x = aus.length;
    aus.add(latin1.encode('xref\n0 ${orte.length + 1}\n0000000000 65535 f \n'
        '${orte.map((o) => '${'$o'.padLeft(10, '0')} 00000 n \n').join()}'
        'trailer<</Size ${orte.length + 1}/Root 1 0 R>>\nstartxref\n$x\n%%EOF\n'));
    return aus.takeBytes();
  }
}
