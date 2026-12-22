import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api.dart';
import 'menu_options.dart';

const houseWhite = Color(0xffffffff);
const houseIvory = Color(0xff211417);
const houseInk = Color(0xfffff4ed);
const houseBrick = Color(0xfff49bad);
const houseTint = Color(0xff3a292d);
const houseSelection = Color(0xff672936);
const houseBlush = Color(0xff634047);
const houseDeepRed = Color(0xff541e2c);
const houseRule = Color(0xff61494d);
const houseEdge = Color(0xff795159);
const houseShadow = Color(0x7014070c);
const houseFaintShadow = Color(0x2414070c);
const houseOnRedMuted = Color(0xffffedf0);
const houseHighlight = Color(0xffa9213c);
const houseGold = Color(0xfff4ca8b);
const houseError = Color(0xffffa3ad);
const houseField = Color(0xff3d2b2e);
const houseGradient = LinearGradient(
  begin: Alignment.topRight,
  end: Alignment.bottomLeft,
  colors: [Color(0xff4b2b28), Color(0xff28181a), Color(0xff341821)],
  stops: [0, .66, 1],
);

TextStyle houseTitle(double size, {Color color = houseInk}) => TextStyle(
  fontFamily: 'Cormorant Garamond',
  fontWeight: FontWeight.w700,
  fontFamilyFallback: const ['Georgia', 'Times New Roman'],
  fontSize: size,
  height: 1.12,
  letterSpacing: -0.65,
  color: color,
);

Duration houseMotion(BuildContext context, [int ms = 230]) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: ms);

const glassMuted = Color(0xffe0c3bf);

ThemeData houseTheme() {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: houseRule),
  );
  final cardShape = RoundedRectangleBorder(
    side: const BorderSide(color: houseRule),
    borderRadius: BorderRadius.circular(16),
  );
  final theme = ThemeData(
    useMaterial3: true,
    fontFamily: 'Manrope',
    colorScheme: const ColorScheme.dark(
      primary: houseBrick,
      onPrimary: houseIvory,
      primaryContainer: houseSelection,
      onPrimaryContainer: houseInk,
      secondary: houseGold,
      onSecondary: houseIvory,
      secondaryContainer: houseTint,
      onSecondaryContainer: houseInk,
      surface: houseIvory,
      onSurface: houseInk,
      onSurfaceVariant: glassMuted,
      surfaceContainerLow: houseIvory,
      surfaceContainer: houseTint,
      surfaceContainerHigh: houseField,
      surfaceContainerHighest: houseBlush,
      outline: houseEdge,
      outlineVariant: houseRule,
      error: houseError,
      onError: houseIvory,
    ),
    scaffoldBackgroundColor: Colors.transparent,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: houseInk,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: houseInk,
        fontFamily: 'Manrope',
        fontSize: 16,
        fontWeight: FontWeight.w800,
      ),
    ),
    dividerColor: houseRule,
    cardTheme: CardThemeData(color: houseTint, elevation: 0, shape: cardShape),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: houseField,
      contentTextStyle: const TextStyle(color: houseInk),
      actionTextColor: houseGold,
      behavior: SnackBarBehavior.floating,
      shape: cardShape,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: houseTint,
      surfaceTintColor: Colors.transparent,
      shape: cardShape,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: houseTint,
      modalBackgroundColor: houseTint,
      surfaceTintColor: Colors.transparent,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: houseField,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: houseBrick, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: houseHighlight,
        foregroundColor: houseWhite,
        disabledBackgroundColor: houseTint,
        disabledForegroundColor: glassMuted,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
          side: const BorderSide(color: houseEdge),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: houseInk,
        minimumSize: const Size(48, 48),
        side: const BorderSide(color: houseRule),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: houseTint,
      selectedColor: houseSelection,
      side: BorderSide(color: houseRule),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(11)),
      ),
    ),
  );
  return theme.copyWith(
    textTheme: theme.textTheme.copyWith(
      headlineMedium: houseTitle(32),
      titleLarge: houseTitle(25),
    ),
  );
}

class HouseBackdrop extends StatelessWidget {
  const HouseBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(gradient: houseGradient),
    child: ColoredBox(color: const Color(0x1611080b), child: child),
  );
}

class HousePageHeading extends StatelessWidget {
  const HousePageHeading(this.title, {super.key, this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 3,
    children: [
      Text(title, style: houseTitle(38)),
      if (subtitle != null)
        Text(subtitle!, style: const TextStyle(color: glassMuted)),
    ],
  );
}

class HouseWordmark extends StatelessWidget {
  const HouseWordmark({super.key});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const SizedBox.square(
        dimension: 39,
        child: CustomPaint(painter: _HouseArch()),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: HousePageHeading('Friends Downtown', subtitle: 'Restaurant'),
      ),
    ],
  );
}

class _HouseArch extends CustomPainter {
  const _HouseArch();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final pen = Paint()
      ..color = houseGold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawPath(
      Path()
        ..moveTo(2, w * .85)
        ..lineTo(2, w * .48)
        ..cubicTo(2, w * .05, w - 2, w * .05, w - 2, w * .48)
        ..lineTo(w - 2, w * .85)
        ..close(),
      pen,
    );
    final text = TextPainter(
      text: const TextSpan(
        text: 'FD',
        style: TextStyle(
          color: houseInk,
          fontFamily: 'Manrope',
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(canvas, Offset((w - text.width) / 2, w * .49 - text.height / 2));
    text.dispose();
  }

  @override
  bool shouldRepaint(_HouseArch oldDelegate) => false;
}

class HouseStatus extends StatelessWidget {
  const HouseStatus(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border.all(color: houseGold),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Text(
        label,
        style: const TextStyle(
          color: houseGold,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    ),
  );
}

class HouseActionBar extends StatelessWidget {
  const HouseActionBar({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: houseTint,
      border: Border(top: BorderSide(color: houseRule)),
    ),
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      child: child,
    ),
  );
}

class HouseLineSummary extends StatelessWidget {
  const HouseLineSummary({
    super.key,
    required this.title,
    required this.detail,
    this.photo,
    this.illustrative = false,
  });
  final String title, detail;
  final String? photo;
  final bool illustrative;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 10,
    children: [
      if (photo != null && MediaQuery.textScalerOf(context).scale(16) <= 25)
        SizedBox(
          width: 62,
          child: MenuPhoto(path: photo, height: 59, thumbnail: true),
        ),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(
              detail,
              style: const TextStyle(color: houseGold, fontSize: 13),
            ),
            if (illustrative &&
                photo != null &&
                MediaQuery.textScalerOf(context).scale(16) <= 25)
              const IllustrativePhotoNote(),
          ],
        ),
      ),
    ],
  );
}

/// The primary header surface, kept dark enough for white labels throughout.
class HouseFeature extends StatelessWidget {
  const HouseFeature({super.key, required this.child, this.radius = 26});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: const [
          BoxShadow(color: houseShadow, blurRadius: 18, offset: Offset(0, 7)),
        ],
      ),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: corners,
          border: Border.all(color: houseEdge),
          gradient: houseGradient,
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

class HouseFeatureHeading extends StatelessWidget {
  const HouseFeatureHeading({
    super.key,
    required this.title,
    required this.icon,
  });

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) => HouseFeature(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: houseTitle(34, color: houseWhite)),
          ),
          const SizedBox(width: 12),
          Icon(icon, color: houseOnRedMuted, size: 26),
        ],
      ),
    ),
  );
}

/// A lit, tinted surface. Only the dock needs a live backdrop blur.
class CinemaGlass extends StatelessWidget {
  const CinemaGlass({
    super.key,
    required this.child,
    this.blur = false,
    this.onTap,
    this.radius = 16,
  });
  final Widget child;
  final bool blur;
  final VoidCallback? onTap;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(radius);
    final content = DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: corners,
        border: Border.all(color: blur ? houseEdge : houseRule),
      ),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xe94a3336), Color(0xe4312428)],
          ),
        ),
        child: Stack(
          children: [
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(1.06, -1.15),
                    radius: .84,
                    colors: [Color(0x117d5354), Color(0x007d5354)],
                  ),
                ),
              ),
            ),
            Material(
              color: Colors.transparent,
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: houseInk),
                child: InkWell(onTap: onTap, child: child),
              ),
            ),
          ],
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: [
          BoxShadow(
            color: blur ? houseShadow : houseFaintShadow,
            blurRadius: blur ? 22 : 12,
            offset: Offset(0, blur ? 6 : 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: corners,
        child: blur && !MediaQuery.highContrastOf(context)
            ? BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                child: content,
              )
            : content,
      ),
    );
  }
}

class PricePanel extends StatelessWidget {
  const PricePanel({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => CinemaGlass(
    radius: 18,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: children,
      ),
    ),
  );
}

class DishHeading extends StatelessWidget {
  const DishHeading({super.key, required this.dish, required this.origin});
  final Json dish;
  final String? origin;
  @override
  Widget build(BuildContext context) {
    final photo = dishImagePath(dish);
    final name = Text(dish['name'], style: houseTitle(34));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (photo != null)
          DishHero(
            dish: dish,
            origin: origin,
            child: MenuPhoto(path: photo, height: 220),
          )
        else
          const PhotoPlaceholder(height: 170, label: 'Dish photo'),
        if (photo != null && dish['photoIllustrative'] == true)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: IllustrativePhotoNote(),
          ),
        const SizedBox(height: 9),
        if (photo != null)
          name
        else
          DishHero(dish: dish, origin: origin, child: name),
      ],
    );
  }
}

String? dishImagePath(Json dish) {
  final path = dish['photoPath'];
  return path is String && path.isNotEmpty ? path : null;
}

class IllustrativePhotoNote extends StatelessWidget {
  const IllustrativePhotoNote({super.key});

  @override
  Widget build(BuildContext context) => const Text(
    'Illustrative photo',
    style: TextStyle(color: glassMuted, fontSize: 11),
  );
}

class MenuShowcasePrice extends StatelessWidget {
  const MenuShowcasePrice({super.key, required this.dish});
  final Json dish;

  @override
  Widget build(BuildContext context) {
    if (!hasMenuPrice(dish)) {
      return const Text(
        'Price unavailable',
        style: TextStyle(color: glassMuted),
      );
    }
    final from = pricedChoices(dish['variants']).length > 1;
    return Text(
      from ? 'From PKR ${dish['price']}' : 'PKR ${dish['price']}',
      style: const TextStyle(
        color: houseGold,
        fontWeight: FontWeight.w800,
        fontSize: 13,
      ),
    );
  }
}

class MenuShowcaseRow extends StatelessWidget {
  const MenuShowcaseRow({super.key, required this.dish, required this.onTap});
  final Json dish;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => CinemaGlass(
    radius: 12,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      child: Row(
        spacing: 9,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: houseSelection,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(
                dish['group'] == 'Deals'
                    ? Icons.local_offer_outlined
                    : Icons.favorite_border_rounded,
                size: 17,
                color: houseGold,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dish['name'],
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                if (dish['available'] == false)
                  const Text(
                    'Currently unavailable',
                    style: TextStyle(color: glassMuted),
                  )
                else
                  MenuShowcasePrice(dish: dish),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, size: 21, color: houseBrick),
        ],
      ),
    ),
  );
}

class DishHero extends StatelessWidget {
  const DishHero({
    super.key,
    required this.dish,
    required this.origin,
    required this.child,
  });

  final Json dish;
  final String? origin;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (origin == null ||
        dish['id'] == null ||
        houseMotion(context) == Duration.zero) {
      return child;
    }
    return Hero(
      tag: 'dish/$origin/${dish['id']}',
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

// An abstract jaali pattern for the restaurant's printed-menu identity.
class JaaliPanel extends CustomPainter {
  const JaaliPanel();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final center = Offset(size.width * .98, size.height * .53);
    final radius = math.min(size.width * .65, size.height * .80);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = houseSelection;
    canvas.translate(center.dx, center.dy);
    for (int tier = 0; tier < 3; tier++) {
      final r = radius * (1 - tier * .25);
      for (int i = 0; i < 12; i++) {
        canvas.save();
        canvas.rotate(i * math.pi / 6 + tier * math.pi / 12);
        final petal = Path()
          ..moveTo(0, -r * .38)
          ..quadraticBezierTo(-r * .30, -r * .72, 0, -r)
          ..quadraticBezierTo(r * .30, -r * .72, 0, -r * .38);
        canvas.drawPath(petal, line);
        canvas.restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(JaaliPanel oldDelegate) => false;
}

// Two-colour screen-print motif for the menu cover when there is no dish photo.
class SupperSeal extends CustomPainter {
  const SupperSeal();
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.scale(size.width / 160, size.height / 160);
    canvas.drawColor(houseSelection, BlendMode.srcOver);
    final ink = Paint()..color = houseDeepRed;
    final ring = Paint()
      ..color = houseBrick
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    const centre = Offset(80, 80);
    canvas.drawCircle(centre, 75, ring);
    for (var i = 0; i < 40; i++) {
      canvas.save();
      canvas.translate(80, 80);
      canvas.rotate(i * math.pi / 20);
      canvas.drawLine(const Offset(0, -71), const Offset(0, -65), ring);
      canvas.restore();
    }
    final dome = Path()
      ..moveTo(33, 98)
      ..cubicTo(36, 48, 108, 38, 124, 98)
      ..close();
    canvas.drawPath(dome, ink);
    canvas.drawCircle(const Offset(79, 54), 5, ink);
    final shine = Paint()
      ..color = houseSelection
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3;
    canvas.drawPath(
      Path()
        ..moveTo(47, 87)
        ..quadraticBezierTo(52, 69, 68, 66),
      shine,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(26, 101, 132, 106),
        const Radius.circular(2),
      ),
      ink,
    );
    canvas.drawPath(
      Path()
        ..moveTo(36, 110)
        ..lineTo(122, 110)
        ..lineTo(112, 116)
        ..lineTo(46, 116)
        ..close(),
      ink,
    );
  }

  @override
  bool shouldRepaint(SupperSeal other) => false;
}

class MenuPhoto extends StatelessWidget {
  const MenuPhoto({
    super.key,
    required this.path,
    required this.height,
    this.placeholderLabel,
    this.thumbnail = false,
  });
  final String? path;
  final String? placeholderLabel;
  final double height;
  final bool thumbnail;

  @override
  Widget build(BuildContext context) => path == null
      ? PhotoPlaceholder(height: height, label: placeholderLabel)
      : ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.asset(
            path!,
            height: height,
            width: double.infinity,
            fit: BoxFit.cover,
            cacheWidth: thumbnail ? 420 : null,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) =>
                PhotoPlaceholder(height: height, label: placeholderLabel),
          ),
        );
}

class PhotoPlaceholder extends StatelessWidget {
  const PhotoPlaceholder({super.key, required this.height, this.label});
  final double height;
  final String? label;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      gradient: const LinearGradient(colors: [houseTint, houseIvory]),
    ),
    child: Stack(
      fit: StackFit.expand,
      children: [
        const CustomPaint(painter: JaaliPanel()),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.photo_outlined, color: houseBrick, size: 23),
              if (label != null) ...[
                const SizedBox(height: 4),
                Text(
                  label!,
                  style: const TextStyle(
                    color: houseBrick,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}
