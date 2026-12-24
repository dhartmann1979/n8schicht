import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../version.dart';

/// Nur diese Server liefern Audiodateien, Firmware, Bilder und Beschreibungen.
const _erlaubt = {'cdn.ravensburger.de', 'ravensburger.cloud', 'www.ravensburger.de'};

HttpClient httpClient() => HttpClient()
  ..userAgent = 'TTAlternativ/$appVersion'
  ..connectionTimeout = const Duration(seconds: 20);

Uri pruefeAdresse(String url) {
  final u = Uri.parse(url);
  if (u.scheme != 'https' || !_erlaubt.contains(u.host)) throw 'Unerwartete Adresse: ${u.host}';
  return u;
}

Future<List<int>> holeBytes(String url) async {
  final c = httpClient();
  try {
    final r = await (await c.getUrl(pruefeAdresse(url))).close().timeout(const Duration(seconds: 30));
    if (r.statusCode != 200) throw 'Der Server meldet Fehler ${r.statusCode}.';
    final b = BytesBuilder(copy: false);
    await r.timeout(const Duration(seconds: 30)).forEach(b.add);
    return b.takeBytes();
  } finally {
    c.close(force: true);
  }
}

Future<String> holeCsv(String url) async => latin1.decode(await holeBytes(url));

/// Lädt nach [ziel]; erst wenn alles da ist, bekommt die Datei ihren Namen.
Future<void> ladeDatei(String url, File ziel, {int? groesse, void Function(int)? fortschritt, bool Function()? abbruch}) async {
  final c = httpClient();
  final teil = File('${ziel.path}.part');
  try {
    await ziel.parent.create(recursive: true);
    final r = await (await c.getUrl(pruefeAdresse(url))).close().timeout(const Duration(seconds: 30));
    if (r.statusCode != 200) throw 'Der Server meldet Fehler ${r.statusCode}.';
    final s = teil.openWrite();
    var n = 0;
    try {
      await for (final t in r.timeout(const Duration(seconds: 45))) {
        if (abbruch?.call() ?? false) throw 'Abgebrochen';
        s.add(t);
        n += t.length;
        fortschritt?.call(n);
      }
      await s.flush();
    } finally {
      await s.close();
    }
    final soll = groesse ?? (r.contentLength > 0 ? r.contentLength : n);
    if (n != soll) throw 'Der Download ist unvollständig.';
    await teil.rename(ziel.path);
  } catch (_) {
    if (await teil.exists()) await teil.delete();
    rethrow;
  } finally {
    c.close(force: true);
  }
}
