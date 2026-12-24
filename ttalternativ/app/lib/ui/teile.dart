import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../dienste/hoerprobe.dart';
import '../dienste/katalog.dart';
import '../dienste/stift.dart';
import '../dienste/ton.dart';
import '../dienste/zentrale.dart';
import '../kern/gme.dart';
import 'stil.dart';

class Titelbild extends StatefulWidget {
  const Titelbild(this.z, this.produkt, {super.key});
  final Zentrale z;
  final Produkt? produkt;
  @override
  State<Titelbild> createState() => _TitelbildState();
}

class _TitelbildState extends State<Titelbild> {
  Uint8List? _bild;

  @override
  void initState() {
    super.initState();
    _hole();
  }

  @override
  void didUpdateWidget(Titelbild alt) {
    super.didUpdateWidget(alt);
    if (alt.produkt?.id != widget.produkt?.id) {
      _bild = null;
      _hole();
    }
  }

  Future<void> _hole() async {
    final x = widget.produkt;
    if (x == null || x.nummern.isEmpty) return;
    for (final n in x.nummern) {
      final f = widget.z.bilder.sofort(n);
      if (f != null) {
        _bild = f;
        return;
      }
    }
    final f = await widget.z.bilder.hole(x.nummern);
    if (mounted && f != null && widget.produkt?.id == x.id) setState(() => _bild = f);
  }

  @override
  Widget build(BuildContext context) {
    final leer = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [F.blau.withValues(alpha: 0.35), F.magenta.withValues(alpha: 0.28)],
        ),
      ),
      alignment: Alignment.center,
      child: const Icon(Icons.graphic_eq, color: Color(0x99ffffff), size: 28),
    );
    if (_bild == null) return leer;
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(4),
      child: Image.memory(_bild!, fit: BoxFit.contain, cacheWidth: 400, gaplessPlayback: true, excludeFromSemantics: true, errorBuilder: (_, _, _) => leer),
    );
  }
}

/// Kopfhörer, Ladekreis oder Stopp, je nachdem, was gerade läuft.
class HoerSymbol extends StatelessWidget {
  const HoerSymbol(this.probe, this.kennung, {super.key});
  final Hoerprobe probe;
  final String kennung;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: probe,
    builder: (_, _) => SizedBox.square(
      dimension: 24,
      child: probe.laedt(kennung)
          ? const Padding(padding: EdgeInsets.all(3), child: CircularProgressIndicator(strokeWidth: 2.5, color: F.eis))
          : probe.spielt(kennung)
          ? const Icon(Icons.stop_circle, color: F.violett)
          : const Icon(Icons.headphones, color: F.eis),
    ),
  );
}

const _gme = XTypeGroup(label: 'Audiodateien für den Stift', extensions: ['gme'], mimeTypes: ['application/octet-stream']);
const tonDateien = XTypeGroup(
  label: 'Musik und Hörspiele',
  extensions: ['mp3', 'ogg', 'oga', 'flac', 'wav'],
  mimeTypes: ['audio/*', 'application/ogg'],
);

Future<List<File>> waehleDateien(XTypeGroup art) async => [
  for (final x in await openFiles(acceptedTypeGroups: [art])) File(x.path),
];

Future<List<File>> waehleGme() => waehleDateien(_gme);

/// Legt eine fertige Datei dort ab, wo der Benutzer sie haben will.
Future<bool> speichereUnter(File quelle, String name, String typ) async {
  if (Platform.isAndroid) {
    return await kanal.invokeMethod<bool>('speichern', {'pfad': quelle.path, 'name': name, 'typ': typ}) ?? false;
  }
  final o = await getSaveLocation(suggestedName: name);
  if (o == null) return false;
  await quelle.copy(o.path);
  return true;
}

/// Sichert Dateien vom Stift; liefert die Zahl der gesicherten oder null bei Abbruch.
Future<int?> sichere(Zentrale z, List<String> namen) async {
  AndroidStift? androidZiel;
  String? ordner;
  if (Platform.isAndroid) {
    final u = await kanal.invokeMethod<String>('ordnerWaehlen');
    if (u == null) return null;
    androidZiel = AndroidStift(u);
  } else {
    ordner = await getDirectoryPath(confirmButtonText: 'Hier sichern');
    if (ordner == null) return null;
  }
  final ziel = androidZiel;
  await z.aufStift('Wird gesichert', (s) async {
    for (final n in namen) {
      if (ziel != null) {
        final t = File(p.join(z.ablage.path, 'sichern-$n'));
        try {
          await s.weg(n, t, (_) {});
          await ziel.hin(t, n, (_) {});
        } finally {
          if (await t.exists()) await t.delete();
        }
      } else {
        await s.weg(n, File(p.join(ordner!, n)), (_) {});
      }
    }
  });
  return namen.length;
}

/// Zeigt, was in einer GME-Datei steckt, und spielt die Töne ab.
Future<void> zeigeInhalt(BuildContext c, Zentrale z, String kopf, Future<File> Function(void Function(double) f) hole) =>
    showDialog<void>(context: c, builder: (_) => _InhaltDialog(z, kopf, hole)).whenComplete(Ton.instanz.stopp);

class _InhaltDialog extends StatefulWidget {
  const _InhaltDialog(this.z, this.kopf, this.hole);
  final Zentrale z;
  final String kopf;

  /// Liefert eine vorübergehende Datei, die danach gelöscht wird.
  final Future<File> Function(void Function(double)) hole;
  @override
  State<_InhaltDialog> createState() => _InhaltDialogState();
}

class _InhaltDialogState extends State<_InhaltDialog> {
  GmeDatei? _g;
  File? _f;
  String? _fehler;
  double _anteil = 0;

  @override
  void initState() {
    super.initState();
    _oeffne();
  }

  Future<void> _oeffne() async {
    try {
      _f = await widget.hole((a) {
        if (mounted) setState(() => _anteil = a);
      });
      _g = await GmeDatei.oeffnen(_f!.path);
    } catch (e) {
      _fehler = klartext(e);
    }
    mounted ? setState(() {}) : _raeumAuf();
  }

  void _raeumAuf() => _f?.delete().ignore();

  @override
  void dispose() {
    if (_g != null || _fehler != null) _raeumAuf();
    super.dispose();
  }

  Future<void> _spiele(int i) async {
    if (Ton.instanz.laeuft == '$i') return Ton.instanz.stopp();
    try {
      await Ton.instanz.spiele('$i', '${widget.kopf}-$i.${_g!.medien[i].art}', await _g!.medium(i));
    } catch (e) {
      if (mounted) melde(context, 'Dieser Ton lässt sich nicht abspielen: ${klartext(e)}');
    }
  }

  Future<void> _speichere(int i) async {
    final n = '${widget.kopf.replaceAll(RegExp(r'[^\wäöüÄÖÜß -]'), '')} ${i + 1}.${_g!.medien[i].art}';
    final t = File(p.join(widget.z.ablage.path, 'ton-export'));
    try {
      await t.writeAsBytes(await _g!.medium(i));
      if (await speichereUnter(t, n, 'application/octet-stream') && mounted) melde(context, 'Gespeichert.');
    } catch (e) {
      if (mounted) melde(context, klartext(e));
    } finally {
      if (await t.exists()) await t.delete();
    }
  }

  Widget _liste(GmeDatei g) => ListenableBuilder(
    listenable: Ton.instanz,
    builder: (_, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Produkt ${g.kopf.produktId} · Stand ${datum(g.kopf.datum)}${g.kopf.sprache.isEmpty ? '' : ' · ${g.kopf.sprache}'}\n'
          '${g.medien.length} Töne · Felder ${g.ersteOid} bis ${g.letzteOid}',
          style: const TextStyle(color: F.matt, height: 1.5),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: Material(
            type: MaterialType.transparency,
            child: ListView.builder(
              itemCount: g.medien.length,
              itemBuilder: (_, i) {
                final an = Ton.instanz.laeuft == '$i';
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(an ? Icons.stop : Icons.play_arrow, color: an ? F.violett : F.eis),
                  title: Text('Ton ${i + 1}'),
                  subtitle: Text(
                    '${g.medien[i].art.toUpperCase()} · ${groesse(g.medien[i].laenge)}',
                    style: const TextStyle(color: F.matt),
                  ),
                  trailing: IconButton(
                    tooltip: 'Ton speichern',
                    icon: const Icon(Icons.save_alt, size: 20),
                    onPressed: () => _speichere(i),
                  ),
                  onTap: () => _spiele(i),
                );
              },
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.kopf),
    content: SizedBox(
      width: 480,
      height: 440,
      child: switch ((_fehler, _g)) {
        (final f?, _) => Center(child: Text(f, textAlign: TextAlign.center)),
        (_, final g?) => _liste(g),
        _ => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [const Text('Datei wird geöffnet'), const SizedBox(height: 14), Balken(_anteil)],
        ),
      },
    ),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Schließen'))],
  );
}
