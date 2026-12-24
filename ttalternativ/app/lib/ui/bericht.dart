import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../dienste/zentrale.dart';
import 'stil.dart';

/// Kurze Zusammenfassung nach dem Übertragen.
Future<void> zeigeBericht(BuildContext c, Zentrale z, Bericht b) {
  const form = BeveledRectangleBorder(
    side: BorderSide(color: F.linie),
    borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
  );
  if (MediaQuery.sizeOf(c).width >= 620) {
    return showDialog<void>(
      context: c,
      builder: (_) => Dialog(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: _Inhalt(z, b)),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: c,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: F.popup,
    shape: form,
    builder: (_) => _Inhalt(z, b),
  );
}

class _Inhalt extends StatelessWidget {
  const _Inhalt(this.z, this.b);
  final Zentrale z;
  final Bericht b;

  @override
  Widget build(BuildContext context) {
    final gut = b.fehler.isEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(gut ? Icons.check_circle : Icons.error_outline, color: gut ? F.gruen : F.orange, size: 34),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(b.kopf, style: titel(20)),
                    if (b.zeile.isNotEmpty) Text(b.zeile, style: const TextStyle(color: F.matt, height: 1.5)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final a in [...b.fehler, ...b.fertig]) _zeile(a),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: gut
                    ? OutlinedButton(onPressed: () => _auswerfen(context), child: const Text('Auswerfen'))
                    : OutlinedButton(
                        onPressed: () {
                          Navigator.pop(context);
                          z.nochmal(b);
                        },
                        child: const Text('Noch einmal'),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Fertig')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _auswerfen(BuildContext context) async {
    final m = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    final ok = await z.auswerfen();
    m.showSnackBar(
      SnackBar(
        content: Text(
          Platform.isAndroid
              ? 'Hier kannst du den USB-Speicher trennen.'
              : ok
              ? 'Du kannst den Stift jetzt abziehen.'
              : 'Auswerfen ging nicht. Schließe Programme, die auf den Stift zugreifen.',
        ),
      ),
    );
  }

  Widget _zeile(Auftrag a) {
    final fehler = a.schritt == Schritt.fehler;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            fehler ? Icons.close : a.ersetzt ? Icons.upgrade : Icons.check,
            size: 19,
            color: fehler ? F.rot : F.gruen,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.titel),
                if (fehler || a.angetippt || a.ersetzt)
                  Text(
                    fehler ? a.fehler ?? 'Fehlgeschlagen' : [if (a.angetippt) 'mit dem Stift angetippt', if (a.ersetzt) 'neue Fassung'].join(', '),
                    style: TextStyle(fontSize: 12.5, color: fehler ? F.rot : F.matt),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(groesse(a.groesse), style: const TextStyle(color: F.matt, fontSize: 13)),
        ],
      ),
    );
  }
}
