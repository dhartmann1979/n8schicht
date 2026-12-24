import 'package:material_ui/material_ui.dart';

import '../dienste/rechte.dart';
import '../dienste/zentrale.dart';
import 'stift_seite.dart';
import 'stil.dart';

Future<void> zeigeRechte(BuildContext c, Zentrale z) => showDialog<void>(context: c, builder: (_) => _Rechte(z));

class _Rechte extends StatefulWidget {
  const _Rechte(this.z);
  final Zentrale z;
  @override
  State<_Rechte> createState() => _RechteState();
}

class _RechteState extends State<_Rechte> with WidgetsBindingObserver {
  List<Pruefung>? _liste;
  bool _laeuft = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pruefe();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Zurück aus den Systemeinstellungen: gleich nachsehen.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _pruefe();
  }

  Future<void> _pruefe() async {
    if (_laeuft) return;
    _laeuft = true;
    try {
      final l = await pruefeRechte(widget.z, stiftWaehlen: () => stiftOrdnerWaehlen(context, widget.z));
      if (mounted) setState(() => _liste = l);
    } finally {
      _laeuft = false;
    }
  }

  Future<void> _behebe(Pruefung x) async {
    try {
      await x.beheben!();
    } catch (e) {
      if (mounted) melde(context, klartext(e));
    }
    await _pruefe();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Berechtigungen'),
    content: SizedBox(
      width: 460,
      child: _liste == null
          ? const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Balken(null))
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final x in _liste!)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          switch (x.ergebnis) {
                            Ergebnis.gut => const Icon(Icons.check_circle, color: F.gruen),
                            Ergebnis.fehlt => const Icon(Icons.error_outline, color: F.orange),
                            Ergebnis.offen => const Icon(Icons.radio_button_unchecked, color: F.matt),
                          },
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(x.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                const SizedBox(height: 2),
                                Text(x.text, style: const TextStyle(color: F.matt, fontSize: 13, height: 1.4)),
                                if (x.knopf != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: FilledButton(onPressed: () => _behebe(x), child: Text(x.knopf!)),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
    ),
    actions: [
      TextButton(
        onPressed: () {
          setState(() => _liste = null);
          _pruefe();
        },
        child: const Text('Neu prüfen'),
      ),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fertig')),
    ],
  );
}
