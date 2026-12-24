import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../dienste/update.dart';
import '../dienste/zentrale.dart';
import 'album_seite.dart';
import 'bericht.dart';
import 'einstellungen.dart';
import 'katalog_seite.dart';
import 'rechte_fenster.dart';
import 'stift_seite.dart';
import 'stil.dart';

const _orte = [
  (Icons.auto_stories_outlined, 'Katalog'),
  (Icons.edit_outlined, 'Mein Stift'),
  (Icons.library_music_outlined, 'Selbst machen'),
];

class Rahmen extends StatefulWidget {
  const Rahmen(this.z, {super.key});
  final Zentrale z;
  @override
  State<Rahmen> createState() => _RahmenState();
}

class _RahmenState extends State<Rahmen> {
  int _ort = int.tryParse(Platform.environment['TT_SEITE'] ?? '') ?? 0;
  Zentrale get z => widget.z;

  @override
  void initState() {
    super.initState();
    UpdateService.instance.onReady = _updateDa;
    z.addListener(_zeigeBericht);
    if (Platform.isAndroid && !z.rechteGezeigt) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        z.rechteGezeigt = true;
        z.merken();
        if (mounted) zeigeRechte(context, z);
      });
    }
  }

  bool _berichtOffen = false;

  @override
  void dispose() {
    z.removeListener(_zeigeBericht);
    super.dispose();
  }

  Future<void> _zeigeBericht() async {
    final b = z.bericht;
    if (b == null || z.laeuft || _berichtOffen || !mounted) return;
    _berichtOffen = true;
    z.berichtGelesen();
    await zeigeBericht(context, z, b);
    _berichtOffen = false;
    if (z.bericht != null) await _zeigeBericht();
  }

  Future<void> _updateDa(UpdateInfo i) async {
    if (mounted) await zeigeUpdate(context, z, i);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: z,
    builder: (context, _) {
      // Handy: Reiter unten. Tablet hochkant: schmale Leiste. Tablet quer und Rechner: volle Leiste.
      final weite = MediaQuery.sizeOf(context).width;
      final breit = weite >= 600 && MediaQuery.sizeOf(context).height >= 480 || weite >= 1000;
      final voll = weite >= 1000;
      final seite = IndexedStack(
        index: _ort,
        children: [
          KatalogSeite(z, zahnrad: breit ? null : _zahnrad()),
          StiftSeite(z, () => setState(() => _ort = 0), zahnrad: breit ? null : _zahnrad()),
          AlbumSeite(z),
        ],
      );
      final inhalt = Column(
        children: [
          Expanded(child: seite),
          if (z.auftraege.isNotEmpty) _Auftragsleiste(z) else if (_ort == 0 && z.auswahl.isNotEmpty) _Auswahlleiste(z, _zumStift),
        ],
      );
      return Scaffold(
        body: Himmel(
          child: SafeArea(
            child: breit
                ? Row(
                    children: [
                      voll ? _leiste() : _schmaleLeiste(),
                      Expanded(child: inhalt),
                    ],
                  )
                : inhalt,
          ),
        ),
        bottomNavigationBar: breit
            ? null
            : NavigationBar(
                labelTextStyle: const WidgetStatePropertyAll(TextStyle(fontFamily: 'Plex', fontSize: 12.5, fontWeight: FontWeight.w600)),
                backgroundColor: const Color(0xff070a24),
                indicatorColor: F.eis.withValues(alpha: 0.2),
                height: 62,
                selectedIndex: _ort,
                onDestinationSelected: _gehe,
                destinations: [
                  for (final (n, (i, t)) in _orte.indexed)
                    NavigationDestination(
                      icon: _symbol(n, i),
                      label: t,
                    ),
                ],
              ),
      );
    },
  );

  void _gehe(int i) => setState(() => _ort = i);
  void _zumStift() => _gehe(1);

  Widget _zahnrad() => IconButton(
    tooltip: 'Einstellungen',
    onPressed: () => zeigeEinstellungen(context, z),
    icon: const Icon(Icons.settings_outlined, color: F.matt),
  );

  Widget _schriftzug(double g) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: 'TT', style: titel(g, farbe: F.eis)),
        TextSpan(text: 'ALTERNATIV', style: titel(g)),
      ],
    ),
    maxLines: 1,
    softWrap: false,
  );

  Widget _schmaleLeiste() => Container(
    decoration: const BoxDecoration(
      color: Color(0x66050820),
      border: Border(right: BorderSide(color: F.linie)),
    ),
    child: Column(
      children: [
        const SizedBox(height: 16),
        Image.asset('assets/icon/icon_256.png', width: 52, height: 52),
        Expanded(
          child: NavigationRail(
            backgroundColor: Colors.transparent,
            indicatorColor: F.eis.withValues(alpha: 0.2),
            minWidth: 104,
            groupAlignment: -0.85,
            labelType: NavigationRailLabelType.all,
            selectedIconTheme: const IconThemeData(color: F.eis, size: 28),
            unselectedIconTheme: const IconThemeData(color: F.matt, size: 28),
            selectedLabelTextStyle: const TextStyle(color: F.text, fontFamily: 'Plex', fontSize: 13.5, fontWeight: FontWeight.w600),
            unselectedLabelTextStyle: const TextStyle(color: F.matt, fontFamily: 'Plex', fontSize: 13.5),
            selectedIndex: _ort,
            onDestinationSelected: _gehe,
            destinations: [
              for (final (n, (i, t)) in _orte.indexed)
                NavigationRailDestination(padding: const EdgeInsets.symmetric(vertical: 8), icon: _symbol(n, i), label: Text(t)),
            ],
          ),
        ),
        _zahnrad(),
        const SizedBox(height: 12),
      ],
    ),
  );

  /// Punkt am Stift: grün verbunden, orange mit neuen Fassungen.
  Widget _symbol(int n, IconData i) => Badge(
    isLabelVisible: n == 1 && z.stift != null,
    backgroundColor: z.updates.isEmpty ? F.gruen : F.orange,
    smallSize: 9,
    child: Icon(i),
  );

  Widget _leiste() => Container(
    width: 232,
    decoration: const BoxDecoration(
      color: Color(0x66050820),
      border: Border(right: BorderSide(color: F.linie)),
    ),
    padding: const EdgeInsets.fromLTRB(14, 20, 14, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Image.asset('assets/icon/icon_256.png', width: 38, height: 38),
            const SizedBox(width: 10),
            Expanded(
              child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: _schriftzug(20)),
            ),
          ],
        ),
        const SizedBox(height: 26),
        for (final (n, (i, t)) in _orte.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: n == _ort ? F.eis.withValues(alpha: 0.16) : Colors.transparent,
              shape: BeveledRectangleBorder(
                side: BorderSide(color: n == _ort ? F.eis.withValues(alpha: 0.6) : Colors.transparent),
                borderRadius: const BorderRadius.only(topLeft: Radius.circular(9), bottomRight: Radius.circular(9)),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _gehe(n),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  child: Row(
                    children: [
                      Icon(i, size: 21, color: n == _ort ? F.eis : F.matt),
                      const SizedBox(width: 13),
                      Text(t, style: TextStyle(fontWeight: n == _ort ? FontWeight.w600 : FontWeight.w400)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        const Spacer(),
        _stiftKarte(),
        const SizedBox(height: 6),
        Row(
          children: [
            const Expanded(
              child: Text('von Tafkardarso', style: TextStyle(color: F.matt, fontSize: 12.5)),
            ),
            _zahnrad(),
          ],
        ),
      ],
    ),
  );

  Widget _stiftKarte() {
    final i = z.info, da = z.stift != null;
    return Platte(
      innen: EdgeInsets.zero,
      schraege: 10,
      child: InkWell(
        onTap: _zumStift,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Marke(da ? 'Stift verbunden' : 'Kein Stift', da ? F.gruen : F.matt, symbol: da ? Icons.usb : Icons.usb_off),
              if (da && i.gesamt > 0) ...[
                const SizedBox(height: 10),
                Balken(i.belegt / i.gesamt, zusatz: z.mehrbedarf(z.gewaehlt) / i.gesamt, voll: z.mehrbedarf(z.gewaehlt) > i.frei),
                const SizedBox(height: 7),
                Text('${groesse(i.frei)} frei', style: const TextStyle(color: F.matt, fontSize: 12.5)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Fuss extends StatelessWidget {
  const _Fuss(this.child);
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      color: Color(0xf20a1030),
      border: Border(top: BorderSide(color: F.eis)),
    ),
    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
    child: child,
  );
}

class _Auswahlleiste extends StatelessWidget {
  const _Auswahlleiste(this.z, this.zumStift);
  final Zentrale z;
  final VoidCallback zumStift;
  @override
  Widget build(BuildContext context) {
    final g = z.gewaehlt, da = z.stift != null;
    final mehr = z.mehrbedarf(g), neu = z.noetig(g).length;
    final eng = da && z.info.gesamt > 0 && mehr > z.info.frei;
    final text = !da
        ? groesse(g.fold(0, (s, x) => s + x.groesse))
        : neu == 0
        ? 'Alles schon auf dem Stift'
        : eng
        ? 'Es fehlen ${groesse(mehr - z.info.frei)} Platz'
        : '${groesse(mehr)} · danach ${groesse(z.info.frei - mehr)} frei';
    return _Fuss(
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${g.length} ausgewählt', style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(text, style: TextStyle(color: eng ? F.rot : F.matt, fontSize: 13)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Auswahl aufheben',
            onPressed: z.auswahlLeeren,
            icon: const Icon(Icons.close, color: F.matt),
          ),
          const SizedBox(width: 4),
          da
              ? FilledButton(onPressed: neu == 0 || eng ? null : () => z.uebertragen(g), child: const Text('Auf den Stift'))
              : FilledButton(onPressed: zumStift, child: const Text('Stift verbinden')),
        ],
      ),
    );
  }
}

class _Auftragsleiste extends StatelessWidget {
  const _Auftragsleiste(this.z);
  final Zentrale z;

  void _liste(BuildContext c) => showDialog<void>(
    context: c,
    builder: (d) => AlertDialog(
      title: const Text('Übertragung'),
      content: SizedBox(
        width: 460,
        height: 380,
        child: ListenableBuilder(
          listenable: z,
          builder: (_, _) => ListView(
            children: [
              for (final a in z.auftraege)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(a.titel, style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 3),
                      Text(
                        switch (a.schritt) {
                          Schritt.wartet => 'Wartet',
                          Schritt.laedt => 'Wird geladen',
                          Schritt.kopiert => 'Wird auf den Stift kopiert',
                          Schritt.fertig => 'Auf dem Stift',
                          Schritt.fehler => a.fehler ?? 'Fehlgeschlagen',
                        },
                        style: TextStyle(fontSize: 13, color: switch (a.schritt) { Schritt.fertig => F.gruen, Schritt.fehler => F.rot, _ => F.matt }),
                      ),
                      if (a.schritt == Schritt.laedt || a.schritt == Schritt.kopiert) ...[const SizedBox(height: 6), Balken(a.anteil, hoehe: 4)],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Schließen'))],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final a = z.auftraege, fertig = a.where((x) => x.schritt == Schritt.fertig).length;
    final fehler = a.where((x) => x.schritt == Schritt.fehler).length;
    final jetzt = a.where((x) => x.schritt == Schritt.laedt || x.schritt == Schritt.kopiert).firstOrNull;
    final kopf = z.laeuft
        ? jetzt?.titel ?? 'Übertragung'
        : fehler == 0
        ? '$fertig ${fertig == 1 ? 'Datei' : 'Dateien'} übertragen'
        : '$fertig übertragen, $fehler fehlgeschlagen';
    return _Fuss(
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(kopf, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: !z.laeuft && fehler > 0 ? F.rot : null)),
                const SizedBox(height: 6),
                if (z.laeuft) ...[
                  Balken(z.gesamtAnteil),
                  const SizedBox(height: 5),
                  Text('Noch ${z.offen} von ${a.length} · Stift nicht abziehen', style: const TextStyle(color: F.matt, fontSize: 13)),
                ] else
                  Text(fehler == 0 ? 'Zum Losspielen das Anmeldezeichen im Buch antippen.' : 'Die Liste rechts zeigt, woran es lag.', style: const TextStyle(color: F.matt, fontSize: 13)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          MediaQuery.sizeOf(context).width < 480
              ? IconButton(tooltip: 'Einzelheiten', onPressed: () => _liste(context), icon: const Icon(Icons.list_alt, color: F.eis))
              : TextButton(onPressed: () => _liste(context), child: const Text('Einzelheiten')),
          z.laeuft
              ? IconButton(tooltip: 'Abbrechen', onPressed: z.abbrechen, icon: const Icon(Icons.stop_circle_outlined, color: F.matt))
              : IconButton(tooltip: 'Schließen', onPressed: z.auftraegeSchliessen, icon: const Icon(Icons.close, color: F.matt)),
        ],
      ),
    );
  }
}
