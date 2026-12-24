/// GME-Dateien lesen und bauen.
///
/// Das Format hat das tttool-Projekt entschlüsselt (MIT-Lizenz,
/// https://github.com/entropia/tip-toi-reveng, GME-Format.md). Dies ist eine
/// eigene Umsetzung in Dart, damit sie auch unter Android läuft.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

const gmeKennung = 0x238b;

class GmeFehler implements Exception {
  GmeFehler(this.text);
  final String text;
  @override
  String toString() => text;
}

class GmeKopf {
  GmeKopf(this.produktId, this.kommentar, this.datum, this.sprache);
  final int produktId;
  final String kommentar, datum, sprache;

  bool get eigene => kommentar.startsWith('TTAlternativ');

  /// Liest den Dateikopf aus den ersten 96 Bytes (oder mehr).
  static GmeKopf lesen(Uint8List b) {
    if (b.length < 0x60) throw GmeFehler('Datei ist zu kurz.');
    final d = ByteData.sublistView(b);
    if (d.getUint32(8, Endian.little) != gmeKennung) {
      throw GmeFehler('Das ist keine Audiodatei für den Stift.');
    }
    final n = b[0x20];
    final ende = 0x21 + n;
    if (ende > 0x5f) throw GmeFehler('Der Dateikopf ist beschädigt.');
    final kommentar = latin1.decode(b.sublist(0x21, ende));
    var i = ende;
    while (i < 0x60 && b[i] != 0) {
      i++;
    }
    final rest = latin1.decode(b.sublist(ende, i));
    final m = RegExp(r'^(\d*)(.*)$').firstMatch(rest)!;
    return GmeKopf(d.getUint32(0x14, Endian.little), kommentar, m[1]!, m[2]!);
  }
}

class GmeMedium {
  GmeMedium(this.start, this.laenge, this.art);
  final int start, laenge;

  /// ogg, wav, mp3, flac oder bin
  final String art;
}

typedef GmeLeser = Future<Uint8List> Function(int ab, int anzahl);

/// Nur die Tontabelle einer GME-Datei: genug, um einzelne Töne aus einer Datei
/// im Netz oder auf dem Stift zu holen.
class GmeVerzeichnis {
  GmeVerzeichnis(this.medien);
  final List<({int start, int laenge})> medien;

  /// [groesse] ist die Dateigröße. Kommt meist mit zwei Abrufen aus.
  static Future<GmeVerzeichnis> lesen(int groesse, GmeLeser lies) async {
    if (groesse < 0x208) throw GmeFehler('Die Datei ist unvollständig oder beschädigt.');
    final kb = await lies(0, 0x200);
    GmeKopf.lesen(kb);
    final k = ByteData.sublistView(kb);
    final tab = k.getUint32(4, Endian.little), zweite = k.getUint32(0x60, Endian.little);
    if (tab < 0x200 || tab + 8 > groesse) throw GmeFehler('In dieser Datei ist kein Ton zu finden.');
    // Die Länge steht erst in der Tabelle selbst; 12 kB reichen für die meisten.
    final n = groesse - tab < 12288 ? groesse - tab : 12288;
    var t = ByteData.sublistView(await lies(tab, n));
    final erster = t.getUint32(0, Endian.little);
    final ende = zweite > tab && zweite < erster ? zweite : erster;
    if (ende <= tab || ende > groesse || ende - tab > 8 * 65536) throw GmeFehler('Die Tontabelle ist beschädigt.');
    if (ende - tab > n) t = ByteData.sublistView(await lies(tab, ende - tab));
    return GmeVerzeichnis([
      for (var i = 0; i + 8 <= ende - tab; i += 8)
        if ((t.getUint32(i, Endian.little), t.getUint32(i + 4, Endian.little)) case (final s, final l) when s + l <= groesse) (start: s, laenge: l),
    ]);
  }

  /// Der Schlüssel ergibt sich aus der Kennung am Anfang des Tons.
  static Uint8List entschluesseln(Uint8List ton) =>
      ton.length < 4 ? ton : verschluesseln(ton, GmeDatei._findeXor(Uint8List.sublistView(ton, 0, 4)));

  /// Nummern der größeren Töne: das obere Zehntel, mindestens fünf. Über
  /// [hoechstens] Bytes nur, wenn es nichts Kleineres gibt.
  List<int> groessere({int hoechstens = 4 << 20}) {
    final n = [for (var i = 0; i < medien.length; i++) if (medien[i].laenge > 64) i]
      ..sort((a, b) => medien[b].laenge.compareTo(medien[a].laenge));
    if (n.isEmpty) return n;
    final passend = n.where((i) => medien[i].laenge <= hoechstens).toList();
    if (passend.isEmpty) return [n.last];
    return passend.take(passend.length < 50 ? 5 : passend.length ~/ 10).toList();
  }

  Uint8List alsBytes() {
    final b = ByteData(medien.length * 8);
    for (final (i, m) in medien.indexed) {
      b
        ..setUint32(i * 8, m.start, Endian.little)
        ..setUint32(i * 8 + 4, m.laenge, Endian.little);
    }
    return b.buffer.asUint8List();
  }

  factory GmeVerzeichnis.ausBytes(Uint8List b) {
    final d = ByteData.sublistView(b);
    return GmeVerzeichnis([
      for (var i = 0; i + 8 <= b.length; i += 8) (start: d.getUint32(i, Endian.little), laenge: d.getUint32(i + 4, Endian.little)),
    ]);
  }
}

/// Geöffnete GME-Datei; liest nur, was gebraucht wird.
class GmeDatei {
  GmeDatei._(this.pfad, this.kopf, this.medien, this._xor, this.ersteOid, this.letzteOid);
  final String pfad;
  final GmeKopf kopf;
  final List<GmeMedium> medien;
  final int _xor, ersteOid, letzteOid;

  static Future<GmeDatei> oeffnen(String pfad) async {
    final f = await File(pfad).open();
    try {
      final groesse = await f.length();
      Future<Uint8List> lies(int ab, int n) async {
        if (ab < 0 || n < 0 || ab + n > groesse) {
          throw GmeFehler('Die Datei ist unvollständig oder beschädigt.');
        }
        await f.setPosition(ab);
        return f.read(n);
      }

      final kb = await lies(0, groesse < 0x200 ? groesse : 0x200);
      final kopf = GmeKopf.lesen(kb);
      final k = ByteData.sublistView(kb);
      final skripte = ByteData.sublistView(await lies(k.getUint32(0, Endian.little), 8));
      final tab = k.getUint32(4, Endian.little);
      final medien = <GmeMedium>[];
      var xor = 0;
      if (tab != 0) {
        final erster = ByteData.sublistView(await lies(tab, 8)).getUint32(0, Endian.little);
        final zweite = k.getUint32(0x60, Endian.little);
        final ende = zweite > tab && zweite < erster ? zweite : erster;
        if (ende > tab && ende <= groesse && ende - tab < 8 * 65536) {
          final t = ByteData.sublistView(await lies(tab, (ende - tab) ~/ 8 * 8));
          if (erster + 4 <= groesse) xor = _findeXor(await lies(erster, 4));
          for (var i = 0; i < t.lengthInBytes; i += 8) {
            final s = t.getUint32(i, Endian.little), l = t.getUint32(i + 4, Endian.little);
            if (s + l > groesse) continue;
            final m = l >= 4 ? verschluesseln(await lies(s, 4), xor) : Uint8List(4);
            medien.add(GmeMedium(s, l, artVon(m)));
          }
        }
      }
      return GmeDatei._(pfad, kopf, medien, xor, skripte.getUint32(4, Endian.little),
          skripte.getUint32(0, Endian.little));
    } finally {
      await f.close();
    }
  }

  Future<Uint8List> medium(int i) async {
    final m = medien[i];
    final f = await File(pfad).open();
    try {
      await f.setPosition(m.start);
      return verschluesseln(await f.read(m.laenge), _xor);
    } finally {
      await f.close();
    }
  }

  static int _findeXor(Uint8List b) {
    for (var x = 0; x < 256; x++) {
      if (const {'ogg', 'wav'}.contains(artVon(verschluesseln(b, x)))) return x;
    }
    return 0;
  }
}

String artVon(List<int> b) {
  if (b.length < 4) return 'bin';
  final s = latin1.decode(b.sublist(0, 4));
  if (s == 'OggS') return 'ogg';
  if (s == 'RIFF') return 'wav';
  if (s == 'fLaC') return 'flac';
  if (s.startsWith('ID3') || (b[0] == 0xff && b[1] >= 0xe0)) return 'mp3';
  return 'bin';
}

/// Ver- und Entschlüsseln sind dieselbe Rechnung.
Uint8List verschluesseln(Uint8List b, int x) {
  final r = Uint8List(b.length);
  final y = x ^ 0xff;
  for (var i = 0; i < b.length; i++) {
    final c = b[i];
    r[i] = c == 0 || c == 0xff || c == x || c == y ? c : c ^ x;
  }
  return r;
}

// ---------------------------------------------------------------------------
// Eigenes Album bauen

/// Feste OID-Codes eines eigenen Albums (die Titel folgen ab [oidTitel]).
const oidAlles = 1401, oidZurueck = 1402, oidWeiter = 1403, oidStopp = 1404, oidTitel = 1411;

/// Baut eine GME-Datei, die auf Antippen einen Titel spielt.
/// [toene] sind fertige OGG- oder WAV-Daten.
Uint8List albumBauen({required int produktId, required List<Uint8List> toene, DateTime? datum}) {
  final n = toene.length;
  if (n == 0) throw GmeFehler('Mindestens ein Titel wird gebraucht.');
  if (n > 200) throw GmeFehler('Höchstens 200 Titel je Album.');
  if (produktId < 1 || produktId > 999) throw GmeFehler('Die Produktnummer muss zwischen 1 und 999 liegen.');
  const roh = 0x39, xor = 0xad;

  // Eine Skriptzeile: Bedingungen, Befehle, Abspielliste
  List<int> w16(int v) => [v & 0xff, v >> 8 & 0xff];
  List<int> zeile({int? wenn, required List<List<int>> befehle, List<int> liste = const []}) => [
        ...w16(wenn == null ? 0 : 1),
        if (wenn != null) ...[0, ...w16(0), 0xf9, 0xff, 1, ...w16(wenn)],
        ...w16(befehle.length),
        for (final b in befehle) ...b,
        ...w16(liste.length),
        for (final m in liste) ...w16(m),
      ];
  List<int> setze(int v) => [0, 0, 0xf9, 0xff, 1, ...w16(v)];
  const spiele = [0, 0, 0xe8, 0xff, 1, 0, 0];
  List<int> spieleAlle(int bis) => [0, 0, 0x00, 0xfb, 1, bis, 0];
  const abbruch = [0, 0, 0xff, 0xfa, 1, 0xff, 0xff];

  final skripte = <int, List<List<int>>>{
    oidAlles: [
      zeile(befehle: [setze(0), spieleAlle(n - 1)], liste: [for (var i = 0; i < n; i++) i]),
    ],
    oidZurueck: [
      for (var i = 0; i < n; i++)
        zeile(wenn: i, befehle: [setze((i - 1 + n) % n), spiele], liste: [(i - 1 + n) % n]),
    ],
    oidWeiter: [
      for (var i = 0; i < n; i++)
        zeile(wenn: i, befehle: [setze((i + 1) % n), spiele], liste: [(i + 1) % n]),
    ],
    oidStopp: [
      zeile(befehle: [abbruch]),
    ],
    for (var i = 0; i < n; i++)
      oidTitel + i: [
        zeile(befehle: [setze(i), spiele], liste: [i]),
      ],
  };

  final aus = BytesBuilder();
  final kopf = ByteData(0x200);
  void adresse(int stelle) => kopf.setUint32(stelle, 0x200 + aus.length, Endian.little);
  void u32(int v) => aus.add([v & 0xff, v >> 8 & 0xff, v >> 16 & 0xff, v >> 24 & 0xff]);

  // Skripttabelle: erst alle Adressen, dann die Skripte
  adresse(0);
  final erste = oidAlles, letzte = oidTitel + n - 1;
  var frei = 0x200 + aus.length + 8 + 4 * (letzte - erste + 1);
  final koerper = BytesBuilder();
  u32(letzte);
  u32(erste);
  for (var o = erste; o <= letzte; o++) {
    final z = skripte[o];
    if (z == null) {
      u32(0xffffffff);
      continue;
    }
    u32(frei);
    var a = frei + 2 + 4 * z.length;
    koerper.add(w16(z.length));
    for (final l in z) {
      koerper.add([a & 0xff, a >> 8 & 0xff, a >> 16 & 0xff, a >> 24 & 0xff]);
      a += l.length;
    }
    for (final l in z) {
      koerper.add(l);
    }
    frei = a;
  }
  aus.add(koerper.takeBytes());

  adresse(0x0c);
  aus.add([0, 0]); // kein Zeitgeber-Skript
  adresse(0x10);
  u32(0); // keine Spiele
  adresse(0x18);
  aus.add([1, 0, 0, 0]); // ein Register, Startwert 0
  adresse(0x71);
  aus.add([0, 0]); // kein Begrüßungston
  adresse(0x94);
  aus.add(Uint8List(40));

  // Tontabelle und Töne
  adresse(4);
  var ton = 0x200 + aus.length + 8 * n;
  for (final t in toene) {
    u32(ton);
    u32(t.length);
    ton += t.length;
  }
  for (final t in toene) {
    aus.add(verschluesseln(t, xor));
  }

  kopf.setUint32(0x08, gmeKennung, Endian.little);
  kopf.setUint32(0x14, produktId, Endian.little);
  kopf.setUint8(0x1c, roh);
  const kommentar = 'TTAlternativ CHOMPTECH DATA FORMAT CopyRight 2019';
  final d = datum ?? DateTime.now();
  final text = '$kommentar${d.year}${'${d.month}'.padLeft(2, '0')}${'${d.day}'.padLeft(2, '0')}';
  kopf.setUint8(0x20, kommentar.length);
  for (var i = 0; i < text.length; i++) {
    kopf.setUint8(0x21 + i, text.codeUnitAt(i));
  }

  final alles = BytesBuilder(copy: false)
    ..add(kopf.buffer.asUint8List())
    ..add(aus.takeBytes());
  final inhalt = alles.takeBytes();
  final s = byteSumme(inhalt);
  return Uint8List(inhalt.length + 4)
    ..setAll(0, inhalt)
    ..setAll(inhalt.length, [s & 0xff, s >> 8 & 0xff, s >> 16 & 0xff, s >> 24 & 0xff]);
}

/// Einfache Summe aller Bytes (32 Bit); so prüft auch Ravensburger die Firmware.
int byteSumme(List<int> b, [int start = 0]) {
  var s = start;
  for (final x in b) {
    s += x;
  }
  return s & 0xffffffff;
}
