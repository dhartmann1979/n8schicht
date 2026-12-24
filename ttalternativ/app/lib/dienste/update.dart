/// Automatische Aktualisierung aus den GitHub-Releases.
///
/// Prüft beim Start und danach zu jeder vollen Stunde, ob es ein neueres
/// Release gibt. Ist eines da, wird das passende Paket für diese
/// Installationsart geladen und gegen `SHA256SUMS` aus demselben Release
/// geprüft. Erst dann wird installiert:
///
/// * Linux AppImage: Datei wird ersetzt, Neustart.
/// * Linux portabel (tar.gz / install.sh): Ordner wird ersetzt, Neustart.
/// * Linux .deb / .rpm: Installation über `pkexec` (Passwortabfrage des
///   Systems), Neustart.
/// * macOS: das DMG wird geöffnet (App in „Programme“ ziehen).
/// * Android: Der System-Installer zeigt das Update an (Android prüft selbst,
///   dass es mit demselben Schlüssel signiert ist).
/// * Arch (PKGBUILD): Hinweis mit Link zur Release-Seite.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../version.dart' as v;

enum InstallKind {
  appImage,
  linuxPortable,
  deb,
  rpm,
  arch,
  macos,
  android,
  unknown,
}

class UpdateInfo {
  UpdateInfo(this.version, this.notes, this.pageUrl, this.assets);
  final String version;
  final String notes;
  final String pageUrl;

  /// Dateiname → Download-Adresse
  final Map<String, String> assets;
}

enum UpdateState { idle, checking, downloading, ready, installing, error }

class UpdateService extends ChangeNotifier {
  UpdateService._();
  static final instance = UpdateService._();

  static const repo = v.repo;
  static const _platform = MethodChannel('ttalternativ/platform');

  /// Installierte Version (zum Testen per TT_UPDATE_CURRENT überschreibbar).
  static String get current =>
      Platform.environment['TT_UPDATE_CURRENT'] ?? v.appVersion;

  UpdateState state = UpdateState.idle;
  UpdateInfo? available;
  double? progress;
  String? message;
  DateTime? lastCheck;
  String? _file;
  bool enabled = true;
  Timer? _timer;
  String? _announced;

  /// Wird aufgerufen, wenn ein Update geladen und geprüft ist (einmal je
  /// Version). Die Oberfläche fragt dann nach dem Neustart.
  void Function(UpdateInfo info)? onReady;

  bool get canInstallInApp => switch (kind) {
    InstallKind.arch || InstallKind.unknown => false,
    _ => true,
  };

  // ---------------------------------------------------------------- Zeitplan

  /// Prüft gleich (kurz nach dem Start) und dann zu jeder vollen Stunde.
  void start({required bool enabled}) {
    this.enabled = enabled;
    _timer?.cancel();
    if (!enabled || Platform.environment['TT_NO_UPDATE'] == '1') return;
    _cleanupOld();
    Timer(const Duration(seconds: 8), () => checkAndPrepare());
    _scheduleHourly();
  }

  void stop() {
    enabled = false;
    _timer?.cancel();
    _timer = null;
  }

  void _scheduleHourly() {
    final now = DateTime.now();
    final next = DateTime(now.year, now.month, now.day, now.hour + 1);
    _timer = Timer(next.difference(now), () {
      checkAndPrepare();
      _scheduleHourly();
    });
  }

  /// Prüfen und – wenn es etwas Neues gibt – laden und prüfen.
  Future<void> checkAndPrepare({bool manual = false}) async {
    if (state == UpdateState.checking ||
        state == UpdateState.downloading ||
        state == UpdateState.installing) {
      return;
    }
    final info = await check();
    if (info == null) return;
    if (state == UpdateState.ready && available?.version == info.version) {
      if (manual) onReady?.call(info);
      return;
    }
    if (!canInstallInApp) {
      _set(UpdateState.idle, msg: 'Version ${info.version} ist erschienen.');
      if (_announced != info.version || manual) {
        _announced = info.version;
        onReady?.call(info);
      }
      return;
    }
    await download(info);
    if (state == UpdateState.ready && (_announced != info.version || manual)) {
      _announced = info.version;
      onReady?.call(info);
    }
  }

  // ------------------------------------------------------------------ Prüfen

  /// Liefert das neueste Release, wenn es neuer ist als die laufende Version.
  Future<UpdateInfo?> check() async {
    final wasReady = state == UpdateState.ready ? available?.version : null;
    _set(UpdateState.checking);
    try {
      final alle = jsonDecode(
        await _getText('https://api.github.com/repos/$repo/releases?per_page=100'),
      ) as List;
      final j = neuestes(alle.cast<Map<String, dynamic>>());
      lastCheck = DateTime.now();
      final tag = '${j?['tag_name'] ?? ''}'.replaceFirst(v.tagVorsatz, '');
      if (j == null || compare(tag, current) <= 0) {
        available = null;
        _set(UpdateState.idle, msg: null);
        return null;
      }
      final assets = <String, String>{
        for (final a in (j['assets'] as List? ?? []))
          '${a['name']}': '${a['browser_download_url']}',
      };
      final info = UpdateInfo(
        tag,
        '${j['body'] ?? ''}',
        '${j['html_url'] ?? 'https://github.com/$repo/releases'}',
        assets,
      );
      available = info;
      if (wasReady == tag) {
        _set(UpdateState.ready, msg: 'Version $tag ist bereit.');
      } else if (state == UpdateState.checking) {
        _set(UpdateState.idle);
      }
      return info;
    } catch (e) {
      _set(UpdateState.error, msg: '$e');
      return null;
    }
  }

  /// Das Repository enthält auch andere Projekte: Es zählen nur fertige
  /// Releases mit dem Tag dieser App.
  static Map<String, dynamic>? neuestes(List<Map<String, dynamic>> alle) {
    String version(Map<String, dynamic> r) =>
        '${r['tag_name']}'.substring(v.tagVorsatz.length);
    final passend = alle
        .where((r) =>
            '${r['tag_name']}'.startsWith(v.tagVorsatz) &&
            r['draft'] != true &&
            r['prerelease'] != true)
        .toList()
      ..sort((a, b) => compare(version(b), version(a)));
    return passend.firstOrNull;
  }

  /// Vergleicht Versionen wie 0.3.0, 0.3.1-beta.2 (semantisch).
  static int compare(String a, String b) {
    List<String> split(String v) => v.split('-');
    final pa = split(a), pb = split(b);
    final na = pa.first.split('.').map((s) => int.tryParse(s) ?? 0).toList();
    final nb = pb.first.split('.').map((s) => int.tryParse(s) ?? 0).toList();
    for (var i = 0; i < 3; i++) {
      final x = i < na.length ? na[i] : 0, y = i < nb.length ? nb[i] : 0;
      if (x != y) return x.compareTo(y);
    }
    // Ohne Vorabkennung ist neuer als mit (0.3.0 > 0.3.0-beta)
    if (pa.length == 1 && pb.length > 1) return 1;
    if (pa.length > 1 && pb.length == 1) return -1;
    if (pa.length > 1 && pb.length > 1) {
      return pa.sublist(1).join('-').compareTo(pb.sublist(1).join('-'));
    }
    return 0;
  }

  // ------------------------------------------------------- Installationsart

  static InstallKind? _kind;
  static InstallKind get kind => _kind ??= detectKind();

  static InstallKind detectKind() {
    if (Platform.isAndroid) return InstallKind.android;
    if (Platform.isMacOS) return InstallKind.macos;
    final exe = Platform.resolvedExecutable;
    final dir = p.dirname(exe);
    if (Platform.isLinux) {
      if ((Platform.environment['APPIMAGE'] ?? '').isNotEmpty) {
        return InstallKind.appImage;
      }
      if (dir == '/opt/ttalternativ') {
        if (File('/var/lib/dpkg/info/ttalternativ.list').existsSync()) {
          return InstallKind.deb;
        }
        if (_ok('rpm', ['-q', 'ttalternativ'])) return InstallKind.rpm;
        if (_ok('pacman', ['-Q', 'ttalternativ-bin'])) {
          return InstallKind.arch;
        }
      }
      if (_writable(p.dirname(dir))) return InstallKind.linuxPortable;
    }
    return InstallKind.unknown;
  }

  static bool _ok(String exe, List<String> args) {
    try {
      return Process.runSync(exe, args).exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  static bool _writable(String dir) {
    try {
      final f = File(p.join(dir, '.tt-write-test-$pid'));
      f.writeAsStringSync('');
      f.deleteSync();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Name der passenden Release-Datei.
  static String? assetFor(InstallKind k, String v) => switch (k) {
    InstallKind.appImage => 'TTAlternativ-$v-x86_64.AppImage',
    InstallKind.linuxPortable => 'TTAlternativ-$v-linux-x86_64.tar.gz',
    InstallKind.deb => 'ttalternativ_${v}_amd64.deb',
    InstallKind.rpm => 'ttalternativ-$v-1.x86_64.rpm',
    InstallKind.macos => 'TTAlternativ-$v-macos.dmg',
    InstallKind.android => 'TTAlternativ-$v-android-universal.apk',
    _ => null,
  };

  // ------------------------------------------------------ Laden und prüfen

  Future<Directory> _dir() async {
    final base = Platform.isAndroid
        ? (await _platform.invokeMethod<String>('cacheDir'))!
        : Directory.systemTemp.path;
    final d = Directory(p.join(base, 'ttalternativ-update'));
    await d.create(recursive: true);
    return d;
  }

  Future<void> download(UpdateInfo info) async {
    final name = assetFor(kind, info.version);
    final url = name == null ? null : info.assets[name];
    final sumsUrl = info.assets['SHA256SUMS'];
    if (url == null || sumsUrl == null) {
      _set(UpdateState.error, msg: 'Keine passende Datei im Release.');
      return;
    }
    try {
      _set(UpdateState.downloading, msg: 'Lade Version ${info.version} …');
      final sums = parseSums(await _getText(sumsUrl));
      final want = sums[name];
      if (want == null) throw 'Keine Prüfsumme für $name';
      final dir = await _dir();
      final target = File(p.join(dir.path, name!));
      // Schon vollständig geladen?
      if (!(await target.exists() && await _sha(target) == want)) {
        final part = File('${target.path}.part');
        await _download(url, part);
        final got = await _sha(part);
        if (got != want) {
          await part.delete();
          throw 'Prüfsumme stimmt nicht – Download verworfen.';
        }
        await part.rename(target.path);
      }
      _file = target.path;
      progress = null;
      _set(UpdateState.ready, msg: 'Version ${info.version} ist bereit.');
    } catch (e) {
      progress = null;
      _set(UpdateState.error, msg: '$e');
    }
  }

  /// `SHA256SUMS` → Dateiname: Prüfsumme
  static Map<String, String> parseSums(String text) => {
    for (final l in const LineSplitter().convert(text))
      if (RegExp(r'^[0-9a-f]{64}\s+\*?\S').hasMatch(l.trim()))
        l.trim().split(RegExp(r'\s+\*?')).sublist(1).join(' '): l
            .trim()
            .substring(0, 64),
  };

  static Future<String> _sha(File f) async =>
      (await sha256.bind(f.openRead()).first).toString();

  HttpClient _client() => HttpClient()
    ..userAgent = 'TTAlternativ/${v.appVersion}'
    ..connectionTimeout = const Duration(seconds: 20);

  Future<String> _getText(String url) async {
    final c = _client();
    try {
      final rq = await c.getUrl(Uri.parse(url));
      rq.headers.set('Accept', 'application/vnd.github+json');
      final r = await rq.close();
      final body = await r.transform(utf8.decoder).join();
      if (r.statusCode != 200) throw 'HTTP ${r.statusCode}';
      return body;
    } finally {
      c.close();
    }
  }

  Future<void> _download(String url, File to) async {
    final c = _client();
    try {
      final r = await (await c.getUrl(Uri.parse(url))).close();
      if (r.statusCode != 200) throw 'HTTP ${r.statusCode}';
      final total = r.contentLength;
      var got = 0;
      final sink = to.openWrite();
      await for (final chunk in r) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) {
          progress = got / total;
          notifyListeners();
        }
      }
      await sink.close();
    } finally {
      c.close();
    }
  }

  // -------------------------------------------------------------- Installieren

  /// Installiert das geprüfte Update. Bei Erfolg wird die App neu gestartet
  /// (Desktop) bzw. der System-Installer gezeigt (Android). Liefert null bei
  /// Erfolg, sonst eine Fehlermeldung.
  Future<String?> install() async {
    final info = available;
    if (info == null) return 'Kein Update vorhanden.';
    final file = _file;
    if (!canInstallInApp || file == null) return null;
    _set(UpdateState.installing, msg: 'Installiere ${info.version} …');
    try {
      switch (kind) {
        case InstallKind.appImage:
          final app = Platform.environment['APPIMAGE']!;
          final tmp = '$app.new';
          await File(file).copy(tmp);
          await Process.run('chmod', ['755', tmp]);
          await File(tmp).rename(app);
          await _restart(app);
        case InstallKind.linuxPortable:
          final dir = p.dirname(Platform.resolvedExecutable);
          final fresh = Directory('$dir.new');
          if (await fresh.exists()) await fresh.delete(recursive: true);
          await fresh.create();
          final r = await Process.run('tar', [
            '-xzf',
            file,
            '-C',
            fresh.path,
            '--strip-components=1',
          ]);
          if (r.exitCode != 0) throw '${r.stderr}';
          final old = Directory('$dir.old');
          if (await old.exists()) await old.delete(recursive: true);
          await Directory(dir).rename(old.path);
          await fresh.rename(dir);
          await _restart(p.join(dir, p.basename(Platform.resolvedExecutable)));
        case InstallKind.deb:
        case InstallKind.rpm:
          final cmd = kind == InstallKind.deb
              ? ['apt-get', 'install', '-y', file]
              : await _ok2('dnf')
              ? ['dnf', 'install', '-y', file]
              : await _ok2('zypper')
              ? ['zypper', '-n', 'in', '--allow-unsigned-rpm', file]
              : ['rpm', '-U', file];
          final r = await Process.run('pkexec', cmd);
          if (r.exitCode != 0) {
            throw r.exitCode == 126 || r.exitCode == 127
                ? 'Abgebrochen.'
                : '${r.stderr}'.trim();
          }
          await _restart(Platform.resolvedExecutable);
        case InstallKind.macos:
          await Process.run('open', [file]);
          _set(
            UpdateState.ready,
            msg:
                'Das Update ist geöffnet: TTAlternativ in „Programme“ '
                'ziehen und neu starten.',
          );
        case InstallKind.android:
          final ok = await _platform.invokeMethod<bool>('installApk', {
            'path': file,
          });
          _set(
            UpdateState.ready,
            msg: ok == true
                ? null
                : 'Bitte „Unbekannte Apps installieren“ für TTAlternativ '
                      'erlauben und noch einmal tippen.',
          );
        default:
          break;
      }
      return null;
    } catch (e) {
      _set(UpdateState.ready, msg: '$e');
      return '$e';
    }
  }

  static Future<bool> _ok2(String exe) async {
    try {
      return (await Process.run('which', [exe])).exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  /// Startet die neue Version und beendet diese.
  Future<void> _restart(String exe) async {
    await Process.start(exe, const [], mode: ProcessStartMode.detached);
    exit(0);
  }

  /// Reste einer früheren Aktualisierung entfernen.
  void _cleanupOld() {
    if (!Platform.isLinux) return;
    final old = Directory('${p.dirname(Platform.resolvedExecutable)}.old');
    if (old.existsSync()) {
      try {
        old.deleteSync(recursive: true);
      } catch (_) {}
    }
  }

  void _set(UpdateState s, {String? msg}) {
    state = s;
    message = msg;
    notifyListeners();
  }
}
