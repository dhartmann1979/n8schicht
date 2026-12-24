/// Zugriff auf den angesteckten Stift: am Rechner als Laufwerk, unter Android
/// über den Ordner, den man einmal freigibt.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../kern/gme.dart';

typedef Fortschritt = void Function(int bytes);

class StiftDatei {
  StiftDatei(this.name, this.groesse, this.kopf);
  final String name;
  final int groesse;
  final GmeKopf? kopf;
}

class StiftInfo {
  const StiftInfo({this.seriennummer = '', this.firmware = '', this.sprache = '', this.prozessor = '', this.gesamt = 0, this.frei = 0});
  final String seriennummer, firmware, sprache, prozessor;
  final int gesamt, frei;

  int get belegt => gesamt - frei;

  /// `.tiptoi.log`: vier Zeilen zu 16 Bytes, aufgefüllt mit 0x00 und 0xFF.
  factory StiftInfo.lesen(Uint8List b, int gesamt, int frei) {
    String zeile(int i) {
      if (b.length < i * 16 + 1) return '';
      final z = b.sublist(i * 16, (i * 16 + 16).clamp(0, b.length));
      final ende = z.indexWhere((c) => c < 0x20 || c > 0x7e);
      return latin1.decode(ende < 0 ? z : z.sublist(0, ende)).trim();
    }

    return StiftInfo(seriennummer: zeile(0), firmware: zeile(1), sprache: zeile(2), prozessor: zeile(3), gesamt: gesamt, frei: frei);
  }
}

/// Merkzettel des Stifts: Tippt man das Anmeldezeichen eines Buchs an, dessen
/// Audiodatei fehlt, notiert die Firmware (Generation 3 und 4) hier die
/// Produktnummer, je 16 Bit. Eine Null ist nur ein Lückenfüller.
const merkzettel = 'system/download.log';

List<int> merkzettelLesen(List<int> b) => {
  for (var i = 0; i + 1 < b.length; i += 2)
    if (b[i] | b[i + 1] << 8 case final n when n > 0 && n < 0xffff) n,
}.toList();

Uint8List merkzettelBytes(Iterable<int> n) => Uint8List.fromList([for (final x in n) ...[x & 0xff, x >> 8 & 0xff]]);

abstract class Stift {
  /// Produktnummern, die mit dem Stift angetippt wurden und fehlten.
  Future<List<int>> angetippt();
  Future<void> angetipptSetzen(List<int> nummern);

  String get ort;
  Future<StiftInfo> info();
  Future<List<StiftDatei>> liste();
  Future<List<String>> firmwareDateien();
  Future<void> hin(File quelle, String name, Fortschritt f);
  Future<void> weg(String name, File ziel, Fortschritt f);

  /// Ein Ausschnitt einer Datei, etwa ein einzelner Ton.
  Future<Uint8List> lies(String name, int ab, int anzahl);
  Future<void> loeschen(String name);
  Future<bool> auswerfen();
  Future<bool> da();
}

/// Nur einfache Dateinamen: nichts darf aus dem Stiftordner herausführen.
String sichererName(String name) {
  if (name.isEmpty || name.startsWith('.') || name.contains(RegExp(r'[/\\:*?"<>|\x00-\x1f]'))) {
    throw GmeFehler('Ungültiger Dateiname: $name');
  }
  return name;
}

class LaufwerkStift implements Stift {
  LaufwerkStift(this.ort);
  @override
  final String ort;

  File _datei(String n) => File(p.join(ort, sichererName(n)));

  static Future<LaufwerkStift?> suchen() async {
    final vorgabe = Platform.environment['TT_STIFT'];
    if (vorgabe != null) return Directory(vorgabe).existsSync() ? LaufwerkStift(vorgabe) : null;
    final orte = <String>[];
    try {
      if (Platform.isMacOS) {
        orte.addAll(Directory('/Volumes').listSync().whereType<Directory>().map((d) => d.path));
      } else if (Platform.isLinux) {
        for (final z in await File('/proc/mounts').readAsLines()) {
          final t = z.split(' ');
          if (t.length < 3 || !const {'vfat', 'exfat', 'msdos', 'fuseblk'}.contains(t[2])) continue;
          orte.add(t[1].replaceAllMapped(RegExp(r'\\(\d{3})'), (m) => String.fromCharCode(int.parse(m[1]!, radix: 8))));
        }
      }
    } catch (_) {}
    for (final o in orte) {
      if (istStift(o)) return LaufwerkStift(o);
    }
    return null;
  }

  static bool istStift(String o) {
    try {
      return File(p.join(o, '.tiptoi.log')).existsSync() ||
          File(p.join(o, 'tiptoi.ico')).existsSync() ||
          p.basename(o).toLowerCase() == 'tiptoi';
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> da() async {
    if (!await Directory(ort).exists()) return false;
    return istStift(ort) || Platform.environment['TT_STIFT'] == ort;
  }

  @override
  Future<StiftInfo> info() async {
    var gesamt = 0, frei = 0;
    try {
      final r = await Process.run('df', ['-Pk', ort]);
      final t = '${r.stdout}'.trim().split('\n').last.split(RegExp(r'\s+'));
      final i = t.indexWhere((x) => x.endsWith('%'));
      if (i >= 3) {
        gesamt = int.parse(t[i - 3]) * 1024;
        frei = int.parse(t[i - 1]) * 1024;
      }
    } catch (_) {}
    final log = File(p.join(ort, '.tiptoi.log'));
    final b = await log.exists() ? await log.readAsBytes() : Uint8List(0);
    return StiftInfo.lesen(b, gesamt, frei);
  }

  @override
  Future<List<int>> angetippt() async {
    final f = File(p.join(ort, merkzettel));
    return await f.exists() ? merkzettelLesen(await f.readAsBytes()) : const [];
  }

  @override
  Future<void> angetipptSetzen(List<int> nummern) async {
    final f = File(p.join(ort, merkzettel));
    if (nummern.isEmpty) {
      if (await f.exists()) await f.delete();
    } else {
      await f.writeAsBytes(merkzettelBytes(nummern), flush: true);
    }
  }

  @override
  Future<List<StiftDatei>> liste() async {
    final aus = <StiftDatei>[];
    await for (final e in Directory(ort).list(followLinks: false)) {
      final n = p.basename(e.path);
      if (e is! File || n.startsWith('.') || !n.toLowerCase().endsWith('.gme')) continue;
      GmeKopf? kopf;
      final f = await e.open();
      try {
        kopf = GmeKopf.lesen(await f.read(0x60));
      } catch (_) {
      } finally {
        await f.close();
      }
      aus.add(StiftDatei(n, await e.length(), kopf));
    }
    return aus;
  }

  @override
  Future<List<String>> firmwareDateien() async => [
        await for (final e in Directory(ort).list(followLinks: false))
          if (e is File && e.path.toLowerCase().endsWith('.upd')) p.basename(e.path),
      ];

  @override
  Future<void> hin(File quelle, String name, Fortschritt f) async {
    final ziel = _datei(name), teil = File('${ziel.path}.part');
    try {
      await _kopieren(quelle, teil, f);
      await teil.rename(ziel.path);
    } catch (_) {
      if (await teil.exists()) await teil.delete();
      rethrow;
    }
  }

  @override
  Future<void> weg(String name, File ziel, Fortschritt f) => _kopieren(_datei(name), ziel, f);

  @override
  Future<Uint8List> lies(String name, int ab, int anzahl) async {
    final f = await _datei(name).open();
    try {
      await f.setPosition(ab);
      return _ganz(await f.read(anzahl), anzahl);
    } finally {
      await f.close();
    }
  }

  @override
  Future<void> loeschen(String name) => _datei(name).delete();

  @override
  Future<bool> auswerfen() async {
    final befehle = Platform.isMacOS
        ? [['diskutil', 'eject', ort]]
        : [['gio', 'mount', '-e', ort], ['gio', 'mount', '-u', ort], ['umount', ort]];
    for (final b in befehle) {
      try {
        if ((await Process.run(b.first, b.sublist(1))).exitCode == 0) return true;
      } catch (_) {}
    }
    return false;
  }
}

Future<void> _kopieren(File von, File nach, Fortschritt f) async {
  final soll = await von.length();
  final a = await von.open(), b = await nach.open(mode: FileMode.write);
  var n = 0;
  try {
    while (true) {
      final t = await a.read(1 << 18);
      if (t.isEmpty) break;
      await b.writeFrom(t);
      n += t.length;
      if (n % (1 << 20) < t.length) await b.flush();
      f(n);
    }
    await b.flush();
  } finally {
    await a.close();
    await b.close();
  }
  if (n != soll || await nach.length() != soll) throw GmeFehler('Beim Kopieren ging etwas verloren.');
}

Uint8List _ganz(Uint8List? b, int anzahl) {
  if (b == null || b.length != anzahl) throw GmeFehler('Die Datei ist unvollständig oder beschädigt.');
  return b;
}

const kanal = MethodChannel('ttalternativ/platform');

/// Android: Ordnerfreigabe über das System (Storage Access Framework).
class AndroidStift implements Stift {
  AndroidStift(this.ort);
  @override
  final String ort;
  static Fortschritt? _fortschritt;

  static void einrichten() {
    kanal.setMethodCallHandler((a) async {
      if (a.method == 'fortschritt') _fortschritt?.call(a.arguments as int);
    });
  }

  static Future<AndroidStift?> gemerkt() async {
    final u = await kanal.invokeMethod<String>('stiftGemerkt');
    return u == null ? null : AndroidStift(u);
  }

  static Future<AndroidStift?> waehlen() async {
    final u = await kanal.invokeMethod<String>('stiftWaehlen');
    return u == null ? null : AndroidStift(u);
  }

  Future<T?> _ruf<T>(String m, [Map<String, Object?> a = const {}]) => kanal.invokeMethod<T>(m, {'baum': ort, ...a});

  @override
  Future<bool> da() async => await _ruf<bool>('da') ?? false;

  @override
  Future<StiftInfo> info() async {
    final platz = await _ruf<List<Object?>>('platz') ?? const [0, 0];
    final b = await _ruf<Uint8List>('lies', {'name': '.tiptoi.log', 'bytes': 64});
    return StiftInfo.lesen(b ?? Uint8List(0), platz[0]! as int, platz[1]! as int);
  }

  @override
  Future<List<int>> angetippt() async => merkzettelLesen(await _ruf<Uint8List>('lies', {'name': merkzettel, 'bytes': 8192}) ?? const []);

  @override
  Future<void> angetipptSetzen(List<int> nummern) => _ruf<void>('merkzettel', {'name': merkzettel, 'daten': merkzettelBytes(nummern)});

  Future<List<(String, int)>> _alle() async => [
        for (final e in await _ruf<List<Object?>>('liste') ?? const [])
          ((e! as Map)['name'] as String, (e as Map)['groesse'] as int),
      ];

  @override
  Future<List<StiftDatei>> liste() async {
    final aus = <StiftDatei>[];
    for (final (n, g) in await _alle()) {
      if (n.startsWith('.') || !n.toLowerCase().endsWith('.gme')) continue;
      GmeKopf? k;
      try {
        k = GmeKopf.lesen((await _ruf<Uint8List>('lies', {'name': n, 'bytes': 0x60}))!);
      } catch (_) {}
      aus.add(StiftDatei(n, g, k));
    }
    return aus;
  }

  @override
  Future<List<String>> firmwareDateien() async =>
      [for (final (n, _) in await _alle()) if (n.toLowerCase().endsWith('.upd')) n];

  @override
  Future<void> hin(File quelle, String name, Fortschritt f) async {
    _fortschritt = f;
    await _ruf<void>('hin', {'name': sichererName(name), 'pfad': quelle.path});
  }

  @override
  Future<void> weg(String name, File ziel, Fortschritt f) async {
    _fortschritt = f;
    await _ruf<void>('weg', {'name': sichererName(name), 'pfad': ziel.path});
  }

  @override
  Future<Uint8List> lies(String name, int ab, int anzahl) async =>
      _ganz(await _ruf<Uint8List>('lies', {'name': sichererName(name), 'ab': ab, 'bytes': anzahl}), anzahl);

  @override
  Future<void> loeschen(String name) => _ruf<void>('loeschen', {'name': sichererName(name)});

  @override
  Future<bool> auswerfen() async => await kanal.invokeMethod<bool>('speicherEinstellungen') ?? false;
}
