import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'netz.dart';

/// Vorschaubilder: einmal geladen, dann vom eigenen Speicher.
class Bilder {
  Bilder(this.ablage);
  final Directory ablage;
  final _laufend = <String, Future<File?>>{};
  final _fehlt = <String>{};
  final _schlange = <Completer<void>>[];
  int _aktiv = 0;

  File _datei(String nr) => File(p.join(ablage.path, '$nr.jpg'));
  File? sofort(String nr) => _datei(nr).existsSync() ? _datei(nr) : null;

  Future<File?> hole(List<String> nummern) async {
    for (final n in nummern) {
      final f = await (_laufend[n] ??= _lade(n).whenComplete(() => _laufend.remove(n)));
      if (f != null) return f;
    }
    return null;
  }

  Future<File?> _lade(String nr) async {
    final f = _datei(nr);
    if (await f.exists()) return f;
    if (_fehlt.contains(nr)) return null;
    if (_aktiv >= 10) {
      final c = Completer<void>();
      _schlange.add(c);
      await c.future;
    }
    _aktiv++;
    try {
      await ladeDatei('https://ravensburger.cloud/images/produktseiten/500/$nr.jpg', f);
      return f;
    } catch (_) {
      _fehlt.add(nr);
      return null;
    } finally {
      _aktiv--;
      if (_schlange.isNotEmpty) _schlange.removeAt(0).complete();
    }
  }
}
