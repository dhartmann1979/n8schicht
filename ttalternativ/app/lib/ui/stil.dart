/// Tafkardarso-Design: tiefes Nachtblau, Neonkanten, abgeschrägte Ecken.
/// Werte wie im DesktopManager.
library;

import 'package:material_ui/material_ui.dart';

abstract final class F {
  static const eis = Color(0xff38c6ff), violett = Color(0xffc77dff), grund = Color(0xff04051a);
  static const blau = Color(0xff1e6bff), magenta = Color(0xffb02bff), text = Color(0xfff4f8ff);
  static const matt = Color(0xffb0b5c4), tinte = Color(0xff06101f);
  static const flaeche = Color(0xbd090e2b), hell = Color(0xb8172961), linie = Color(0x3373adff);
  static const popup = Color(0xfa0a1030);
  static const gruen = Color(0xff30d158), orange = Color(0xffff9f0a), rot = Color(0xffff6a60);
}

TextStyle titel(double g, {Color farbe = F.text}) =>
    TextStyle(fontFamily: 'Exo2', fontStyle: FontStyle.italic, fontWeight: FontWeight.w800, fontSize: g, color: farbe, height: 1.15);

const _eckeKlein = BorderRadius.only(topLeft: Radius.circular(9), bottomRight: Radius.circular(9));

ThemeData thema() {
  const s = ColorScheme.dark(
    primary: F.eis, onPrimary: F.tinte, secondary: F.violett, onSecondary: F.tinte, surface: F.grund, //
    onSurface: F.text, onSurfaceVariant: F.matt, error: F.rot, outline: F.linie, outlineVariant: F.linie,
  );
  const knopf = ButtonStyle(
    shape: WidgetStatePropertyAll(BeveledRectangleBorder(borderRadius: _eckeKlein)),
    minimumSize: WidgetStatePropertyAll(Size(44, 44)),
    padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 18, vertical: 10)),
    textStyle: WidgetStatePropertyAll(TextStyle(fontFamily: 'Plex', fontWeight: FontWeight.w600, fontSize: 14.5)),
  );
  const rahmen = OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4)), borderSide: BorderSide(color: F.linie));
  return ThemeData(
    colorScheme: s,
    fontFamily: 'Plex',
    scaffoldBackgroundColor: F.grund,
    filledButtonTheme: const FilledButtonThemeData(style: knopf),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: knopf.copyWith(side: const WidgetStatePropertyAll(BorderSide(color: F.linie)), foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? F.matt.withValues(alpha: 0.5) : F.text)),
    ),
    textButtonTheme: const TextButtonThemeData(style: knopf),
    dialogTheme: DialogThemeData(
      backgroundColor: F.popup,
      shape: const BeveledRectangleBorder(
        side: BorderSide(color: F.linie),
        borderRadius: BorderRadius.only(topLeft: Radius.circular(18), bottomRight: Radius.circular(18)),
      ),
      titleTextStyle: titel(21),
    ),
    inputDecorationTheme: const InputDecorationThemeData(
      filled: true,
      fillColor: Color(0x47000000),
      isDense: true,
      hintStyle: TextStyle(color: F.matt),
      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: rahmen,
      enabledBorder: rahmen,
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4)), borderSide: BorderSide(color: F.eis, width: 1.5)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(size: 25, color: s.contains(WidgetState.selected) ? F.eis : F.matt)),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: F.popup,
      contentTextStyle: TextStyle(color: F.text, fontFamily: 'Plex'),
      behavior: SnackBarBehavior.floating,
      shape: BeveledRectangleBorder(side: BorderSide(color: F.linie), borderRadius: _eckeKlein),
    ),
    tooltipTheme: const TooltipThemeData(decoration: BoxDecoration(color: F.popup), textStyle: TextStyle(color: F.text, fontSize: 13)),
  );
}

Path _plattenPfad(Size s, double k) => Path()
  ..moveTo(k, 0)
  ..lineTo(s.width, 0)
  ..lineTo(s.width, s.height - k)
  ..lineTo(s.width - k, s.height)
  ..lineTo(0, s.height)
  ..lineTo(0, k)
  ..close();

class _Maler extends CustomPainter {
  _Maler(this.fuellung, this.kante, this.schraege, this.neon);
  final Color fuellung, kante;
  final double schraege;
  final bool neon;

  @override
  void paint(Canvas canvas, Size size) {
    final p = _plattenPfad(size, schraege);
    canvas.drawPath(p, Paint()..color = fuellung);
    canvas.drawPath(
      p,
      Paint()
        ..color = kante
        ..style = PaintingStyle.stroke,
    );
    if (!neon) return;
    final n = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final w = size.width, h = size.height, k = schraege;
    final l = (w * 0.2).clamp(12.0, 58.0), r = (h * 0.2).clamp(6.0, 22.0);
    void ecke(List<Offset> o, Color f) => canvas.drawPath(Path()..addPolygon(o, false), n..color = f);
    ecke([Offset(0, k + r), Offset(0, k), Offset(k, 0), Offset(k + l, 0)], F.eis);
    ecke([Offset(w, h - k - r), Offset(w, h - k), Offset(w - k, h), Offset(w - k - l, h)], F.violett);
  }

  @override
  bool shouldRepaint(_Maler alt) => alt.fuellung != fuellung || alt.kante != kante || alt.neon != neon;
}

class _Schnitt extends CustomClipper<Path> {
  const _Schnitt(this.k);
  final double k;
  @override
  Path getClip(Size size) => _plattenPfad(size, k);
  @override
  bool shouldReclip(_Schnitt alt) => alt.k != k;
}

/// Fläche mit zwei abgeschrägten Ecken, auf Wunsch mit Neonkante.
class Platte extends StatelessWidget {
  const Platte({
    super.key,
    required this.child,
    this.innen = const EdgeInsets.all(18),
    this.neon = false,
    this.aktiv = false,
    this.schraege = 14,
    this.farbe,
  });
  final Widget child;
  final EdgeInsets innen;
  final bool neon, aktiv;
  final double schraege;
  final Color? farbe;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _Maler(const Color(0x00000000), aktiv ? F.eis : F.linie, schraege, neon || aktiv),
    child: ClipPath(
      clipper: _Schnitt(schraege),
      child: Material(
        color: farbe ?? (aktiv ? F.hell : F.flaeche),
        child: Padding(padding: innen, child: child),
      ),
    ),
  );
}

/// Schmaler Balken mit Neonverlauf; ohne [anteil] läuft er endlos.
class Balken extends StatelessWidget {
  const Balken(this.anteil, {super.key, this.zusatz = 0, this.hoehe = 6, this.voll = false});
  final double? anteil;
  final double zusatz, hoehe;
  final bool voll;

  @override
  Widget build(BuildContext context) {
    const leer = Color(0x1cffffff);
    if (anteil == null) return LinearProgressIndicator(minHeight: hoehe, backgroundColor: leer, color: F.eis);
    final a = anteil!.clamp(0.0, 1.0);
    return SizedBox(
      height: hoehe,
      child: LayoutBuilder(
        builder: (_, m) => Stack(
          children: [
            Container(color: leer),
            Container(width: m.maxWidth * (a + zusatz).clamp(0.0, 1.0), color: voll ? F.rot : F.violett.withValues(alpha: 0.55)),
            Container(
              width: m.maxWidth * a,
              decoration: const BoxDecoration(gradient: LinearGradient(colors: [F.eis, Color(0xff5b7bff)])),
            ),
          ],
        ),
      ),
    );
  }
}

class Marke extends StatelessWidget {
  const Marke(this.text, this.farbe, {super.key, this.symbol});
  final String text;
  final Color farbe;
  final IconData? symbol;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (symbol != null)
        Padding(
          padding: const EdgeInsets.only(right: 5),
          child: Icon(symbol, size: 15, color: farbe),
        ),
      Flexible(
        child: Text(
          text,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: farbe, fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
      ),
    ],
  );
}

/// Auswahl aus wenigen Möglichkeiten, z. B. Kategorien.
class Wahl extends StatelessWidget {
  const Wahl(this.text, this.an, this.tippen, {super.key});
  final String text;
  final bool an;
  final VoidCallback tippen;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: an,
    child: Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: an ? F.eis.withValues(alpha: 0.18) : const Color(0x14ffffff),
        shape: BeveledRectangleBorder(
          side: BorderSide(color: an ? F.eis : F.linie),
          borderRadius: const BorderRadius.only(topLeft: Radius.circular(7), bottomRight: Radius.circular(7)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: tippen,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Text(
              text,
              style: TextStyle(fontSize: 13.5, fontWeight: an ? FontWeight.w600 : FontWeight.w400, color: an ? F.text : F.matt),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Ruhiger Hintergrund mit zwei weichen Lichtern.
class Himmel extends StatelessWidget {
  const Himmel({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: F.grund,
      image: DecorationImage(image: AssetImage('assets/himmel.png'), fit: BoxFit.fill, filterQuality: FilterQuality.medium),
    ),
    child: child,
  );
}

void melde(BuildContext c, String text) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text), width: MediaQuery.sizeOf(c).width > 700 ? 560 : null));

Future<bool> frage(BuildContext c, String kopf, String text, String ja, {bool gefahr = false}) async =>
    await showDialog<bool>(
      context: c,
      builder: (d) => AlertDialog(
        title: Text(kopf),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Text(text, style: const TextStyle(height: 1.45)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Abbrechen')),
          FilledButton(
            style: gefahr ? FilledButton.styleFrom(backgroundColor: F.rot) : null,
            onPressed: () => Navigator.pop(d, true),
            child: Text(ja),
          ),
        ],
      ),
    ) ??
    false;
