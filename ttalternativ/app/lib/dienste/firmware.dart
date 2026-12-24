/// Firmware-Updates mit doppeltem Boden.
///
/// Angeboten wird nur, was eindeutig passt: gleiche Stiftgeneration, deutsche
/// Firmware, höhere Nummer. Vor dem Kopieren muss die Datei die amtliche
/// Prüfsumme treffen und innen dieselbe Version tragen. Danach wird sie vom
/// Stift zurückgelesen. Eingespielt wird sie vom Stift selbst.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../kern/gme.dart';
import 'katalog.dart';
import 'netz.dart';
import 'stift.dart';

(int, int)? _zerlegt(String v) {
  final m = RegExp(r'^(\d)GE(\d{3})$').firstMatch(v);
  return m == null ? null : (int.parse(m[1]!), int.parse(m[2]!));
}

enum FirmwareLage { unbekannt, aktuell, neuere }

(FirmwareLage, FirmwareAngebot?) pruefeFirmware(StiftInfo i, List<FirmwareAngebot> angebote) {
  final hat = _zerlegt(i.firmware);
  if (hat == null || i.sprache != 'GERMAN') return (FirmwareLage.unbekannt, null);
  for (final a in angebote) {
    final gibt = _zerlegt(a.version);
    if (gibt == null || gibt.$1 != hat.$1) continue;
    return gibt.$2 > hat.$2 ? (FirmwareLage.neuere, a) : (FirmwareLage.aktuell, a);
  }
  return (FirmwareLage.unbekannt, null);
}

/// Wirft, wenn die Datei nicht genau die angekündigte Firmware ist.
void pruefeFirmwareDatei(Uint8List b, FirmwareAngebot a) {
  if (a.groesse != null && b.length != a.groesse) throw 'Die Firmware ist unvollständig.';
  if (b.length < 1 << 20 || latin1.decode(b.sublist(0, 5)) != 'ANYKA') throw 'Das ist keine Firmware für den Stift.';
  if (byteSumme(b) != a.summe) throw 'Die Prüfsumme der Firmware stimmt nicht.';
  if (!latin1.decode(b.sublist(b.length - 4096)).contains('RAV${a.version}')) {
    throw 'Die Firmware trägt eine andere Version als angekündigt.';
  }
}

Future<void> firmwareAufspielen(Stift stift, FirmwareAngebot a, Directory temp, void Function(String, double?) melde) async {
  final f = File('${temp.path}/${sichererName(a.dateiname)}'), zurueck = File('${f.path}.kontrolle');
  // Unmittelbar vorher noch einmal: Es könnte ein anderer Stift stecken.
  final i = await stift.info();
  final (lage, angebot) = pruefeFirmware(i, [a]);
  if (lage != FirmwareLage.neuere || angebot != a) throw 'Diese Firmware passt nicht zum angesteckten Stift.';
  try {
    melde('Firmware wird geladen', 0);
    await ladeDatei(a.url, f, groesse: a.groesse, fortschritt: (n) => melde('Firmware wird geladen', a.groesse == null ? null : n / a.groesse!));
    melde('Firmware wird geprüft', null);
    final b = await f.readAsBytes();
    pruefeFirmwareDatei(b, a);
    if (i.frei < b.length + (1 << 20)) throw 'Auf dem Stift ist zu wenig Platz. Gebraucht werden ${(b.length / 1e6).ceil()} MB.';
    await stift.hin(f, a.dateiname, (n) => melde('Firmware wird kopiert', n / b.length));
    melde('Kopie wird geprüft', null);
    await stift.weg(a.dateiname, zurueck, (_) {});
    try {
      pruefeFirmwareDatei(await zurueck.readAsBytes(), a);
    } catch (_) {
      await stift.loeschen(a.dateiname);
      throw 'Die Kopie auf dem Stift war fehlerhaft und wurde wieder entfernt.';
    }
  } finally {
    for (final x in [f, zurueck]) {
      if (await x.exists()) await x.delete();
    }
  }
}
