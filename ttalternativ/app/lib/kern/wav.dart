/// Ton für den Stift: Mono, 22050 Hz, IMA-ADPCM in WAV. So liegt auch Ton in
/// Originaldateien vor; eine Minute braucht rund 0,65 MB.
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

const stiftRate = 22050;

const _schritt = [
  7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, //
  118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, //
  1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, //
  6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767,
];
const _index = [-1, -1, -1, -1, 2, 4, 6, 8];

/// Tiefpass und Halbierung der Abtastrate (44100 → 22050).
Float32List halbieren(Float32List x) {
  const n = 31, m = n ~/ 2;
  final h = List<double>.generate(n, (i) {
    final k = i - m;
    final sinc = k == 0 ? 0.46 : math.sin(math.pi * 0.46 * k) / (math.pi * k);
    return sinc * (0.54 - 0.46 * math.cos(2 * math.pi * i / (n - 1)));
  });
  final summe = h.reduce((a, b) => a + b);
  final aus = Float32List(x.length ~/ 2);
  for (var i = 0; i < aus.length; i++) {
    var s = 0.0;
    for (var j = 0; j < n; j++) {
      // Am Rand den letzten Wert halten: sonst knackt es zwischen zwei Stücken
      s += x[(2 * i + j - m).clamp(0, x.length - 1)] * h[j];
    }
    aus[i] = s / summe;
  }
  return aus;
}

class AdpcmSchreiber {
  static const _block = 512, _jeBlock = (_block - 4) * 2 + 1;
  final _aus = BytesBuilder();
  final _rest = <int>[];
  int _proben = 0, _idx = 0;

  void gib(Float32List x) {
    for (final v in x) {
      _rest.add((v * 32767).round().clamp(-32768, 32767));
      if (_rest.length == _jeBlock) _schreibe();
    }
  }

  void _schreibe() {
    _proben += _rest.length;
    while (_rest.length < _jeBlock) {
      _rest.add(0);
    }
    final b = Uint8List(_block);
    var wert = _rest[0];
    b[0] = wert & 0xff;
    b[1] = wert >> 8 & 0xff;
    b[2] = _idx;
    for (var i = 1; i < _jeBlock; i++) {
      final st = _schritt[_idx];
      var d = _rest[i] - wert, c = 0;
      if (d < 0) {
        c = 8;
        d = -d;
      }
      var delta = st >> 3, s = st;
      for (final bit in const [4, 2, 1]) {
        if (d >= s) {
          c |= bit;
          d -= s;
          delta += s;
        }
        s >>= 1;
      }
      wert = (c & 8 != 0 ? wert - delta : wert + delta).clamp(-32768, 32767);
      _idx = (_idx + _index[c & 7]).clamp(0, 88);
      final n = i - 1;
      b[4 + (n >> 1)] |= n.isEven ? c : c << 4;
    }
    _aus.add(b);
    _rest.clear();
  }

  Uint8List fertig() {
    if (_rest.isNotEmpty) _schreibe();
    final daten = _aus.takeBytes();
    final k = ByteData(60);
    void t(int o, String s) => ascii.encode(s).asMap().forEach((i, c) => k.setUint8(o + i, c));
    void u32(int o, int v) => k.setUint32(o, v, Endian.little);
    void u16(int o, int v) => k.setUint16(o, v, Endian.little);
    t(0, 'RIFF');
    u32(4, 52 + daten.length);
    t(8, 'WAVEfmt ');
    u32(16, 20);
    u16(20, 0x11);
    u16(22, 1);
    u32(24, stiftRate);
    u32(28, stiftRate * _block ~/ _jeBlock);
    u16(32, _block);
    u16(34, 4);
    u16(36, 2);
    u16(38, _jeBlock);
    t(40, 'fact');
    u32(44, 4);
    u32(48, _proben);
    t(52, 'data');
    u32(56, daten.length);
    return Uint8List(60 + daten.length)
      ..setAll(0, k.buffer.asUint8List())
      ..setAll(60, daten);
  }
}
