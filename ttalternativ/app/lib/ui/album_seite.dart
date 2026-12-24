import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../dienste/katalog.dart';
import '../dienste/ton.dart';
import '../dienste/zentrale.dart';
import '../kern/gme.dart';
import '../kern/oid.dart';
import 'stil.dart';
import 'teile.dart';

class _Stueck {
  _Stueck(this.datei) : name = TextEditingController(text: p.basenameWithoutExtension(datei.path));
  final File datei;
  final TextEditingController name;
}

/// Eigenes Album: Musik hinein, GME und Steuerbogen heraus.
class AlbumSeite extends StatefulWidget {
  const AlbumSeite(this.z, {super.key});
  final Zentrale z;
  @override
  State<AlbumSeite> createState() => _AlbumSeiteState();
}

class _AlbumSeiteState extends State<AlbumSeite> with AutomaticKeepAliveClientMixin {
  final _titel = TextEditingController();
  final _stuecke = <_Stueck>[];
  int? _nummer;
  String? _arbeit;
  double _anteil = 0;

  @override
  bool get wantKeepAlive => true;

  /// Für Vorführungen und Tests: Musik ohne Dateidialog vorbelegen.
  @override
  void initState() {
    super.initState();
    final m = Platform.environment['TT_MUSIK'];
    if (m != null) _stuecke.addAll(m.split(':').map((f) => _Stueck(File(f))));
  }

  @override
  void dispose() {
    _titel.dispose();
    for (final s in _stuecke) {
      s.name.dispose();
    }
    super.dispose();
  }

  String get _name => _titel.text.trim().isEmpty ? 'Mein Album' : _titel.text.trim();

  /// 900 bis 999 nutzt kein gekauftes Produkt; die erste freie Nummer wird es.
  int get _produktId {
    if (_nummer != null) return _nummer!;
    final weg = {
      for (final d in widget.z.inhalt.values) ?d.kopf?.produktId,
      for (final x in widget.z.katalog?.produkte ?? const <Produkt>[])
        for (final d in x.dateien) d.produktId,
    };
    return _nummer = [for (var i = 900; i < 1000; i++) i].firstWhere((i) => !weg.contains(i), orElse: () => 999);
  }

  String get _dateiname =>
      '${_name.replaceAll('ä', 'ae').replaceAll('ö', 'oe').replaceAll('ü', 'ue').replaceAll('ß', 'ss').replaceAll(RegExp('[^A-Za-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '')}_$_produktId';

  Future<void> _hinzu() async {
    try {
      final f = await waehleDateien(tonDateien);
      setState(() => _stuecke.addAll(f.map(_Stueck.new)));
    } catch (e) {
      if (mounted) melde(context, klartext(e));
    }
  }

  Future<File> _baue() async {
    final toene = <Uint8List>[];
    for (final (i, s) in _stuecke.indexed) {
      setState(() => _arbeit = '„${s.name.text}“ wird umgewandelt');
      try {
        toene.add(await Ton.instanz.fuerStift(s.datei.path, (a) => setState(() => _anteil = (i + a) / _stuecke.length)));
      } catch (e) {
        throw '„${s.name.text}“ lässt sich nicht umwandeln: ${klartext(e)}';
      }
    }
    final f = File(p.join(widget.z.ablage.path, 'alben', '$_dateiname.gme'));
    await f.parent.create(recursive: true);
    await f.writeAsBytes(albumBauen(produktId: _produktId, toene: toene), flush: true);
    return f;
  }

  Future<void> _tu(Future<String?> Function() f) async {
    setState(() => _arbeit = 'Einen Moment');
    String? t;
    try {
      t = await f();
    } catch (e) {
      t = klartext(e);
    }
    if (!mounted) return;
    setState(() {
      _arbeit = null;
      _anteil = 0;
    });
    if (t != null) melde(context, t);
  }

  Future<String?> _bogen() async {
    final codes = OidCodes(await rootBundle.load('assets/oid_codes.bin'));
    final pdf = steuerbogen(codes, _name, [
      BogenFeld(_produktId, 'Anmelden'), const BogenFeld(oidAlles, 'Alles abspielen'), const BogenFeld(oidZurueck, 'Zurück'), //
      const BogenFeld(oidWeiter, 'Weiter'), const BogenFeld(oidStopp, 'Stopp'),
    ], [
      for (final (i, s) in _stuecke.indexed) BogenFeld(oidTitel + i, '${i + 1}. ${s.name.text}'),
    ]);
    final f = File(p.join(widget.z.ablage.path, 'bogen.pdf'));
    await f.writeAsBytes(pdf);
    return await speichereUnter(f, '$_dateiname.pdf', 'application/pdf') ? 'Bogen gespeichert. Bitte mit 1200 dpi und 100 % drucken.' : null;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return LayoutBuilder(
      builder: (context, m) {
        final schmal = m.maxWidth < 620;
        final rand = schmal ? 14.0 : 24.0;
        final leer = _stuecke.isEmpty, frei = _arbeit == null && !leer;
        return ListView(
          padding: EdgeInsets.fromLTRB(rand, schmal ? 8 : 22, rand, 28),
          children: [
            Text('Selbst machen', style: titel(24)),
            const SizedBox(height: 6),
            const Text(
              'Aus deiner Musik wird ein Album für den Stift. Dazu druckst du einen Bogen mit Feldern zum Antippen.',
              style: TextStyle(color: F.matt, height: 1.5),
            ),
            const SizedBox(height: 18),
            Platte(
              neon: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _titel,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(labelText: 'Name des Albums', hintText: 'Mein Album'),
                  ),
                  const SizedBox(height: 14),
                  if (!leer)
                    ReorderableListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      buildDefaultDragHandles: false,
                      itemCount: _stuecke.length,
                      onReorderItem: (von, nach) => setState(() => _stuecke.insert(nach, _stuecke.removeAt(von))),
                      itemBuilder: (_, i) => Padding(
                        key: ObjectKey(_stuecke[i]),
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            ReorderableDragStartListener(
                              index: i,
                              child: const Padding(padding: EdgeInsets.fromLTRB(0, 10, 10, 10), child: Icon(Icons.drag_indicator, color: F.matt)),
                            ),
                            SizedBox(width: 26, child: Text('${i + 1}', style: const TextStyle(color: F.matt))),
                            Expanded(child: TextField(controller: _stuecke[i].name)),
                            IconButton(
                              tooltip: 'Entfernen',
                              onPressed: _arbeit != null ? null : () => setState(() => _stuecke.removeAt(i)),
                              icon: const Icon(Icons.close, size: 20, color: F.matt),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: leer
                        ? FilledButton.icon(onPressed: _hinzu, icon: const Icon(Icons.library_music, size: 20), label: const Text('Musik auswählen'))
                        : TextButton.icon(onPressed: _arbeit != null ? null : _hinzu, icon: const Icon(Icons.add, size: 20), label: const Text('Mehr Musik')),
                  ),
                  if (leer)
                    const Padding(
                      padding: EdgeInsets.only(top: 10),
                      child: Text('MP3, OGG, FLAC oder WAV', style: TextStyle(color: F.matt, fontSize: 13)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_arbeit != null)
              Platte(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Text(_arbeit!), const SizedBox(height: 10), Balken(_anteil)],
                ),
              )
            else if (!leer)
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: frei && widget.z.stift != null && !widget.z.beschaeftigt
                        ? () => _tu(() async {
                            await widget.z.dateienAufspielen([await _baue()], titel: _name);
                            return null;
                          })
                        : null,
                    icon: const Icon(Icons.edit, size: 19),
                    label: Text(widget.z.stift == null ? 'Erst Stift anstecken' : 'Auf den Stift'),
                  ),
                  OutlinedButton.icon(onPressed: frei ? () => _tu(_bogen) : null, icon: const Icon(Icons.print_outlined, size: 19), label: const Text('Bogen als PDF')),
                  OutlinedButton.icon(
                    onPressed: frei
                        ? () => _tu(() async {
                            final f = await _baue();
                            return await speichereUnter(f, '$_dateiname.gme', 'application/octet-stream') ? 'Gespeichert.' : null;
                          })
                        : null,
                    icon: const Icon(Icons.save_alt, size: 19),
                    label: const Text('GME-Datei speichern'),
                  ),
                ],
              ),
            if (!leer)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Text(
                  'Produktnummer $_produktId. Album und Bogen gehören zusammen: Änderst du die Reihenfolge, drucke den Bogen neu.',
                  style: const TextStyle(color: F.matt, fontSize: 13, height: 1.5),
                ),
              ),
          ],
        );
      },
    );
  }
}
