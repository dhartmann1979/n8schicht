/// Der eine Zustand der App: Katalog, Stift, Auswahl und laufende Aufträge.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../kern/gme.dart';
import 'beschreibung.dart';
import 'bilder.dart';
import 'firmware.dart';
import 'hoerprobe.dart';
import 'katalog.dart';
import 'netz.dart';
import 'speicher.dart';
import 'stift.dart';

enum Lage { fehlt, teilweise, update, drauf }

enum Schritt { wartet, laedt, kopiert, fertig, fehler }

class Auftrag {
  Auftrag(this.name, this.titel, this.groesse, {this.url, this.quelle, this.produktId, this.angetippt = false});

  /// Kam vom Merkzettel des Stifts, nicht aus der Auswahl in der App.
  final bool angetippt;

  /// Ersetzt eine ältere Fassung.
  bool ersetzt = false;
  final String name, titel;
  final int groesse;
  final String? url;
  final File? quelle;
  final int? produktId;
  Schritt schritt = Schritt.wartet;
  double anteil = 0;
  String? fehler;
}

/// Was eine Übertragung gebracht hat.
class Bericht {
  Bericht(this.auftraege, this.dauer, this.frei);
  final List<Auftrag> auftraege;
  final Duration dauer;
  final int frei;

  List<Auftrag> get fertig => [for (final a in auftraege) if (a.schritt == Schritt.fertig) a];
  List<Auftrag> get fehler => [for (final a in auftraege) if (a.schritt == Schritt.fehler) a];
  int get bytes => fertig.fold(0, (s, a) => s + a.groesse);

  String get kopf {
    final neu = fertig.where((a) => !a.ersetzt).length, alt = fertig.length - neu;
    if (fertig.isEmpty) return 'Nichts übertragen';
    return [if (neu > 0) '$neu ${neu == 1 ? 'neuer Titel' : 'neue Titel'}', if (alt > 0) '$alt aktualisiert'].join(', ');
  }

  String get zeile {
    final s = dauer.inSeconds;
    final zeit = s < 60 ? '$s Sekunden' : '${s ~/ 60}:${'${s % 60}'.padLeft(2, '0')} Minuten';
    return [if (fertig.isNotEmpty) '${groesse(bytes)} in $zeit', if (frei > 0) 'noch ${groesse(frei)} frei'].join(' · ');
  }
}

class Zentrale extends ChangeNotifier {
  Zentrale(this.ablage, this.speicher) : bilder = Bilder(speicher), texte = Beschreibungen(speicher), probe = Hoerprobe(speicher);
  final Speicher speicher;
  final Hoerprobe probe;
  final Beschreibungen texte;
  final Directory ablage;
  final Bilder bilder;

  static Future<Zentrale> starten() async {
    final d = Platform.environment['TT_ABLAGE'];
    final a = d != null ? Directory(d) : await getApplicationSupportDirectory();
    await a.create(recursive: true);
    // Ablage der Version 0.1.0; steckt jetzt in der Datenbank
    for (final n in ['bilder', 'texte', 'hoeren', 'tiptoi.csv', 'tiptoi2.csv']) {
      File(p.join(a.path, n)).delete(recursive: true).ignore();
    }
    final z = Zentrale(a, Speicher.oeffnen(a));
    try {
      final j = jsonDecode(await z._einstellungen.readAsString()) as Map<String, Object?>;
      z.autoUpdate = j['autoUpdate'] as bool? ?? true;
      z.autoHolen = j['autoHolen'] as bool? ?? true;
      z.rechteGezeigt = j['rechteGezeigt'] as bool? ?? false;
      z._ordner = j['ordner'] as String?;
    } catch (_) {}
    if (Platform.isAndroid) AndroidStift.einrichten();
    unawaited(z.katalogLaden());
    unawaited(z.stiftSuchen());
    z._uhr = Timer.periodic(const Duration(seconds: 3), (_) => z.stiftSuchen());
    return z;
  }

  // ------------------------------------------------------- Einstellungen
  File get _einstellungen => File(p.join(ablage.path, 'einstellungen.json'));
  bool autoUpdate = true;

  /// Bücher laden, die mit dem Stift angetippt wurden und noch fehlen.
  bool autoHolen = true;

  /// Android zeigt den Berechtigungscheck beim ersten Start von selbst.
  bool rechteGezeigt = false;
  String? _ordner;
  Timer? _uhr;

  Future<void> merken() async {
    await _einstellungen.writeAsString(jsonEncode({'autoUpdate': autoUpdate, 'autoHolen': autoHolen, 'ordner': _ordner, 'rechteGezeigt': rechteGezeigt}));
    notifyListeners();
  }

  @override
  void dispose() {
    _uhr?.cancel();
    super.dispose();
  }

  // ------------------------------------------------------------- Katalog
  Katalog? katalog;
  String? katalogFehler;

  Future<void> katalogLaden() async {
    katalogFehler = null;
    notifyListeners();
    try {
      katalog = await Katalog.laden(speicher);
      _holeAngetippte();
      unawaited(bilder.vorladen(katalog!.produkte.map((x) => x.nummern)));
    } catch (e) {
      katalogFehler = klartext(e);
    }
    notifyListeners();
  }

  // --------------------------------------------------------------- Stift
  Stift? stift;
  StiftInfo info = const StiftInfo();
  Map<String, StiftDatei> inhalt = {};
  List<String> wartendeFirmware = [];
  bool _sucht = false;

  /// Läuft etwas auf dem Stift, darf er nicht abgezogen werden.
  bool get beschaeftigt => laeuft || firmwareText != null || sperre != null;
  String? sperre;

  bool _wach = false;

  @override
  void notifyListeners() {
    if (Platform.isAndroid && beschaeftigt != _wach) {
      _wach = beschaeftigt;
      kanal.invokeMethod<void>('wach', _wach).ignore();
    }
    super.notifyListeners();
  }

  Future<void> stiftSuchen() async {
    if (_sucht || beschaeftigt) return;
    _sucht = true;
    try {
      final s = stift;
      if (s != null) {
        if (await s.da()) return;
        stift = null;
        inhalt = {};
        info = const StiftInfo();
        wartendeFirmware = [];
        angetippt = [];
        _versucht.clear();
        notifyListeners();
      }
      Stift? neu = Platform.isAndroid ? await AndroidStift.gemerkt() : await LaufwerkStift.suchen();
      if (neu == null && !Platform.isAndroid && _ordner != null) {
        final o = LaufwerkStift(_ordner!);
        if (await o.da()) neu = o;
      }
      if (neu != null && await neu.da()) await verbinden(neu);
    } catch (_) {
      // Beim Anstecken ist das Laufwerk kurz halb da; der nächste Takt klärt es.
    } finally {
      _sucht = false;
    }
  }

  Future<void> verbinden(Stift s) async {
    stift = s;
    if (s is LaufwerkStift) _ordner = s.ort;
    await stiftLesen();
    _holeAngetippte();
  }

  /// Mit dem Stift angetippt, aber noch nicht darauf.
  List<int> angetippt = [];
  final _versucht = <int>{};

  List<(Produkt, KatalogDatei)> angetippteDateien() {
    final n = angetippt.toSet(), gesehen = <String>{};
    return [
      for (final x in katalog?.produkte ?? const <Produkt>[])
        for (final d in x.dateien)
          if (n.contains(d.produktId) && !inhalt.containsKey(d.name.toLowerCase()) && gesehen.add(d.name.toLowerCase())) (x, d),
    ];
  }

  /// Je Anstecken höchstens ein Versuch pro Buch, damit nichts in Schleife läuft.
  void _holeAngetippte() {
    if (!autoHolen || katalog == null || stift == null) return;
    final neu = angetippteDateien().where((e) => !_versucht.contains(e.$2.produktId)).toList();
    if (neu.isNotEmpty) angetippteLaden(neu);
  }

  void angetippteLaden([List<(Produkt, KatalogDatei)>? welche]) {
    final l = welche ?? angetippteDateien();
    _versucht.addAll(l.map((e) => e.$2.produktId));
    _einreihen([for (final (x, d) in l) Auftrag(d.name, x.titel, d.groesse, url: d.url, produktId: d.produktId, angetippt: true)]);
  }

  Future<void> stiftLesen() async {
    final s = stift;
    if (s == null) return;
    info = await s.info();
    inhalt = {for (final d in await s.liste()) d.name.toLowerCase(): d};
    wartendeFirmware = await s.firmwareDateien();
    try {
      final zettel = await s.angetippt();
      final da = {for (final d in inhalt.values) ?d.kopf?.produktId};
      angetippt = zettel.where((n) => !da.contains(n)).toList();
      // Erledigtes vom Zettel streichen
      if (angetippt.length != zettel.length && firmwareText == null) await s.angetipptSetzen(angetippt);
    } catch (_) {
      angetippt = []; // Ältere Stifte führen keinen Merkzettel
    }
    notifyListeners();
  }

  /// Führt etwas auf dem Stift aus und liest ihn danach neu ein.
  Future<void> aufStift(String text, Future<void> Function(Stift) tu) async {
    final s = stift;
    if (s == null) throw 'Kein Stift verbunden.';
    if (beschaeftigt) throw 'Der Stift ist gerade beschäftigt.';
    sperre = text;
    notifyListeners();
    try {
      await tu(s);
    } finally {
      sperre = null;
      try {
        await stiftLesen();
      } catch (_) {}
      notifyListeners();
    }
  }

  Future<void> loeschen(Iterable<String> namen) => aufStift('Wird gelöscht', (s) async {
        for (final n in namen) {
          await s.loeschen(n);
        }
      });

  Future<bool> auswerfen() async {
    if (beschaeftigt) return false;
    final ok = await stift?.auswerfen() ?? false;
    if (ok && !Platform.isAndroid) {
      stift = null;
      inhalt = {};
      info = const StiftInfo();
      wartendeFirmware = [];
    }
    notifyListeners();
    return ok;
  }

  // ---------------------------------------------------------------- Lage
  bool dateiAktuell(KatalogDatei d) {
    final h = inhalt[d.name.toLowerCase()];
    return h != null && !dateiVeraltet(d, h);
  }

  static bool dateiVeraltet(KatalogDatei d, StiftDatei h) {
    final hat = int.tryParse(h.kopf?.datum ?? ''), gibt = int.tryParse(d.version);
    if (h.kopf == null) return true; // nicht lesbar
    if (hat != null && gibt != null && hat != gibt) return gibt > hat;
    return d.groesse > 0 && h.groesse != d.groesse;
  }

  Lage lage(Produkt x) {
    if (stift == null) return Lage.fehlt;
    final da = x.dateien.where((d) => inhalt.containsKey(d.name.toLowerCase())).toList();
    if (da.isEmpty) return Lage.fehlt;
    if (da.any((d) => !dateiAktuell(d))) return Lage.update;
    return da.length == x.dateien.length ? Lage.drauf : Lage.teilweise;
  }

  List<Produkt> get updates => [
        for (final x in katalog?.produkte ?? const <Produkt>[])
          if (lage(x) == Lage.update) x,
      ];

  // ------------------------------------------------------------- Auswahl
  final auswahl = <String>{};

  void umschalten(Produkt x) {
    auswahl.contains(x.id) ? auswahl.remove(x.id) : auswahl.add(x.id);
    notifyListeners();
  }

  void auswaehlen(Iterable<Produkt> x) {
    auswahl.addAll(x.map((e) => e.id));
    notifyListeners();
  }

  void abwaehlen(Iterable<Produkt> x) {
    auswahl.removeAll(x.map((e) => e.id));
    notifyListeners();
  }

  void auswahlLeeren() {
    auswahl.clear();
    notifyListeners();
  }

  List<Produkt> get gewaehlt => [
        for (final x in katalog?.produkte ?? const <Produkt>[])
          if (auswahl.contains(x.id)) x,
      ];

  /// Dateien, die für diese Produkte wirklich noch übertragen werden müssen.
  List<(Produkt, KatalogDatei)> noetig(Iterable<Produkt> produkte) {
    final gesehen = <String>{};
    return [
      for (final x in produkte)
        for (final d in x.dateien)
          if (!dateiAktuell(d) && gesehen.add(d.name.toLowerCase())) (x, d),
    ];
  }

  /// So viele Bytes mehr werden auf dem Stift belegt sein.
  int mehrbedarf(Iterable<Produkt> produkte) => noetig(produkte)
      .fold(0, (s, e) => s + e.$2.groesse - (inhalt[e.$2.name.toLowerCase()]?.groesse ?? 0));

  // ------------------------------------------------------------ Aufträge
  final auftraege = <Auftrag>[];
  bool laeuft = false, _abbruch = false;

  int get offen => auftraege.where((a) => a.schritt.index < Schritt.fertig.index).length;
  double get gesamtAnteil {
    final summe = auftraege.fold<int>(0, (s, a) => s + a.groesse);
    if (summe == 0) return 0;
    return auftraege.fold<double>(0, (s, a) => s + a.groesse * (a.schritt.index >= Schritt.fertig.index ? 1 : a.anteil)) / summe;
  }

  void uebertragen(Iterable<Produkt> produkte) => _einreihen([
        for (final (x, d) in noetig(produkte)) Auftrag(d.name, x.titel, d.groesse, url: d.url, produktId: d.produktId),
      ]);

  Future<void> dateienAufspielen(Iterable<File> dateien, {String? titel}) async {
    final neu = <Auftrag>[];
    for (final f in dateien) {
      GmeDatei g;
      try {
        g = await GmeDatei.oeffnen(f.path);
      } catch (e) {
        throw '${p.basename(f.path)}: ${klartext(e)}';
      }
      neu.add(Auftrag(sichererName(p.basename(f.path)), titel ?? p.basenameWithoutExtension(f.path).replaceAll('_', ' '), await f.length(),
          quelle: f, produktId: g.kopf.produktId));
    }
    _einreihen(neu);
  }

  void _einreihen(List<Auftrag> neu) {
    if (!laeuft) auftraege.clear();
    final offene = {for (final a in auftraege) if (a.schritt.index < Schritt.fertig.index) a.name.toLowerCase()};
    auftraege.addAll(neu.where((a) => offene.add(a.name.toLowerCase())));
    if (neu.any((a) => !a.angetippt)) auswahl.clear();
    notifyListeners();
    unawaited(_abarbeiten());
  }

  void abbrechen() {
    _abbruch = true;
    for (final a in auftraege) {
      if (a.schritt == Schritt.wartet) {
        a.schritt = Schritt.fehler;
        a.fehler = 'Abgebrochen';
      }
    }
    notifyListeners();
  }

  /// Fertige Übertragung; die Oberfläche zeigt sie einmal und ruft [berichtGelesen].
  Bericht? bericht;

  void berichtGelesen() {
    bericht = null;
    auftraegeSchliessen();
  }

  void nochmal(Bericht b) {
    final l = [
      for (final a in b.fehler)
        Auftrag(a.name, a.titel, a.groesse, url: a.url, quelle: a.quelle, produktId: a.produktId, angetippt: a.angetippt),
    ];
    _einreihen(l);
  }

  void auftraegeSchliessen() {
    if (!laeuft) auftraege.clear();
    notifyListeners();
  }

  Future<void> _abarbeiten() async {
    if (laeuft) return;
    laeuft = true;
    _abbruch = false;
    // Firmware, Sicherung oder Löschen zuerst zu Ende bringen
    while (sperre != null || firmwareText != null) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    final uhr = Stopwatch()..start();
    var zuletzt = DateTime(0);
    void melden() {
      final j = DateTime.now();
      if (j.difference(zuletzt).inMilliseconds < 80) return;
      zuletzt = j;
      notifyListeners();
    }

    try {
      while (true) {
        final a = auftraege.where((x) => x.schritt == Schritt.wartet).firstOrNull;
        if (a == null) break;
        final temp = File(p.join(ablage.path, 'laden', a.name));
        try {
          final s = stift;
          if (s == null) throw 'Kein Stift verbunden.';
          final n = a.name.toLowerCase();
          final alt = inhalt[n];
          a.ersetzt = alt != null;
          final platz = (await s.info()).frei;
          const reserve = 1 << 20;
          if (platz + (alt?.groesse ?? 0) < a.groesse + reserve) throw 'Auf dem Stift ist zu wenig Platz.';
          var quelle = a.quelle;
          if (quelle == null) {
            a.schritt = Schritt.laedt;
            notifyListeners();
            await ladeDatei(a.url!, temp, groesse: a.groesse > 0 ? a.groesse : null, abbruch: () => _abbruch, fortschritt: (b) {
              a.anteil = a.groesse > 0 ? 0.7 * b / a.groesse : 0;
              melden();
            });
            quelle = temp;
          }
          final kopf = await _kopf(quelle);
          if (a.produktId != null && kopf.produktId != a.produktId) throw 'Die Datei gehört zu einem anderen Produkt.';
          a.schritt = Schritt.kopiert;
          notifyListeners();
          // Reicht der Platz nicht für beide Fassungen, muss die alte zuerst weichen.
          if (alt != null && platz < a.groesse + reserve) await s.loeschen(alt.name);
          final basis = a.quelle == null ? 0.7 : 0.0;
          final laenge = await quelle.length();
          await s.hin(quelle, alt?.name ?? a.name, (b) {
            a.anteil = basis + (1 - basis) * b / laenge;
            melden();
          });
          inhalt[n] = StiftDatei(alt?.name ?? a.name, laenge, kopf);
          a.schritt = Schritt.fertig;
        } catch (e) {
          a.schritt = Schritt.fehler;
          a.fehler = klartext(e);
        } finally {
          if (await temp.exists()) await temp.delete();
        }
        notifyListeners();
      }
    } finally {
      try {
        await stiftLesen();
      } catch (_) {}
      laeuft = false;
      if (auftraege.isNotEmpty) bericht = Bericht([...auftraege], uhr.elapsed, info.frei);
      notifyListeners();
      if (auftraege.any((a) => a.schritt == Schritt.wartet)) unawaited(_abarbeiten()); // kam eben noch dazu
    }
  }

  static Future<GmeKopf> _kopf(File f) async {
    final r = await f.open();
    try {
      return GmeKopf.lesen(await r.read(0x60));
    } finally {
      await r.close();
    }
  }

  // ------------------------------------------------------------ Firmware
  String? firmwareText, firmwareFehler;
  double? firmwareAnteil;

  (FirmwareLage, FirmwareAngebot?) get firmware => pruefeFirmware(info, katalog?.firmware ?? const []);

  Future<bool> firmwareUebertragen(FirmwareAngebot a) async {
    final s = stift;
    if (s == null || beschaeftigt) return false;
    firmwareFehler = null;
    firmwareText = 'Firmware wird vorbereitet';
    notifyListeners();
    try {
      await firmwareAufspielen(s, a, ablage, (t, n) {
        firmwareText = t;
        firmwareAnteil = n;
        notifyListeners();
      });
      return true;
    } catch (e) {
      firmwareFehler = klartext(e);
      return false;
    } finally {
      firmwareText = null;
      firmwareAnteil = null;
      try {
        await stiftLesen();
      } catch (_) {}
      notifyListeners();
    }
  }
}

String klartext(Object e) => switch (e) {
      GmeFehler() => e.text,
      HttpFehler() => '$e',
      SocketException() || HttpException() || HandshakeException() => 'Keine Verbindung zum Server.',
      TimeoutException() => 'Der Server antwortet nicht.',
      FileSystemException() => 'Zugriff nicht möglich: ${e.osError?.message ?? e.message}',
      String() => e,
      _ => '$e',
    };

String groesse(int b) {
  String z(double v) => v.toStringAsFixed(v < 10 ? 1 : 0).replaceAll('.', ',');
  if (b.abs() >= 1e9) return '${z(b / 1e9)} GB';
  if (b.abs() >= 1e6) return '${z(b / 1e6)} MB';
  return '${z(b / 1e3)} kB';
}

String datum(String v) => RegExp(r'^\d{8}$').hasMatch(v) ? '${v.substring(6)}.${v.substring(4, 6)}.${v.substring(0, 4)}' : v;
