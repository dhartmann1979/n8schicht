import 'dart:async';
import 'dart:typed_data';

import 'netz.dart';
import 'speicher.dart';

/// Vorschaubilder: einmal geladen, danach aus dem Zwischenspeicher.
class Bilder {
  Bilder(this.speicher, {this.lader = holeBytes});
  final Speicher speicher;
  final Future<Uint8List> Function(String url) lader;
  final _laufend = <String, Future<Uint8List?>>{};
  final _schlange = <Completer<void>>[];
  int _aktiv = 0;
  bool _laedtVor = false;

  Uint8List? sofort(String nr) => speicher.bild(nr).daten;

  Future<Uint8List?> hole(List<String> nummern) async {
    for (final n in nummern) {
      final d = await (_laufend[n] ??= _lade(n).whenComplete(() {
        // Block statt Pfeil: Sonst wartet das Future auf sich selbst.
        _laufend.remove(n);
      }));
      if (d != null) return d;
    }
    return null;
  }

  Future<Uint8List?> _lade(String nr) async {
    final da = speicher.bild(nr);
    if (da.bekannt) return da.daten;
    if (_aktiv >= 10) {
      final c = Completer<void>();
      _schlange.add(c);
      await c.future;
    }
    _aktiv++;
    try {
      final d = await lader('https://ravensburger.cloud/images/produktseiten/500/$nr.jpg');
      speicher.merkeBild(nr, d);
      return d;
    } on HttpFehler catch (e) {
      if (e.code == 404 || e.code == 403) speicher.merkeBild(nr, null);
      return null;
    } catch (_) {
      return null; // kein Netz: beim nächsten Mal wieder versuchen
    } finally {
      _aktiv--;
      if (_schlange.isNotEmpty) _schlange.removeAt(0).complete();
    }
  }

  /// Holt die übrigen Bilder nach und nach, damit der Katalog auch offline
  /// vollständig ist. Bricht ab, wenn mehrmals hintereinander nichts kommt.
  Future<void> vorladen(Iterable<List<String>> produkte) async {
    if (_laedtVor) return;
    _laedtVor = true;
    var fehler = 0;
    try {
      for (final n in produkte.toList()) {
        if (n.isEmpty || n.any((x) => speicher.bild(x).daten != null)) continue;
        await hole(n);
        fehler = speicher.bild(n.first).bekannt ? 0 : fehler + 1;
        if (fehler == 5) return;
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
    } finally {
      _laedtVor = false;
    }
  }
}
