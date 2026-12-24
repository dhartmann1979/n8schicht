import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../dienste/firmware.dart';
import '../dienste/stift.dart';
import '../dienste/zentrale.dart';
import 'katalog_seite.dart';
import 'stil.dart';
import 'teile.dart';

Future<void> stiftOrdnerWaehlen(BuildContext c, Zentrale z) async {
  try {
    if (Platform.isAndroid) {
      final s = await AndroidStift.waehlen();
      if (s == null) return;
      await z.verbinden(s);
      if (c.mounted && z.info.seriennummer.isEmpty) {
        melde(c, 'Hier fehlen die Kenndaten des Stifts. Ist das wirklich sein Hauptordner?');
      }
      return;
    }
    final o = await getDirectoryPath(confirmButtonText: 'Das ist der Stift');
    if (o == null) return;
    if (!LaufwerkStift.istStift(o)) {
      if (c.mounted) melde(c, 'In diesem Ordner fehlen die Kenndaten eines Stifts.');
      return;
    }
    await z.verbinden(LaufwerkStift(o));
    await z.merken();
  } catch (e) {
    if (c.mounted) melde(c, klartext(e));
  }
}

class StiftSeite extends StatefulWidget {
  const StiftSeite(this.z, this.zumKatalog, {super.key, this.zahnrad});
  final Widget? zahnrad;
  final Zentrale z;
  final VoidCallback zumKatalog;
  @override
  State<StiftSeite> createState() => _StiftSeiteState();
}

class _StiftSeiteState extends State<StiftSeite> {
  final _wahl = <String>{};
  Zentrale get z => widget.z;

  Future<void> _tu(Future<String?> Function() f) async {
    try {
      final t = await f();
      if (t != null && mounted) melde(context, t);
    } catch (e) {
      if (mounted) melde(context, klartext(e));
    }
  }

  Widget _ohneStift(double rand) => Center(
    child: SingleChildScrollView(
      padding: EdgeInsets.all(rand),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          children: [
            Image.asset('assets/icon/icon_256.png', width: 112, height: 112),
            const SizedBox(height: 22),
            Text('Steck deinen Stift an', style: titel(27), textAlign: TextAlign.center),
            const SizedBox(height: 10),
            Text(
              Platform.isAndroid
                  ? 'Verbinde ihn mit einem USB-Adapter (OTG) und schalte ihn ein. Tippe dann auf „Stift freigeben“ und wähle links im Menü das Laufwerk „tiptoi“. Das ist nur beim ersten Mal nötig.'
                  : 'Verbinde ihn mit dem USB-Kabel und schalte ihn ein. Er erscheint hier nach wenigen Sekunden von selbst.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: F.matt, height: 1.5),
            ),
            const SizedBox(height: 24),
            Platform.isAndroid
                ? FilledButton.icon(
                    onPressed: () => stiftOrdnerWaehlen(context, z),
                    icon: const Icon(Icons.usb),
                    label: const Text('Stift freigeben'),
                  )
                : TextButton(onPressed: () => stiftOrdnerWaehlen(context, z), child: const Text('Er erscheint nicht? Ordner selbst wählen')),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, m) {
      final schmal = m.maxWidth < 620;
      final rand = schmal ? 14.0 : 24.0;
      if (z.stift == null) {
        return Stack(
          children: [
            Positioned.fill(child: _ohneStift(rand)),
            if (widget.zahnrad != null) Positioned(right: 6, top: 6, child: widget.zahnrad!),
          ],
        );
      }
      final dateien = z.inhalt.values.toList()..sort((a, b) => _name(a).toLowerCase().compareTo(_name(b).toLowerCase()));
      _wahl.removeWhere((n) => !z.inhalt.containsKey(n.toLowerCase()));
      return ListView(
        padding: EdgeInsets.fromLTRB(rand, schmal ? 8 : 22, rand, 28),
        children: [
          _kopfkarte(schmal),
          const SizedBox(height: 14),
          _firmware(schmal),
          if (z.angetippt.isNotEmpty && !z.laeuft) ...[const SizedBox(height: 14), _angetippt()],
          const SizedBox(height: 20),
          _werkzeuge(dateien),
          const SizedBox(height: 6),
          if (dateien.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 36),
              child: Column(
                children: [
                  const Text('Der Stift ist noch leer.', style: TextStyle(color: F.matt)),
                  const SizedBox(height: 14),
                  FilledButton(onPressed: widget.zumKatalog, child: const Text('Im Katalog aussuchen')),
                ],
              ),
            ),
          for (final d in dateien) _zeile(d),
        ],
      );
    },
  );

  String _name(StiftDatei d) => z.katalog?.nachDatei[d.name.toLowerCase()]?.$1.titel ?? p.basenameWithoutExtension(d.name).replaceAll('_', ' ');

  Widget _kopfkarte(bool schmal) {
    final i = z.info;
    final n = z.updates.length;
    final fakten = [
      ('Seriennummer', i.seriennummer),
      ('Firmware', i.firmware),
      ('Sprache', switch (i.sprache) { 'GERMAN' => 'Deutsch', 'FRENCH' => 'Französisch', 'DUTCH' => 'Niederländisch', 'ITALIAN' || 'ITALIA' => 'Italienisch', _ => i.sprache }),
      ('Prozessor', i.prozessor),
      (Platform.isAndroid ? 'Freigabe' : 'Laufwerk', Platform.isAndroid ? 'Erteilt' : z.stift!.ort),
    ];
    return Platte(
      neon: true,
      innen: schmal ? const EdgeInsets.fromLTRB(16, 8, 8, 16) : const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Mein Stift', style: titel(24))),
              IconButton(
                tooltip: 'Neu einlesen',
                onPressed: z.beschaeftigt ? null : () => _tu(() async => z.stiftLesen().then((_) => null)),
                icon: const Icon(Icons.refresh, color: F.matt),
              ),
              _auswurf(
                schmal,
                z.beschaeftigt
                    ? null
                    : () => _tu(() async {
                        final ok = await z.auswerfen();
                        if (Platform.isAndroid) return 'Hier kannst du den USB-Speicher trennen.';
                        return ok ? 'Du kannst den Stift jetzt abziehen.' : 'Auswerfen ging nicht. Schließe Programme, die auf den Stift zugreifen.';
                      }),
              ),
              ?widget.zahnrad,
            ],
          ),
          const SizedBox(height: 12),
          if (i.gesamt > 0) ...[
            Balken(i.belegt / i.gesamt, hoehe: 10),
            const SizedBox(height: 8),
            Text('${groesse(i.frei)} frei von ${groesse(i.gesamt)} · ${z.inhalt.length} ${z.inhalt.length == 1 ? 'Audiodatei' : 'Audiodateien'}', style: const TextStyle(color: F.matt)),
          ] else
            Text('${z.inhalt.length} ${z.inhalt.length == 1 ? 'Audiodatei' : 'Audiodateien'}', style: const TextStyle(color: F.matt)),
          const SizedBox(height: 16),
          Wrap(
            spacing: schmal ? 20 : 28,
            runSpacing: 12,
            children: [
              for (final (k, v) in fakten)
                if (v.isNotEmpty)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(k, style: const TextStyle(color: F.matt, fontSize: 12.5)),
                      const SizedBox(height: 2),
                      SelectableText(v, style: const TextStyle(fontWeight: FontWeight.w600)),
                    ],
                  ),
            ],
          ),
          if (n > 0) ...[
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () => z.uebertragen(z.updates),
              icon: const Icon(Icons.upgrade, size: 20),
              label: Text(n == 1 ? 'Einen Titel aktualisieren' : '$n Titel aktualisieren'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _auswurf(bool schmal, VoidCallback? tun) => schmal
      ? IconButton(tooltip: 'Auswerfen', onPressed: tun, icon: const Icon(Icons.eject, color: F.eis))
      : TextButton.icon(onPressed: tun, icon: const Icon(Icons.eject, size: 20), label: const Text('Auswerfen'));

  Widget _angetippt() {
    final l = z.angetippteDateien();
    final namen = {for (final (x, _) in l) x.titel};
    final fremd = z.angetippt.where((n) => !l.any((e) => e.$2.produktId == n));
    return Platte(
      innen: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(
        children: [
          const Icon(Icons.touch_app_outlined, color: F.violett),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Angetippt, aber noch nicht auf dem Stift', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                  [...namen, if (fremd.isNotEmpty) 'Nicht im Katalog: Produkt ${fremd.join(', ')}'].join('\n'),
                  style: const TextStyle(color: F.matt, fontSize: 13, height: 1.4),
                ),
              ],
            ),
          ),
          if (l.isNotEmpty) FilledButton(onPressed: z.beschaeftigt ? null : z.angetippteLaden, child: const Text('Laden')),
        ],
      ),
    );
  }

  Widget _firmware(bool schmal) {
    final (lage, a) = z.firmware;
    final laeuft = z.firmwareText != null;
    final (symbol, farbe, kopf, text) = laeuft
        ? (Icons.memory, F.eis, z.firmwareText!, 'Bitte den Stift angesteckt lassen.')
        : a != null && z.wartendeFirmware.contains(a.dateiname) && lage == FirmwareLage.neuere
        ? (Icons.power_settings_new, F.violett, 'Firmware ${a.version} liegt bereit', 'Auswerfen, Kabel abziehen und den Stift einschalten. Er spielt sie selbst ein. Dabei nicht ausschalten.')
        : switch (lage) {
            FirmwareLage.neuere => (Icons.system_update_alt, F.orange, 'Firmware ${a!.version} ist verfügbar', 'Installiert ist ${z.info.firmware}.'),
            FirmwareLage.aktuell => (Icons.verified_outlined, F.gruen, 'Firmware ist aktuell', 'Installiert ist ${z.info.firmware}.'),
            FirmwareLage.unbekannt => (Icons.memory, F.matt, 'Keine passende Firmware bekannt', 'Für diesen Stift bietet die App bewusst kein Update an. Nutze dafür den Manager von Ravensburger.'),
          };
    final bereit = lage == FirmwareLage.neuere && !laeuft && !z.wartendeFirmware.contains(a!.dateiname);
    final knopf = FilledButton(
      onPressed: !bereit || z.beschaeftigt
          ? null
          : () async {
              final ja = await frage(
                context,
                'Firmware aktualisieren?',
                'Von ${z.info.firmware} auf ${a.version}, direkt vom Server von Ravensburger.\n\n'
                    'Lege vorher volle Batterien ein oder lade den Akku. Geht der Stift beim Einspielen aus, kann er dauerhaft kaputtgehen. TTAlternativ ist kein Produkt von Ravensburger; du machst das auf eigene Gefahr.',
                'Aktualisieren',
              );
              if (!ja || !mounted) return;
              final ok = await z.firmwareUebertragen(a);
              if (mounted) melde(context, ok ? 'Fertig kopiert. Jetzt auswerfen, abziehen und den Stift einschalten.' : z.firmwareFehler ?? 'Das ging nicht.');
            },
      child: const Text('Aktualisieren'),
    );
    return Platte(
      innen: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(symbol, color: farbe),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(kopf, style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(text, style: const TextStyle(color: F.matt, fontSize: 13, height: 1.4)),
                  ],
                ),
              ),
              if (bereit && !schmal) knopf,
            ],
          ),
          if (bereit && schmal) Padding(padding: const EdgeInsets.only(top: 12), child: knopf),
          if (laeuft) Padding(padding: const EdgeInsets.only(top: 12), child: Balken(z.firmwareAnteil)),
        ],
      ),
    );
  }

  Widget _werkzeuge(List<StiftDatei> alle) {
    final frei = !z.beschaeftigt;
    if (_wahl.isEmpty) {
      return Row(
        children: [
          Expanded(child: Text('Inhalte', style: titel(20))),
          if (z.sperre != null) Text(z.sperre!, style: const TextStyle(color: F.eis)),
          PopupMenuButton<int>(
            tooltip: 'Mehr',
            color: F.popup,
            enabled: frei,
            icon: const Icon(Icons.more_horiz, color: F.matt),
            onSelected: (i) => switch (i) {
              0 => setState(() => _wahl.addAll(alle.map((d) => d.name))),
              1 => _tu(() async {
                final n = await sichere(z, [for (final d in alle) d.name]);
                return n == null ? null : '$n Dateien gesichert.';
              }),
              _ => _tu(() async {
                final f = await waehleGme();
                if (f.isNotEmpty) await z.dateienAufspielen(f);
                return null;
              }),
            },
            itemBuilder: (_) => [
              if (alle.isNotEmpty) const PopupMenuItem(value: 0, child: Text('Alle auswählen')),
              if (alle.isNotEmpty) const PopupMenuItem(value: 1, child: Text('Alles sichern')),
              const PopupMenuItem(value: 2, child: Text('GME-Dateien aufspielen')),
            ],
          ),
        ],
      );
    }
    final summe = _wahl.fold(0, (s, n) => s + (z.inhalt[n.toLowerCase()]?.groesse ?? 0));
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('${_wahl.length} ausgewählt · ${groesse(summe)}', style: const TextStyle(fontWeight: FontWeight.w600)),
        OutlinedButton.icon(
          onPressed: !frei
              ? null
              : () => _tu(() async {
                  final n = await sichere(z, _wahl.toList());
                  return n == null ? null : '$n Dateien gesichert.';
                }),
          icon: const Icon(Icons.save_alt, size: 19),
          label: const Text('Sichern'),
        ),
        OutlinedButton.icon(
          onPressed: !frei
              ? null
              : () async {
                  final n = _wahl.length;
                  if (!await frage(context, n == 1 ? 'Datei löschen?' : '$n Dateien löschen?', 'Sie werden vom Stift entfernt. Titel aus dem Katalog kannst du jederzeit neu laden, eigene Alben nur mit einer Sicherung.', 'Löschen', gefahr: true)) return;
                  await _tu(() async {
                    await z.loeschen(_wahl.toList());
                    return 'Gelöscht.';
                  });
                },
          icon: const Icon(Icons.delete_outline, size: 19, color: F.rot),
          label: const Text('Löschen'),
        ),
        if (_wahl.length == 1)
          OutlinedButton.icon(
            onPressed: !frei ? null : () => _toene(z.inhalt[_wahl.first.toLowerCase()]!),
            icon: const Icon(Icons.queue_music, size: 19),
            label: const Text('Alle Töne'),
          ),
        TextButton(onPressed: () => setState(_wahl.clear), child: const Text('Fertig')),
      ],
    );
  }

  Future<void> _toene(StiftDatei d) async {
    await z.probe.stopp();
    if (!mounted) return;
    await zeigeInhalt(context, z, _name(d), (f) async {
      final t = File(p.join(z.ablage.path, 'hoeren-${d.name}'));
      await z.aufStift('Wird gelesen', (s) => s.weg(d.name, t, (n) => f(n / d.groesse)));
      return t;
    });
  }

  Widget _zeile(StiftDatei d) {
    final e = z.katalog?.nachDatei[d.name.toLowerCase()];
    final an = _wahl.contains(d.name);
    final veraltet = e != null && Zentrale.dateiVeraltet(e.$2, d);
    void um() => setState(() => an ? _wahl.remove(d.name) : _wahl.add(d.name));
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Platte(
        innen: EdgeInsets.zero,
        schraege: 10,
        aktiv: an,
        child: InkWell(
          onTap: um,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
            child: Row(
              children: [
                SizedBox(width: 48, height: 48, child: ClipRect(child: Titelbild(z, e?.$1))),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_name(d), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 3),
                      Text(
                        [groesse(d.groesse), if (d.kopf == null) 'nicht lesbar' else if (d.kopf!.datum.isNotEmpty) 'Stand ${datum(d.kopf!.datum)}', if (d.kopf?.eigene ?? false) 'Eigenes Album'].join(' · '),
                        style: const TextStyle(color: F.matt, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                if (veraltet)
                  IconButton(
                    tooltip: 'Neue Fassung laden',
                    onPressed: () => z.uebertragen([e.$1]),
                    icon: const Icon(Icons.upgrade, color: F.orange),
                  ),
                IconButton(
                  tooltip: 'Reinhören',
                  onPressed: z.beschaeftigt || d.kopf == null
                      ? null
                      : () => _tu(() async {
                          await z.probe.stift(z.stift!, d.name, d.groesse);
                          return null;
                        }),
                  icon: HoerSymbol(z.probe, 's:${d.name}'),
                ),
                Padding(padding: const EdgeInsets.only(left: 4, right: 10), child: Haken(an)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
