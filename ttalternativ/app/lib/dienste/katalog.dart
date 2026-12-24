/// Katalog: Titel, Nummern und Kategorien liegen der App bei. Adressen,
/// Versionen und Größen kommen live aus der Liste von Ravensburger.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'netz.dart';

const katalogCsv = 'https://cdn.ravensburger.de/db/tiptoi2.csv';
const katalogCsvAlt = 'https://cdn.ravensburger.de/db/tiptoi.csv';

class KatalogDatei {
  KatalogDatei(this.produktId, this.version, this.url, this.name, this.groesse);
  final int produktId, groesse;
  final String version, url, name;
}

class Produkt {
  Produkt(this.titel, this.nummern, this.kategorie, this.dateien);
  final String titel, kategorie;
  final List<String> nummern;
  final List<KatalogDatei> dateien;

  late final String id = '${nummern.join('+')}|$titel|${dateien.map((d) => d.name).join('+')}';
  /// Für kleine Karten: ohne den Namen der Reihe, den das Bild ohnehin zeigt.
  late final String kurz = () {
    final s = titel.replaceFirst(
      RegExp(r'^(Wieso\? Weshalb\? Warum\?|Abenteuer Großwerden:|Adventskalender|Puzzle für kleine Entdecker:|Lern mit mir!|Suchen und Entdecken:?)\s*(?=\S)'),
      '',
    );
    return s[0].toUpperCase() + s.substring(1);
  }();
  late final int groesse = dateien.fold(0, (s, d) => s + d.groesse);
  late final String suche = '$titel $kategorie ${nummern.join(' ')} ${dateien.map((d) => d.name.replaceAll('_', ' ')).join(' ')}'.toLowerCase();
}

class FirmwareAngebot {
  FirmwareAngebot(this.version, this.summe, this.url, this.groesse);
  final String version, url;
  final int summe;
  final int? groesse;
  String get dateiname => Uri.parse(url).pathSegments.last;
}

class CsvInhalt {
  CsvInhalt(this.dateien, this.firmware);
  final Map<String, KatalogDatei> dateien;
  final FirmwareAngebot? firmware;

  static CsvInhalt lesen(String text) {
    final z = const LineSplitter().convert(text);
    if (z.length < 4 || !z[0].startsWith('CSV file version')) throw 'Die Liste von Ravensburger hat ein neues Format.';
    final f = z[1].split(',');
    FirmwareAngebot? fw;
    if (f.length >= 4 && f[3].startsWith('https://')) {
      fw = FirmwareAngebot(f[1], int.tryParse(f[2]) ?? -1, f[3], f.length > 4 ? int.tryParse(f[4]) : null);
    }
    final aus = <String, KatalogDatei>{};
    for (final l in z.skip(3)) {
      final t = l.split(',');
      if (t.length < 4) continue;
      final id = int.tryParse(t[0]);
      final u = Uri.tryParse(t[2]);
      if (id == null || u == null || u.pathSegments.isEmpty) continue;
      final n = u.pathSegments.last;
      if (!n.toLowerCase().endsWith('.gme')) continue;
      aus[n.toLowerCase()] = KatalogDatei(id, t[1], t[2], n, t.length > 4 ? int.tryParse(t[4]) ?? 0 : 0);
    }
    if (aus.length < 20) throw 'Die Liste von Ravensburger ist unvollständig.';
    return CsvInhalt(aus, fw);
  }
}

class Katalog {
  Katalog(this.produkte, this.firmware, this.stand, this.live);
  final List<Produkt> produkte;
  final List<FirmwareAngebot> firmware;
  final DateTime stand;
  final bool live;

  late final Map<String, (Produkt, KatalogDatei)> nachDatei = {
    for (final x in produkte.reversed)
      for (final d in x.dateien) d.name.toLowerCase(): (x, d),
  };

  /// Die größten Rubriken zuerst, Sammelrubrik am Schluss.
  late final List<String> kategorien = () {
    final n = <String, int>{};
    for (final x in produkte) {
      n[x.kategorie] = (n[x.kategorie] ?? 0) + 1;
    }
    n[_rest] = n.containsKey(_rest) ? 0 : -1;
    return n.keys.where((k) => n[k]! >= 0).toList()..sort((a, b) => n[b]!.compareTo(n[a]!));
  }();

  static const _rest = 'Weitere';

  static List<Produkt> zusammenstellen(List<Object?> beilage, CsvInhalt csv) {
    final produkte = <Produkt>[];
    final offen = {...csv.dateien};
    for (final e in beilage.cast<Map<String, Object?>>()) {
      final d = [
        for (final n in (e['dateien']! as List).cast<String>())
          ?csv.dateien[n.toLowerCase()],
      ];
      if (d.isEmpty) continue;
      for (final k in d) {
        offen.remove(k.name.toLowerCase());
      }
      produkte.add(Produkt(e['titel']! as String, (e['nummern']! as List).cast<String>(), e['kategorie']! as String, d));
    }
    for (final k in offen.values) {
      if (k.produktId == 14999) continue; // Verwaltungsdatei des Stifts, kein Produkt
      produkte.add(Produkt(p.basenameWithoutExtension(k.name).replaceAll(RegExp('[_ ]+'), ' ').replaceAllMapped(RegExp(r'([a-zäöüß])(\d{4})$'), (m) => '${m[1]} ${m[2]}').trim(), const [], _rest, [k]));
    }
    return produkte..sort((a, b) => a.titel.toLowerCase().compareTo(b.titel.toLowerCase()));
  }

  static Future<Katalog> laden(Directory ablage) async {
    final beilage = jsonDecode(await rootBundle.loadString('assets/katalog.json')) as List;
    final a = File(p.join(ablage.path, 'tiptoi2.csv')), b = File(p.join(ablage.path, 'tiptoi.csv'));
    var live = true;
    try {
      final t = await holeCsv(katalogCsv);
      CsvInhalt.lesen(t);
      await a.writeAsString(t, encoding: latin1);
      try {
        await b.writeAsString(await holeCsv(katalogCsvAlt), encoding: latin1);
      } catch (_) {} // nur für die Firmware der dritten Generation
    } catch (_) {
      if (!await a.exists()) rethrow;
      live = false;
    }
    final neu = CsvInhalt.lesen(await a.readAsString(encoding: latin1));
    CsvInhalt? alt;
    try {
      alt = CsvInhalt.lesen(await b.readAsString(encoding: latin1));
    } catch (_) {}
    return Katalog(zusammenstellen(beilage, neu), [?neu.firmware, ?alt?.firmware], await a.lastModified(), live);
  }
}
