import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import '../kern/gme.dart';
import '../kern/wav.dart';

/// Abspielen und Umwandeln. Die Tonausgabe startet erst beim ersten Bedarf.
class Ton extends ChangeNotifier {
  Ton._();
  static final instanz = Ton._();
  final _s = SoLoud.instance;
  AudioSource? _quelle;
  String? laeuft;

  Future<void> _bereit() async {
    if (!_s.isInitialized) await _s.init();
  }

  Future<void> spiele(String kennung, String name, Uint8List daten) async {
    await stopp();
    await _bereit();
    final q = await _s.loadMem(name, daten);
    _quelle = q;
    laeuft = kennung;
    notifyListeners();
    q.allInstancesFinished.first.then((_) {
      if (_quelle == q) stopp();
    }, onError: (_) {});
    _s.play(q);
  }

  Future<void> stopp() async {
    final q = _quelle;
    _quelle = null;
    laeuft = null;
    notifyListeners();
    if (q != null) await _s.disposeSource(q);
  }

  /// Wandelt MP3, OGG, FLAC oder WAV in das Tonformat des Stifts.
  Future<Uint8List> fuerStift(String pfad, void Function(double) fortschritt) async {
    await _bereit();
    final daten = await File(pfad).readAsBytes();
    final q = await _s.loadMem(pfad, daten);
    final double dauer;
    try {
      dauer = _s.getLength(q).inMicroseconds / 1e6;
    } finally {
      await _s.disposeSource(q);
    }
    if (dauer <= 0) throw GmeFehler('Diese Datei enthält keinen lesbaren Ton.');
    final aus = AdpcmSchreiber();
    const stueck = 30.0;
    for (var t = 0.0; t < dauer; t += stueck) {
      final ende = t + stueck < dauer ? t + stueck : dauer;
      final n = ((ende - t) * 2 * stiftRate).round() & ~1;
      if (n < 2) break;
      final x = await _s.readSamplesFromMem(daten, n, startTime: t, endTime: ende);
      aus.gib(await compute(halbieren, x));
      fortschritt(ende / dauer);
    }
    return aus.fertig();
  }
}
