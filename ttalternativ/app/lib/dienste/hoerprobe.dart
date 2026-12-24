import 'dart:math';

import 'package:flutter/foundation.dart';

import '../kern/gme.dart';
import 'katalog.dart';
import 'netz.dart';
import 'speicher.dart';
import 'stift.dart';
import 'ton.dart';

/// Reinhören: spielt einen zufälligen, größeren Ton. Geladen wird nur dieser
/// eine Ausschnitt, nicht die ganze Datei.
class Hoerprobe extends ChangeNotifier {
  Hoerprobe(this.speicher) {
    Ton.instanz.addListener(notifyListeners);
  }
  final Speicher speicher;
  final _zufall = Random();
  final _zuletzt = <String, int>{};
  String? _laedt;
  int _auftrag = 0;

  bool laedt(String kennung) => _laedt == kennung;
  bool spielt(String kennung) => Ton.instanz.laeuft == kennung;

  @override
  void dispose() {
    Ton.instanz.removeListener(notifyListeners);
    super.dispose();
  }

  Future<void> stopp() async {
    _auftrag++;
    _laedt = null;
    await Ton.instanz.stopp();
  }

  /// Aus dem Katalog; jeder gehörte Ton bleibt im Zwischenspeicher.
  Future<void> katalog(KatalogDatei d) => _umschalten('k:${d.name}', () async {
    final datei = d.name.toLowerCase();
    try {
      final v = await _verzeichnis(d, datei);
      return await _waehle('k:${d.name}', v, (i) async {
        final da = speicher.ton(datei, d.version, i);
        if (da != null) return da;
        final m = v.medien[i];
        final t = GmeVerzeichnis.entschluesseln(await holeBereich(d.url, m.start, m.laenge));
        if (artVon(t) == 'ogg') speicher.merkeTon(datei, d.version, i, t);
        return t;
      });
    } catch (_) {
      // Ohne Netz: etwas schon Gehörtes ist besser als nichts
      final da = speicher.gemerkteToene(datei, d.version);
      if (da.isEmpty) rethrow;
      return speicher.ton(datei, d.version, da[_zufall.nextInt(da.length)])!;
    }
  });

  Future<GmeVerzeichnis> _verzeichnis(KatalogDatei d, String datei) async {
    final da = speicher.verzeichnis(datei, d.version);
    if (da != null) return GmeVerzeichnis.ausBytes(da);
    return _holt[datei] ??= () async {
      final v = await GmeVerzeichnis.lesen(d.groesse > 0 ? d.groesse : 1 << 31, (ab, n) => holeBereich(d.url, ab, n));
      speicher.merkeVerzeichnis(datei, d.version, v.alsBytes());
      return v;
    }().whenComplete(() {
      _holt.remove(datei);
    });
  }

  final _holt = <String, Future<GmeVerzeichnis>>{};

  /// Beim Öffnen der Einzelheiten schon die Tontabelle holen (wenige kB).
  void vorbereiten(Iterable<KatalogDatei> dateien) {
    for (final d in dateien.take(2)) {
      _verzeichnis(d, d.name.toLowerCase()).then((_) {}, onError: (_) {});
    }
  }

  /// Direkt vom Stift, ohne Zwischenspeicher.
  Future<void> stift(Stift s, String name, int groesse) => _umschalten('s:$name', () async {
    final v = await GmeVerzeichnis.lesen(groesse, (ab, n) => s.lies(name, ab, n));
    return _waehle('s:$name', v, (i) async {
      final m = v.medien[i];
      return GmeVerzeichnis.entschluesseln(await s.lies(name, m.start, m.laenge));
    });
  });

  Future<Uint8List> _waehle(String kennung, GmeVerzeichnis v, Future<Uint8List> Function(int) hole) async {
    final auswahl = v.groessere()..shuffle(_zufall);
    if (auswahl.isEmpty) throw GmeFehler('In dieser Datei ist kein Ton zu finden.');
    // Nicht zweimal hintereinander dasselbe
    if (auswahl.length > 1 && auswahl.first == _zuletzt[kennung]) auswahl.add(auswahl.removeAt(0));
    Uint8List? ersatz;
    for (final i in auswahl.take(4)) {
      final t = await hole(i);
      final art = artVon(t);
      if (art == 'ogg') {
        _zuletzt[kennung] = i;
        return t;
      }
      if (art != 'bin') ersatz ??= t;
    }
    if (ersatz == null) throw GmeFehler('Dieser Ton lässt sich nicht abspielen.');
    return ersatz; // Sehr alte Dateien und eigene Alben enthalten WAV
  }

  Future<void> _umschalten(String kennung, Future<Uint8List> Function() hole) async {
    final aus = laedt(kennung) || spielt(kennung);
    await stopp();
    if (aus) {
      notifyListeners();
      return;
    }
    final nr = _auftrag;
    _laedt = kennung;
    notifyListeners();
    try {
      final t = await hole();
      if (nr != _auftrag) return; // inzwischen gestoppt oder etwas anderes gewählt
      await Ton.instanz.spiele(kennung, 'probe-$nr.${artVon(t)}', t);
      if (nr != _auftrag) await Ton.instanz.stopp();
    } catch (_) {
      if (nr == _auftrag) rethrow;
    } finally {
      if (nr == _auftrag) {
        _laedt = null;
        notifyListeners();
      }
    }
  }
}
