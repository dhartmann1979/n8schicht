import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'dienste/update.dart';
import 'dienste/zentrale.dart';
import 'ui/stil.dart';
import 'ui/rahmen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const ['Schriften Exo 2 und IBM Plex Sans, tttool'], await rootBundle.loadString('assets/lizenzen.txt'));
  });
  final z = await Zentrale.starten();
  UpdateService.instance.start(enabled: z.autoUpdate);
  runApp(TTAlternativ(z));
}

class TTAlternativ extends StatelessWidget {
  const TTAlternativ(this.z, {super.key});
  final Zentrale z;
  @override
  Widget build(BuildContext context) => MaterialApp(title: 'TTAlternativ', debugShowCheckedModeBanner: false, theme: thema(), home: Rahmen(z));
}
