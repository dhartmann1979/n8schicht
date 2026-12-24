/// Zwischenspeicher in SQLite: Katalogliste, Vorschaubilder, Beschreibungen
/// und Hörproben. Die Datei ist verschlüsselt. Alles darin lässt sich neu
/// laden; ist sie beschädigt, legt die App sie einfach neu an.
library;

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

class Speicher {
  Speicher._(this._db, this.pfad);
  final Database _db;
  final String pfad;

  /// Hörproben dürfen so viel Platz belegen; danach weichen die ältesten.
  static const hoechstensTon = 150 << 20;

  static Speicher oeffnen(Directory ablage) {
    final pfad = p.join(ablage.path, 'speicher.db');
    final schluessel = _schluessel(ablage);
    try {
      return _oeffne(pfad, schluessel);
    } on SqliteException {
      for (final e in ['', '-wal', '-shm']) {
        final f = File('$pfad$e');
        if (f.existsSync()) f.deleteSync();
      }
      return _oeffne(pfad, schluessel);
    }
  }

  static Speicher _oeffne(String pfad, String schluessel) {
    final db = sqlite3.open(pfad);
    try {
      if (db.select('PRAGMA cipher').isEmpty) throw StateError('SQLite ohne Verschlüsselung geladen.');
      db.execute("PRAGMA key = '$schluessel'");
      db.execute('PRAGMA journal_mode = WAL');
      db.execute('PRAGMA synchronous = NORMAL');
      db.execute('''
        CREATE TABLE IF NOT EXISTS listen(name TEXT PRIMARY KEY, inhalt TEXT NOT NULL, stand INTEGER NOT NULL);
        CREATE TABLE IF NOT EXISTS bilder(nummer TEXT PRIMARY KEY, daten BLOB, stand INTEGER NOT NULL);
        CREATE TABLE IF NOT EXISTS texte(nummer TEXT PRIMARY KEY, inhalt TEXT NOT NULL, stand INTEGER NOT NULL);
        CREATE TABLE IF NOT EXISTS verzeichnisse(datei TEXT PRIMARY KEY, version TEXT NOT NULL, daten BLOB NOT NULL);
        CREATE TABLE IF NOT EXISTS toene(datei TEXT NOT NULL, version TEXT NOT NULL, nr INTEGER NOT NULL,
          daten BLOB NOT NULL, gehoert INTEGER NOT NULL, PRIMARY KEY(datei, version, nr));
      ''');
      return Speicher._(db, pfad);
    } catch (_) {
      db.close();
      rethrow;
    }
  }

  /// Zufälliger Schlüssel, beim ersten Start erzeugt, nur für diesen Benutzer lesbar.
  static String _schluessel(Directory ablage) {
    final f = File(p.join(ablage.path, 'speicher.schluessel'));
    if (f.existsSync()) {
      final s = f.readAsStringSync().trim();
      if (RegExp(r'^[0-9a-f]{64}$').hasMatch(s)) return s;
    }
    final r = Random.secure();
    final s = [for (var i = 0; i < 32; i++) r.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
    f.writeAsStringSync('');
    if (!Platform.isAndroid) Process.runSync('chmod', ['600', f.path]);
    f.writeAsStringSync(s, flush: true);
    return s;
  }

  static int get _jetzt => DateTime.now().millisecondsSinceEpoch;
  static bool _aelter(int stand, int tage) => _jetzt - stand > tage * 86400000;

  // --------------------------------------------------------------- Listen
  (String, DateTime)? liste(String name) {
    final z = _db.select('SELECT inhalt, stand FROM listen WHERE name = ?', [name]).firstOrNull;
    return z == null ? null : (z['inhalt'] as String, DateTime.fromMillisecondsSinceEpoch(z['stand'] as int));
  }

  void merkeListe(String name, String inhalt) =>
      _db.execute('INSERT OR REPLACE INTO listen VALUES (?, ?, ?)', [name, inhalt, _jetzt]);

  // --------------------------------------------------------------- Bilder
  /// `bekannt` ohne Daten heißt: Der Server hat dazu kein Bild.
  ({bool bekannt, Uint8List? daten}) bild(String nummer) {
    final z = _db.select('SELECT daten, stand FROM bilder WHERE nummer = ?', [nummer]).firstOrNull;
    if (z == null) return (bekannt: false, daten: null);
    final d = z['daten'] as Uint8List?;
    return (bekannt: d != null || !_aelter(z['stand'] as int, 14), daten: d);
  }

  void merkeBild(String nummer, Uint8List? daten) =>
      _db.execute('INSERT OR REPLACE INTO bilder VALUES (?, ?, ?)', [nummer, daten, _jetzt]);

  // ---------------------------------------------------------------- Texte
  /// Leer heißt: Der Hersteller hat keine Beschreibung.
  String? text(String nummer) {
    final z = _db.select('SELECT inhalt, stand FROM texte WHERE nummer = ?', [nummer]).firstOrNull;
    if (z == null) return null;
    final t = z['inhalt'] as String;
    return _aelter(z['stand'] as int, t.isEmpty ? 14 : 180) ? null : t;
  }

  void merkeText(String nummer, String inhalt) =>
      _db.execute('INSERT OR REPLACE INTO texte VALUES (?, ?, ?)', [nummer, inhalt, _jetzt]);

  // ----------------------------------------------------------- Hörproben
  Uint8List? verzeichnis(String datei, String version) =>
      _db.select('SELECT daten FROM verzeichnisse WHERE datei = ? AND version = ?', [datei, version]).firstOrNull?['daten'] as Uint8List?;

  void merkeVerzeichnis(String datei, String version, Uint8List daten) {
    _db.execute('DELETE FROM toene WHERE datei = ? AND version <> ?', [datei, version]);
    _db.execute('INSERT OR REPLACE INTO verzeichnisse VALUES (?, ?, ?)', [datei, version, daten]);
  }

  List<int> gemerkteToene(String datei, String version) =>
      [for (final z in _db.select('SELECT nr FROM toene WHERE datei = ? AND version = ?', [datei, version])) z['nr'] as int];

  Uint8List? ton(String datei, String version, int nr) {
    final d = _db.select('SELECT daten FROM toene WHERE datei = ? AND version = ? AND nr = ?', [datei, version, nr]).firstOrNull?['daten'] as Uint8List?;
    if (d != null) _db.execute('UPDATE toene SET gehoert = ? WHERE datei = ? AND version = ? AND nr = ?', [_jetzt, datei, version, nr]);
    return d;
  }

  void merkeTon(String datei, String version, int nr, Uint8List daten, {int hoechstens = hoechstensTon}) {
    _db.execute('INSERT OR REPLACE INTO toene VALUES (?, ?, ?, ?, ?)', [datei, version, nr, daten, _jetzt]);
    var zuviel = (_db.select('SELECT coalesce(sum(length(daten)), 0) AS s FROM toene').first['s'] as int) - hoechstens;
    if (zuviel <= 0) return;
    for (final z in _db.select('SELECT rowid AS r, length(daten) AS l FROM toene ORDER BY gehoert, rowid')) {
      if (zuviel <= 0) break;
      _db.execute('DELETE FROM toene WHERE rowid = ?', [z['r']]);
      zuviel -= z['l'] as int;
    }
  }

  // ---------------------------------------------------------- Verwaltung
  int get groesse => [
    for (final e in ['', '-wal']) File('$pfad$e'),
  ].fold(0, (s, f) => s + (f.existsSync() ? f.lengthSync() : 0));

  /// Leert alles bis auf die Katalogliste, damit die App offline nutzbar bleibt.
  void leeren() {
    _db.execute('DELETE FROM bilder; DELETE FROM texte; DELETE FROM verzeichnisse; DELETE FROM toene;');
    _db.execute('VACUUM');
    _db.execute('PRAGMA wal_checkpoint(TRUNCATE)');
  }

  void schliessen() => _db.close();
}
