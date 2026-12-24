import 'dart:convert';

import 'netz.dart';
import 'speicher.dart';

/// Kurzbeschreibungen von der Produktseite des Herstellers, geholt beim
/// Öffnen der Einzelheiten und danach lokal gemerkt. Eingestellte Produkte
/// haben dort keine Seite mehr.
class Beschreibungen {
  Beschreibungen(this.speicher);
  final Speicher speicher;

  static String seite(String nr) => 'https://www.ravensburger.de/de-DE/pdp/$nr';

  /// Liefert Artikelnummer und Text oder null, wenn es keine gibt.
  Future<(String, String)?> hole(List<String> nummern) async {
    for (final nr in nummern) {
      var text = speicher.text(nr);
      if (text == null) {
        try {
          text = ausSeite(utf8.decode(await holeBytes(seite(nr)), allowMalformed: true), nr) ?? '';
        } on HttpFehler catch (e) {
          if (e.code != 404) rethrow;
          text = '';
        }
        speicher.merkeText(nr, text);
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
