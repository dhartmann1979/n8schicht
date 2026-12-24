/// Berechtigungscheck: prüft, was die App braucht, und behebt, was geht.
library;

import 'dart:io';

import 'package:path/path.dart' as p;

import '../version.dart';
import 'netz.dart';
import 'stift.dart';
import 'update.dart';
import 'zentrale.dart';

enum Ergebnis { gut, fehlt, offen }

class Pruefung {
  Pruefung(this.name, this.ergebnis, this.text, {this.knopf, this.beheben});
  final String name, text;
  final Ergebnis ergebnis;
  final String? knopf;

  /// Behebt das Problem; danach wird neu geprüft.
  final Future<void> Function()? beheben;
}

Future<List<Pruefung>> pruefeRechte(Zentrale z, {required Future<void> Function() stiftWaehlen}) async => [
  await _stift(z, stiftWaehlen),
  await _speicher(z),
  await _updates(),
  await _netz(),
];

Future<Pruefung> _stift(Zentrale z, Future<void> Function() waehlen) async {
  const n = 'Stift lesen und beschreiben';
  final s = z.stift;
  if (s == null) {
    return Pruefung(
      n,
      Ergebnis.offen,
      Platform.isAndroid ? 'Stift anstecken und einmal freigeben.' : 'Es ist kein Stift angesteckt.',
      knopf: Platform.isAndroid ? 'Freigeben' : null,
      beheben: waehlen,
    );
  }
  if (z.beschaeftigt) return Pruefung(n, Ergebnis.gut, 'Der Stift arbeitet gerade.');
  const probe = 'ttalternativ-schreibtest.tmp';
  final f = File(p.join(z.ablage.path, probe));
  try {
    await f.writeAsString('Schreibtest');
    await z.aufStift('Rechte werden geprüft', (s) async {
      await s.hin(f, probe, (_) {});
      await s.loeschen(probe);
    });
    return Pruefung(n, Ergebnis.gut, 'Schreibtest bestanden.');
  } catch (e) {
    if (Platform.isAndroid) return Pruefung(n, Ergebnis.fehlt, 'Die Freigabe reicht nicht aus.', knopf: 'Neu freigeben', beheben: waehlen);
    if (Platform.isLinux && await _nurLesen(s.ort)) {
      return Pruefung(
        n,
        Ergebnis.fehlt,
        'Der Stift ist schreibgeschützt eingehängt.',
        knopf: 'Beheben',
        beheben: () async {
          final r = await Process.run('pkexec', ['mount', '-o', 'remount,rw', s.ort]);
          if (r.exitCode != 0) throw 'Das ging nicht. Zieh den Stift ab und steck ihn neu an.';
        },
      );
    }
    return Pruefung(n, Ergebnis.fehlt, 'Schreiben geht nicht: ${klartext(e)}');
  } finally {
    if (await f.exists()) await f.delete();
  }
}

Future<bool> _nurLesen(String ort) async {
  try {
    for (final l in await File('/proc/mounts').readAsLines()) {
      final t = l.split(' ');
      if (t.length > 3 && t[1].replaceAll(r'\040', ' ') == ort) return t[3].split(',').contains('ro');
    }
  } catch (_) {}
  return false;
}

Future<Pruefung> _speicher(Zentrale z) async {
  const n = 'Eigener Speicher';
  final f = File(p.join(z.ablage.path, '.rechte'));
  try {
    await f.writeAsString('x', flush: true);
    await f.delete();
    return Pruefung(n, Ergebnis.gut, 'Für Bilder, Alben und Zwischenschritte.');
  } catch (e) {
    return Pruefung(
      n,
      Ergebnis.fehlt,
      klartext(e),
      knopf: Platform.isAndroid ? null : 'Beheben',
      beheben: Platform.isAndroid ? null : () => _reparieren(z.ablage.path),
    );
  }
}

Future<Pruefung> _updates() async {
  const n = 'App-Updates installieren';
  if (Platform.isAndroid) {
    final ok = await kanal.invokeMethod<bool>('darfInstallieren') ?? false;
    return ok
        ? Pruefung(n, Ergebnis.gut, 'Erlaubt.')
        : Pruefung(
            n,
            Ergebnis.fehlt,
            'Android fragt einmal, ob TTAlternativ Apps installieren darf. Das gilt nur für die eigenen Updates.',
            knopf: 'Erlauben',
            beheben: () => kanal.invokeMethod<void>('installierenErlauben'),
          );
  }
  return switch (UpdateService.kind) {
    InstallKind.appImage => _dateiPruefen(n, Platform.environment['APPIMAGE']!),
    InstallKind.arch => Pruefung(n, Ergebnis.gut, 'Übernimmt deine Paketverwaltung.'),
    InstallKind.unknown => Pruefung(
      n,
      Ergebnis.fehlt,
      'Der Programmordner ist nicht beschreibbar.',
      knopf: 'Beheben',
      beheben: () => _reparieren(p.dirname(Platform.resolvedExecutable)),
    ),
    _ => Pruefung(n, Ergebnis.gut, 'Möglich.'),
  };
}

Pruefung _dateiPruefen(String n, String pfad) {
  try {
    final t = File('$pfad.recht')..writeAsStringSync('');
    t.deleteSync();
    return Pruefung(n, Ergebnis.gut, 'Möglich.');
  } catch (_) {
    return Pruefung(n, Ergebnis.fehlt, 'Der Ordner des AppImage ist nicht beschreibbar. Verschiebe es in deinen persönlichen Ordner.');
  }
}

/// Eigene Ordner wieder dem angemeldeten Benutzer geben. Nie außerhalb davon.
Future<void> _reparieren(String ordner) async {
  final heim = Platform.environment['HOME'] ?? '';
  if (heim.length < 2 || !p.isWithin(heim, ordner)) {
    throw 'Dieser Ordner gehört dem System. Installiere TTAlternativ neu oder nutze das Paket deiner Distribution.';
  }
  if ((await Process.run('chmod', ['-R', 'u+rwX', ordner])).exitCode == 0) return;
  final id = '${(await Process.run('id', ['-u'])).stdout}'.trim();
  final r = await Process.run('pkexec', ['chown', '-R', '--no-dereference', id, ordner]);
  if (r.exitCode != 0) throw 'Die Rechte ließen sich nicht ändern.';
  await Process.run('chmod', ['-R', 'u+rwX', ordner]);
}

Future<Pruefung> _netz() async {
  const n = 'Katalog und GitHub erreichbar';
  final c = httpClient();
  try {
    for (final u in ['https://cdn.ravensburger.de/db/tiptoi2.csv', 'https://github.com/$repo']) {
      final r = await (await c.headUrl(Uri.parse(u))).close().timeout(const Duration(seconds: 12));
      if (r.statusCode >= 400) throw 'Fehler ${r.statusCode} bei ${Uri.parse(u).host}';
    }
    return Pruefung(n, Ergebnis.gut, 'Beide Server antworten.');
  } catch (e) {
    return Pruefung(n, Ergebnis.fehlt, klartext(e));
  } finally {
    c.close(force: true);
  }
}
