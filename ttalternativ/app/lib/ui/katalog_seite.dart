import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dienste/beschreibung.dart';
import '../dienste/katalog.dart';
import '../dienste/zentrale.dart';
import 'stil.dart';
import 'teile.dart';

enum Sicht { alle, fehlt, drauf, updates }

class KatalogSeite extends StatefulWidget {
  const KatalogSeite(this.z, {super.key, this.zahnrad});
  final Widget? zahnrad;
  final Zentrale z;
  @override
  State<KatalogSeite> createState() => _KatalogSeiteState();
}

class _KatalogSeiteState extends State<KatalogSeite> {
  final _suche = TextEditingController();
  String? _kat;
  Sicht _sicht = Sicht.alle;
  Zentrale get z => widget.z;

  @override
  void dispose() {
    _suche.dispose();
    super.dispose();
  }

  bool _passt(Produkt x) {
    final l = z.lage(x);
    return switch (z.stift == null ? Sicht.alle : _sicht) {
      Sicht.alle => true,
      Sicht.fehlt => l == Lage.fehlt || l == Lage.teilweise,
      Sicht.drauf => l == Lage.drauf || l == Lage.update,
      Sicht.updates => l == Lage.update,
    };
  }

  List<Produkt> _treffer(Katalog k) {
    final w = _suche.text.toLowerCase().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
    return [
      for (final x in k.produkte)
        if ((_kat == null || x.kategorie == _kat) && w.every(x.suche.contains) && _passt(x)) x,
    ];
  }

  Widget _leer(Zentrale z) => Center(
    child: z.katalogFehler == null
        ? const CircularProgressIndicator()
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 44, color: F.matt),
              const SizedBox(height: 12),
              Text('Der Katalog ließ sich nicht laden.', style: titel(20)),
              const SizedBox(height: 6),
              Text(z.katalogFehler!, style: const TextStyle(color: F.matt)),
              const SizedBox(height: 18),
              FilledButton(onPressed: z.katalogLaden, child: const Text('Noch einmal versuchen')),
            ],
          ),
  );

  @override
  Widget build(BuildContext context) {
    final k = z.katalog;
    if (k == null) return _leer(z);
    final t = _treffer(k);
    final alleGewaehlt = t.isNotEmpty && t.every((x) => z.auswahl.contains(x.id));
    return LayoutBuilder(
      builder: (context, m) {
        final schmal = m.maxWidth < 620;
        final rand = schmal ? 14.0 : 24.0;
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(rand, schmal ? 10 : 22, widget.zahnrad == null ? rand : 4, schmal ? 0 : 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _suche,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              hintText: schmal ? 'Titel oder Nummer' : 'Titel, Thema oder Artikelnummer suchen',
                              prefixIcon: const Icon(Icons.search, color: F.matt),
                              suffixIcon: _suche.text.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Suche leeren',
                                      icon: const Icon(Icons.close, size: 20),
                                      onPressed: () => setState(_suche.clear),
                                    ),
                            ),
                          ),
                        ),
                        if (z.stift != null) ...[const SizedBox(width: 2), _sichtKnopf()],
                        ?widget.zahnrad,
                      ],
                    ),
                    SizedBox(height: schmal ? 10 : 12),
                    SizedBox(
                      height: MediaQuery.textScalerOf(context).scale(38),
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          Wahl('Alle', _kat == null, () => setState(() => _kat = null)),
                          for (final x in k.kategorien) Wahl(x, _kat == x, () => setState(() => _kat = _kat == x ? null : x)),
                        ],
                      ),
                    ),
                    SizedBox(height: schmal ? 0 : 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${t.length} Titel${k.live ? '' : ' · offline, Stand ${k.stand.day}.${k.stand.month}.${k.stand.year}'}',
                            style: const TextStyle(color: F.matt, fontSize: 13),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: t.isEmpty ? null : () => alleGewaehlt ? z.abwaehlen(t) : z.auswaehlen(t),
                          icon: Icon(alleGewaehlt ? Icons.deselect : Icons.select_all, size: 19),
                          label: Text(alleGewaehlt ? 'Auswahl aufheben' : 'Alle auswählen'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (t.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Text(
                    _suche.text.isEmpty ? 'Hier ist gerade nichts.' : 'Nichts gefunden zu „${_suche.text}“.',
                    style: const TextStyle(color: F.matt),
                  ),
                ),
              )
            else if (_kat == null && _suche.text.isEmpty) ...[
              for (final x in k.kategorien) ..._abschnitt(x, [for (final e in t) if (e.kategorie == x) e], m.maxWidth - 2 * rand, rand),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ] else
              SliverPadding(padding: EdgeInsets.fromLTRB(rand, 0, rand, 24), sliver: _raster(t, m.maxWidth - 2 * rand)),
          ],
        );
      },
    );
  }

  static const _luecke = 12.0;

  /// Textzeilen wachsen mit der Schriftgröße des Geräts, das Bild bleibt.
  double _kartenHoehe(double bild) => bild + 20 + MediaQuery.textScalerOf(context).scale(58);

  /// Handy zwei bis drei Spalten, Tablet hochkant große Karten, Rechner bis rund 215 Punkte.
  static int _spalten(double platz) => (platz / (platz < 560 ? 170 : platz < 860 ? 240 : 215)).ceil();

  Widget _raster(List<Produkt> t, double platz) {
    final spalten = _spalten(platz);
    final breite = (platz - (spalten - 1) * _luecke) / spalten;
    return SliverGrid.builder(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: spalten,
        mainAxisExtent: _kartenHoehe(breite * 0.96),
        crossAxisSpacing: _luecke,
        mainAxisSpacing: _luecke,
      ),
      itemCount: t.length,
      itemBuilder: (_, i) => _Karte(z, t[i]),
    );
  }

  /// Zum Stöbern: am Handy ein Regal zum Wischen, sonst zwei Reihen je Kategorie.
  List<Widget> _abschnitt(String name, List<Produkt> alle, double platz, double rand) {
    if (alle.isEmpty) return const [];
    final handy = platz < 560;
    final sichtbar = 2 * _spalten(platz);
    final mehr = handy ? alle.length > 3 : alle.length > sichtbar;
    void alles() => setState(() => _kat = name);
    return [
      SliverPadding(
        padding: EdgeInsets.fromLTRB(rand, handy ? 8 : 14, rand - 10, handy ? 4 : 8),
        sliver: SliverToBoxAdapter(
          child: Row(
            children: [
              Expanded(child: Text(name, style: titel(handy ? 18 : 20))),
              if (mehr) TextButton(onPressed: alles, child: Text('Alle ${alle.length}')),
            ],
          ),
        ),
      ),
      if (handy)
        SliverToBoxAdapter(
          child: SizedBox(
            height: _kartenHoehe(126),
            child: ListView.separated(
              key: PageStorageKey(name),
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: rand),
              itemCount: alle.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) => SizedBox(width: 134, child: _Karte(z, alle[i])),
            ),
          ),
        )
      else
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: rand),
          sliver: _raster(mehr ? alle.sublist(0, sichtbar) : alle, platz),
        ),
    ];
  }

  Widget _sichtKnopf() => PopupMenuButton<Sicht>(
    tooltip: 'Anzeigen',
    color: F.popup,
    initialValue: _sicht,
    onSelected: (s) => setState(() => _sicht = s),
    itemBuilder: (_) => const [
      PopupMenuItem(value: Sicht.alle, child: Text('Alles')),
      PopupMenuItem(value: Sicht.fehlt, child: Text('Noch nicht auf dem Stift')),
      PopupMenuItem(value: Sicht.drauf, child: Text('Auf dem Stift')),
      PopupMenuItem(value: Sicht.updates, child: Text('Mit neuer Fassung')),
    ],
    child: Padding(
      padding: const EdgeInsets.all(10),
      child: Icon(Icons.filter_list, color: _sicht == Sicht.alle ? F.matt : F.eis),
    ),
  );
}

class _Karte extends StatelessWidget {
  const _Karte(this.z, this.x);
  final Zentrale z;
  final Produkt x;

  @override
  Widget build(BuildContext context) {
    final an = z.auswahl.contains(x.id);
    return Semantics(
      button: true,
      selected: an,
      label: x.titel,
      child: Platte(
        innen: EdgeInsets.zero,
        aktiv: an,
        schraege: 12,
        child: InkWell(
          onTap: () => zeigeProdukt(context, z, x),
          onLongPress: () => z.umschalten(x),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Titelbild(z, x),
                    Positioned(
                      right: 0,
                      top: 0,
                      child: Semantics(
                        checked: an,
                        label: '${x.titel} auswählen',
                        child: InkWell(
                          onTap: () => z.umschalten(x),
                          child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 8, 16), child: Haken(an)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 7, 6, 9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: MediaQuery.textScalerOf(context).scale(36),
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          x.kurz,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, height: 1.3),
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    lagenMarke(z, x),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class Haken extends StatelessWidget {
  const Haken(this.an, {super.key});
  final bool an;
  @override
  Widget build(BuildContext context) => Container(
    width: 26,
    height: 26,
    decoration: BoxDecoration(
      color: an ? F.eis : const Color(0xcc04051a),
      border: Border.all(color: F.eis, width: 1.5),
      borderRadius: BorderRadius.circular(4),
    ),
    child: an ? const Icon(Icons.check, size: 19, color: F.tinte) : null,
  );
}

Widget lagenMarke(Zentrale z, Produkt x) => switch (z.lage(x)) {
  Lage.drauf => const Marke('Auf dem Stift', F.gruen, symbol: Icons.check_circle),
  Lage.update => const Marke('Neue Fassung', F.orange, symbol: Icons.upgrade),
  Lage.teilweise => const Marke('Unvollständig', F.orange, symbol: Icons.pie_chart_outline),
  Lage.fehlt => Marke(x.groesse > 0 ? groesse(x.groesse) : ' ', F.matt),
};

/// Einzelheiten: am Handy als Blatt von unten, am großen Bildschirm als Fenster.
Future<void> zeigeProdukt(BuildContext c, Zentrale z, Produkt x) {
  z.probe.vorbereiten(x.dateien);
  return _oeffneProdukt(c, z, x).whenComplete(z.probe.stopp);
}

Future<void> _oeffneProdukt(BuildContext c, Zentrale z, Produkt x) {
  if (MediaQuery.sizeOf(c).width >= 620) {
    return showDialog<void>(
      context: c,
      builder: (d) => Dialog(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620), child: _Einzelheiten(z, x)),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: c,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: F.popup,
    shape: const BeveledRectangleBorder(
      side: BorderSide(color: F.linie),
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => _Einzelheiten(z, x),
  );
}

class _Einzelheiten extends StatelessWidget {
  const _Einzelheiten(this.z, this.x);
  final Zentrale z;
  final Produkt x;

  Future<void> _hoeren(BuildContext context, KatalogDatei e) async {
    try {
      await z.probe.katalog(e);
    } catch (f) {
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (d) => AlertDialog(
            content: Text(klartext(f)),
            actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Schließen'))],
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, m) {
      final schmal = m.maxWidth < 480;
      final bild = schmal ? 116.0 : 210.0;
      return ListenableBuilder(
        listenable: z,
        builder: (context, _) {
          final l = z.lage(x), an = z.auswahl.contains(x.id);
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, schmal ? 0 : 24, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: bild, height: bild, child: ClipRect(child: Titelbild(z, x))),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(x.titel, style: titel(schmal ? 18 : 22)),
                          const SizedBox(height: 8),
                          lagenMarke(z, x),
                          const SizedBox(height: 4),
                          Text(
                            [x.kategorie, if (x.nummern.isNotEmpty) 'Artikel ${x.nummern.join(', ')}'].join(' · '),
                            style: const TextStyle(color: F.matt, fontSize: 13, height: 1.4),
                          ),
                          if (!schmal) ...[const SizedBox(height: 12), _Beschreibung(z, x)],
                        ],
                      ),
                    ),
                  ],
                ),
                if (schmal) ...[const SizedBox(height: 14), _Beschreibung(z, x)],
                const SizedBox(height: 10),
                for (final e in x.dateien)
                  InkWell(
                    onTap: () => _hoeren(context, e),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Row(
                        children: [
                          HoerSymbol(z.probe, 'k:${e.name}'),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '${x.dateien.length == 1 ? 'Reinhören' : 'Reinhören: ${e.name}'}\nStand ${datum(e.version)} · ${groesse(e.groesse)}',
                              style: const TextStyle(fontSize: 13.5, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          z.umschalten(x);
                          Navigator.pop(context);
                        },
                        child: Text(an ? 'Abwählen' : 'Auswählen'),
                      ),
                    ),
                    if (z.stift != null && l != Lage.drauf) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: () {
                            z.uebertragen([x]);
                            Navigator.pop(context);
                          },
                          child: Text(l == Lage.update ? 'Aktualisieren' : 'Auf den Stift'),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

class _Beschreibung extends StatefulWidget {
  const _Beschreibung(this.z, this.x);
  final Zentrale z;
  final Produkt x;
  @override
  State<_Beschreibung> createState() => _BeschreibungState();
}

class _BeschreibungState extends State<_Beschreibung> {
  late final _text = widget.z.texte.hole(widget.x.nummern);

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _text,
    builder: (_, s) {
      if (s.connectionState != ConnectionState.done) {
        return const Text('Beschreibung wird geladen', style: TextStyle(color: F.matt));
      }
      final d = s.data;
      if (d == null) {
        return Text(
          s.hasError ? 'Die Beschreibung ist gerade nicht erreichbar.' : 'Zu diesem Titel gibt es beim Hersteller keine Beschreibung mehr.',
          style: const TextStyle(color: F.matt, height: 1.5),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(d.$2, style: const TextStyle(height: 1.5)),
          const SizedBox(height: 6),
          InkWell(
            onTap: () => launchUrl(Uri.parse(Beschreibungen.seite(d.$1)), mode: LaunchMode.externalApplication),
            child: const Text('Quelle: ravensburger.de', style: TextStyle(color: F.eis, fontSize: 12.5)),
          ),
        ],
      );
    },
  );
}
