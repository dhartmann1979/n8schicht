import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dienste/update.dart';
import '../dienste/zentrale.dart';
import '../version.dart';
import 'rechte_fenster.dart';
import 'stil.dart';

const _projekt = 'https://github.com/$repo/tree/main/ttalternativ';

Future<void> zeigeUpdate(BuildContext c, Zentrale z, UpdateInfo i) async {
  final u = UpdateService.instance;
  final ja = await frage(
    c,
    'Version ${i.version} ist da',
    u.canInstallInApp ? 'Die neue Version ist geladen und geprüft. Jetzt installieren?' : 'Auf dieser Installation übernimmt das die Paketverwaltung. Release-Seite öffnen?',
    u.canInstallInApp ? 'Installieren' : 'Öffnen',
  );
  if (!ja) return;
  if (!u.canInstallInApp) {
    await launchUrl(Uri.parse(i.pageUrl), mode: LaunchMode.externalApplication);
    return;
  }
  if (z.beschaeftigt) {
    if (c.mounted) melde(c, 'Der Stift ist noch beschäftigt. Installiere danach über die Einstellungen.');
    return;
  }
  final fehler = await u.install();
  if (c.mounted && (fehler ?? u.message) != null) melde(c, fehler ?? u.message!);
}

Future<void> zeigeEinstellungen(BuildContext c, Zentrale z) => showDialog<void>(
  context: c,
  builder: (d) => AlertDialog(
    title: const Text('Einstellungen'),
    content: SizedBox(
      width: 460,
      child: ListenableBuilder(
        listenable: Listenable.merge([z, UpdateService.instance]),
        builder: (_, _) {
          final u = UpdateService.instance;
          final arbeitet = u.state == UpdateState.checking || u.state == UpdateState.downloading || u.state == UpdateState.installing;
          return Material(
            type: MaterialType.transparency,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('App automatisch aktualisieren'),
                    subtitle: const Text('Prüft beim Start und stündlich auf GitHub. Installiert wird erst, wenn du zustimmst.', style: TextStyle(color: F.matt)),
                    value: z.autoUpdate,
                    onChanged: (an) {
                      z.autoUpdate = an;
                      z.merken();
                      an ? u.start(enabled: true) : u.stop();
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Angetippte Bücher automatisch laden'),
                    subtitle: const Text('Tippe das Anmeldezeichen eines neuen Buchs mit dem Stift an und stecke ihn danach an.', style: TextStyle(color: F.matt)),
                    value: z.autoHolen,
                    onChanged: (an) {
                      z.autoHolen = an;
                      z.merken();
                    },
                  ),
                  const SizedBox(height: 8),
                  Text('Version ${UpdateService.current}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(
                    u.message ?? (u.lastCheck == null ? 'Noch nicht geprüft' : 'Du hast die neueste Version.'),
                    style: const TextStyle(color: F.matt),
                  ),
                  if (u.state == UpdateState.downloading) Padding(padding: const EdgeInsets.only(top: 8), child: Balken(u.progress)),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: arbeitet
                        ? null
                        : () => u.state == UpdateState.ready && u.available != null ? zeigeUpdate(c, z, u.available!) : u.checkAndPrepare(manual: true),
                    child: Text(u.state == UpdateState.ready ? 'Update installieren' : 'Jetzt prüfen'),
                  ),
                  const Divider(height: 36, color: F.linie),
                  OutlinedButton.icon(
                    onPressed: () => zeigeRechte(c, z),
                    icon: const Icon(Icons.shield_outlined, size: 20),
                    label: const Text('Berechtigungen prüfen'),
                  ),
                  const SizedBox(height: 18),
                  Text('Zwischenspeicher: ${groesse(z.speicher.groesse)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  const Text('Katalog, Bilder, Beschreibungen und Hörproben für schnelles Öffnen und ohne Internet.', style: TextStyle(color: F.matt, height: 1.4)),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () {
                      z.speicher.leeren();
                      z.merken();
                    },
                    child: const Text('Leeren'),
                  ),
                  const Divider(height: 36, color: F.linie),
                  const Text(
                    'TTAlternativ ist ein inoffizielles Programm und gehört nicht zu Ravensburger. „tiptoi“ ist eine Marke der Ravensburger AG. '
                    'Audiodateien, Bilder und Firmware lädt die App direkt von deren Servern.',
                    style: TextStyle(color: F.matt, fontSize: 13, height: 1.5),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    children: [
                      TextButton(
                        onPressed: () => launchUrl(Uri.parse('$_projekt/docs/Handbuch.md'), mode: LaunchMode.externalApplication),
                        child: const Text('Handbuch'),
                      ),
                      TextButton(onPressed: () => _text(c, 'Impressum', impressum), child: const Text('Impressum')),
                      TextButton(onPressed: () => _text(c, 'Datenschutz', datenschutz), child: const Text('Datenschutz')),
                      TextButton(
                        onPressed: () => showLicensePage(context: c, applicationName: 'TTAlternativ', applicationVersion: appVersion),
                        child: const Text('Lizenzen'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
    actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Schließen'))],
  ),
);

void _text(BuildContext c, String kopf, String text) => showDialog<void>(
  context: c,
  builder: (d) => AlertDialog(
    title: Text(kopf),
    content: SizedBox(width: 460, child: SingleChildScrollView(child: SelectableText(text, style: const TextStyle(height: 1.5)))),
    actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Schließen'))],
  ),
);

const impressum = 'Dennis Prohl\nE-Mail: info(at)auf-der-nachtschicht.de\n\nPrivates, nicht kommerzielles Projekt.';

const datenschutz =
    'Die App sammelt keine Daten über dich, hat kein Konto und keine Werbung.\n\n'
    'Verbindungen baut sie nur hierhin auf:\n'
    '• cdn.ravensburger.de: Katalogliste, Audiodateien und Firmware\n'
    '• ravensburger.cloud: Vorschaubilder\n'
    '• www.ravensburger.de: Kurzbeschreibung, wenn du einen Titel antippst\n'
    '• github.com: Updates der App, abschaltbar\n\n'
    'Dabei sehen diese Server wie bei jedem Aufruf deine IP-Adresse und den Namen der App. '
    'Seriennummer und Inhalt deines Stifts verlassen dein Gerät nicht. Einstellungen, Zwischenspeicher (verschlüsselt) und eigene Alben liegen nur lokal.';
