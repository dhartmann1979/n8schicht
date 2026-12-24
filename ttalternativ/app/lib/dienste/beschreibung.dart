import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'netz.dart';

/// Kurzbeschreibungen von der Produktseite des Herstellers, geholt beim
/// Öffnen der Einzelheiten und danach lokal gemerkt. Eingestellte Produkte
/// haben dort keine Seite mehr.
class Beschreibungen {
  Beschreibungen(this.ablage);
  final Directory ablage;

  static String seite(String nr) => 'https://www.ravensburger.de/de-DE/pdp/$nr';

  /// Liefert Artikelnummer und Text oder null, wenn es keine gibt.
  Future<(String, String)?> hole(List<String> nummern) async {
    for (final nr in nummern) {
      final f = File(p.join(ablage.path, '$nr.txt'));
      String text;
      if (await f.exists()) {
        text = await f.readAsString();
      } else {
        text = ausSeite(utf8.decode(await holeBytes(seite(nr)), allowMalformed: true), nr) ?? '';
        await f.parent.create(recursive: true);
        await f.writeAsString(text);
      }
      if (text.isNotEmpty) return (nr, text);
    }
    return null;
  }

  static String? ausSeite(String html, String nr) {
    for (final m in RegExp(r'<script[^>]*ld\+json[^>]*>(.*?)</script>', dotAll: true).allMatches(html)) {
      try {
        final j = jsonDecode(m[1]!);
        for (final e in j is List ? j : [j]) {
          if (e is Map && e['@type'] == 'Product' && e['description'] is String && jsonEncode(e).contains(nr)) {
            return kuerzen(e['description'] as String);
          }
        }
      } catch (_) {}
    }
    return null;
  }

  /// Zwei, drei Sätze reichen: am Satzende nach höchstens [max] Zeichen.
  static String kuerzen(String s, [int max = 260]) {
    var t = s
        .replaceAll(RegExp('<[^>]+>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (t.length <= max) return t;
    t = t.substring(0, max);
    final satz = t.lastIndexOf(RegExp('[.!?] '));
    if (satz > 80) return t.substring(0, satz + 1);
    return '${t.substring(0, t.lastIndexOf(' '))} …';
  }
}
