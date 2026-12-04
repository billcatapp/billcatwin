import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

// The look shared by the screens before Billing — sign in, create account,
// the emailed-code steps and business setup: a white brand panel (the pixel
// BillCat wordmark, step dots and a two-line headline) beside a soft green
// gradient that holds the form on white cards.

/// Colours of the sign-in look. The greens are the wordmark's own.
abstract final class AuthPalette {
  /// The wordmark's green: accent bar, active step dot, button arrows.
  static const green = Color(0xFF7ED957);

  /// Deep olive: a headline's second line, links, focused fields.
  static const greenDark = Color(0xFF3B6B1F);

  /// Near-black text and the primary button.
  static const ink = Color(0xFF1B1F17);
  static const muted = Color(0xFF4B5147);
  static const hint = Color(0xFF858D7E);

  /// Inputs: a pale green-tinted fill inside a thin grey-green border.
  static const field = Color(0xFFF1F5EA);
  static const fieldBorder = Color(0xFFCFD8C2);

  static const line = Color(0xFFE2E7DB);
  static const dotIdle = Color(0xFFDCE0D6);
  static const cardBorder = Color(0xFFDCE5D1);
  static const iconTint = Color(0xFFE8F2DD);
  static const error = Color(0xFFDC2626);

  /// Pale green at the top left deepening to the wordmark green at the
  /// bottom right.
  static const gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFF2F8EC), Color(0xFFD3ECBF), Color(0xFF91D463)],
    stops: [0.0, 0.55, 1.0],
  );
}

/// Text styles of the sign-in look.
abstract final class AuthText {
  /// Field labels: small, uppercase, letter-spaced monospace. Consolas
  /// stands in until the web font has been fetched once.
  static TextStyle get label => GoogleFonts.jetBrainsMono(
    fontSize: 11,
    fontWeight: FontWeight.w800,
    letterSpacing: 1.5,
    color: AuthPalette.ink,
  ).copyWith(fontFamilyFallback: const ['Consolas', 'Courier New']);

  static TextStyle get input =>
      GoogleFonts.inter(fontSize: 14.5, color: AuthPalette.ink);

  static TextStyle get hint =>
      GoogleFonts.inter(fontSize: 14.5, color: AuthPalette.hint);

  /// A card's title, e.g. "Welcome back!".
  static TextStyle get title => GoogleFonts.inter(
    fontSize: 32,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.9,
    height: 1.1,
    color: AuthPalette.ink,
  );

  /// One line of the brand panel's headline.
  static TextStyle headline(Color color, double size) => GoogleFonts.inter(
    fontSize: size,
    fontWeight: FontWeight.w800,
    letterSpacing: -size * 0.03,
    height: 1.08,
    color: color,
  );

  static TextStyle get body =>
      GoogleFonts.inter(fontSize: 14.5, height: 1.5, color: AuthPalette.muted);

  static TextStyle get link => GoogleFonts.inter(
    fontSize: 13.5,
    fontWeight: FontWeight.w600,
    color: AuthPalette.greenDark,
  );

  static TextStyle get error =>
      GoogleFonts.inter(fontSize: 12, color: AuthPalette.error);
}

OutlineInputBorder _border(Color color, [double width = 1.2]) =>
    OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: color, width: width),
    );

/// The decoration every field of the sign-in look uses.
InputDecoration authInputDecoration({
  String? hint,
  Widget? suffixIcon,
  Widget? prefixIcon,
}) => InputDecoration(
  hintText: hint,
  hintStyle: AuthText.hint,
  filled: true,
  fillColor: AuthPalette.field,
  isDense: true,
  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  suffixIcon: suffixIcon,
  prefixIcon: prefixIcon,
  border: _border(AuthPalette.fieldBorder),
  enabledBorder: _border(AuthPalette.fieldBorder),
  focusedBorder: _border(AuthPalette.greenDark, 1.6),
  errorBorder: _border(AuthPalette.error),
  focusedErrorBorder: _border(AuthPalette.error, 1.6),
  errorStyle: AuthText.error,
  errorMaxLines: 2,
);

/// The pixel "BillCat" wordmark. It is the middle band of the app icon,
/// whose margins are plain white like the brand panel it sits on.
class AuthWordmark extends StatelessWidget {
  const AuthWordmark({super.key, this.width = 108});

  /// Width of the mark itself, not of the icon around it.
  final double width;

  @override
  Widget build(BuildContext context) {
    const shown = 0.74; // share of the icon's width the mark takes
    return ClipRect(
      child: Align(
        alignment: const Alignment(0.099, -0.007),
        widthFactor: shown,
        heightFactor: 0.215,
        child: Image.asset(
          'assets/images/billcat_icon.png',
          width: width / shown,
          // The file is 3375 px square; decoding it smaller saves memory.
          cacheWidth: 1000,
          filterQuality: FilterQuality.medium,
        ),
      ),
    );
  }
}

/// Three dots marking where the screen sits: sign in (0), create account
/// (1), business setup (2).
class AuthStepDots extends StatelessWidget {
  const AuthStepDots({super.key, required this.active, this.count = 3});

  final int active;
  final int count;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < count; i++)
        Container(
          width: 9,
          height: 9,
          margin: EdgeInsets.only(left: i == 0 ? 0 : 6),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: i == active ? AuthPalette.green : AuthPalette.dotIdle,
          ),
        ),
    ],
  );
}

/// The white side of a sign-in screen: wordmark and step dots across the
/// top, an accent bar and a two-line headline in the middle, and an
/// optional [footer] at the bottom. [mirrored] puts the dots on the left
/// and the wordmark on the right, for a panel on the right of the screen.
class AuthBrandPanel extends StatelessWidget {
  const AuthBrandPanel({
    super.key,
    required this.step,
    required this.line1,
    required this.line2,
    this.subline,
    this.footer,
    this.mirrored = false,
    this.headlineSize = 44,
  });

  final int step;
  final String line1;
  final String line2;
  final String? subline;
  final Widget? footer;
  final bool mirrored;
  final double headlineSize;

  @override
  Widget build(BuildContext context) {
    const edge = BorderSide(color: AuthPalette.line);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: mirrored ? const Border(left: edge) : const Border(right: edge),
      ),
      padding: const EdgeInsets.fromLTRB(52, 40, 52, 36),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: mirrored
                ? [
                    AuthStepDots(active: step),
                    const Spacer(),
                    const AuthWordmark(),
                  ]
                : [
                    const AuthWordmark(),
                    const Spacer(),
                    AuthStepDots(active: step),
                  ],
          ),
          // Less room above the headline than below, so it sits a little
          // above the middle.
          const Spacer(flex: 3),
          Container(
            width: 40,
            height: 5,
            decoration: BoxDecoration(
              color: AuthPalette.green,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(height: 20),
          Text(line1, style: AuthText.headline(AuthPalette.ink, headlineSize)),
          Text(
            line2,
            style: AuthText.headline(AuthPalette.greenDark, headlineSize),
          ),
          if (subline != null) ...[
            const SizedBox(height: 18),
            Text(subline!, style: AuthText.body),
          ],
          const Spacer(flex: 4),
          ?footer,
        ],
      ),
    );
  }
}

/// The setup screen's brand-panel footer: a rule, a shield and a line on
/// how the data is kept.
class AuthSecureNote extends StatelessWidget {
  const AuthSecureNote({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Divider(height: 1, color: AuthPalette.line),
      const SizedBox(height: 16),
      Row(
        children: [
          const Icon(
            Icons.verified_user_outlined,
            size: 18,
            color: AuthPalette.greenDark,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Your data is encrypted and stored securely.',
              style: AuthText.body.copyWith(fontSize: 13.5),
            ),
          ),
        ],
      ),
    ],
  );
}

/// The two halves of a sign-in screen side by side: the white [brand]
/// panel and the green [form] side.
///
/// With [swap] on, both halves are heroes: going between two such screens
/// with an [AuthSwapRoute] (Sign in and Create Account, whose panels sit on
/// opposite sides) slides each panel across to its new side while its
/// contents cross-fade.
class AuthSplitLayout extends StatelessWidget {
  const AuthSplitLayout({
    super.key,
    required this.brand,
    required this.form,
    this.brandOnLeft = true,
    this.brandFlex = 1,
    this.formFlex = 1,
    this.swap = false,
  });

  final Widget brand;
  final Widget form;
  final bool brandOnLeft;
  final int brandFlex;
  final int formFlex;
  final bool swap;

  @override
  Widget build(BuildContext context) {
    if (!swap) {
      final b = Expanded(flex: brandFlex, child: brand);
      final f = Expanded(flex: formFlex, child: form);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: brandOnLeft ? [b, f] : [f, b],
      );
    }
    // Positioned rather than a Row, so the green side always comes after
    // the brand panel: it then flies above it while the two cross.
    return LayoutBuilder(
      builder: (context, box) {
        final brandWidth = box.maxWidth * brandFlex / (brandFlex + formFlex);
        final formWidth = box.maxWidth - brandWidth;
        return Stack(
          children: [
            Positioned(
              top: 0,
              bottom: 0,
              left: brandOnLeft ? 0 : formWidth,
              width: brandWidth,
              child: _swapHero(
                'billcat-auth-brand',
                const ColoredBox(color: Colors.white),
                brand,
                // Its text hangs from the left: keep that edge still.
                Alignment.centerLeft,
              ),
            ),
            Positioned(
              top: 0,
              bottom: 0,
              left: brandOnLeft ? brandWidth : 0,
              width: formWidth,
              child: _swapHero(
                'billcat-auth-form',
                const DecoratedBox(
                  decoration: BoxDecoration(gradient: AuthPalette.gradient),
                ),
                form,
                // Widening into Setup's two thirds, it opens out from the
                // window's right edge.
                Alignment.centerRight,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// One half of a swapping [AuthSplitLayout]. While it flies, the real panel
/// is not built on either screen (a form's keys and focus nodes must never
/// be in two places at once); the flight draws it instead: the old screen's
/// panel with the new one fading in over it. Both are opaque, so one fading
/// layer is a true cross-fade and keeps the flight light enough to stay
/// smooth.
///
/// When the panel changes size on the way (the code screen's half into
/// Setup's third or two thirds), each screen's panel is drawn at its own
/// size, held at [anchor] and cut to the flying frame, so nothing re-wraps
/// while the frame grows or shrinks.
Widget _swapHero(String tag, Widget base, Widget child, Alignment anchor) =>
    Hero(
      tag: tag,
      createRectTween: (begin, end) => _EasedRectTween(begin: begin, end: end),
      placeholderBuilder: (context, size, _) => SizedBox.fromSize(size: size),
      flightShuttleBuilder: (_, animation, direction, fromContext, toContext) {
        Widget atOwnSize(BuildContext heroContext) {
          final panel = (heroContext.widget as Hero).child;
          final size = (heroContext.findRenderObject() as RenderBox?)?.size;
          if (size == null) return panel;
          return OverflowBox(
            minWidth: size.width,
            maxWidth: size.width,
            minHeight: size.height,
            maxHeight: size.height,
            alignment: anchor,
            child: panel,
          );
        }

        final from = atOwnSize(fromContext);
        final to = atOwnSize(toContext);
        // A push runs the route forward and a pop backward; either way this
        // runs from the screen being left (0) to the one arriving (1).
        final progress = direction == HeroFlightDirection.push
            ? animation
            : ReverseAnimation(animation);
        // The flight is drawn above the screens, outside their Material:
        // give its text one, or Flutter marks it as unstyled with yellow
        // underlines.
        return Material(
          type: MaterialType.transparency,
          child: IgnorePointer(
            // The gradient's drift holds still while the panels fly: left
            // running it repainted both whole panels, shadows and all,
            // every frame, which made the swap lag behind the click.
            // Held still, each flying panel is drawn once and reused.
            child: TickerMode(
              enabled: false,
              child: ClipRect(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    base,
                    RepaintBoundary(child: from),
                    FadeTransition(
                      opacity: CurvedAnimation(
                        parent: progress,
                        // Across the middle of the slide, in step with it.
                        curve: const Interval(
                          0.12,
                          0.72,
                          curve: Curves.easeInOut,
                        ),
                      ),
                      child: RepaintBoundary(child: to),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
      child: child,
    );

/// Moves a flying panel fast at first and settling gently, so the swap
/// answers the click at once, and in a straight line.
class _EasedRectTween extends RectTween {
  _EasedRectTween({super.begin, super.end});

  @override
  Rect? lerp(double t) => super.lerp(_swapCurve.transform(t));
}

/// How the panels move: a frame's pause first, which soaks up the work of
/// drawing both screens' panels so the slide never starts with a jump, then
/// Material's standard ease: a gentle start, a quick middle and a long,
/// soft settle.
const _swapCurve = Interval(0.06, 1.0, curve: Curves.fastOutSlowIn);

/// The route between Sign in and Create Account. It has no page animation
/// of its own: the panels of the two screens swap sides instead (see
/// [AuthSplitLayout.swap]).
class AuthSwapRoute<T> extends PageRouteBuilder<T> {
  AuthSwapRoute({required WidgetBuilder builder})
    : super(
        transitionDuration: const Duration(milliseconds: 380),
        reverseTransitionDuration: const Duration(milliseconds: 380),
        pageBuilder: (context, _, _) => builder(context),
        transitionsBuilder: (_, _, _, child) => child,
      );
}

/// The green gradient side. Its [child] is placed by [alignment] and
/// scrolls when the window is too short for it.
///
/// With [animate] on, the gradient slowly drifts: its direction sways
/// either side of the diagonal and a soft light circles over it. Every
/// animated panel keeps to one shared clock, so the drift carries on
/// unbroken from one screen to the next, through the panel swap too.
/// It holds still when Windows' animation effects are turned off.
class AuthGradientPanel extends StatefulWidget {
  const AuthGradientPanel({
    super.key,
    required this.child,
    this.alignment = Alignment.center,
    this.padding = const EdgeInsets.all(36),
    this.animate = false,
  });

  final Widget child;
  final Alignment alignment;
  final EdgeInsets padding;
  final bool animate;

  @override
  State<AuthGradientPanel> createState() => _AuthGradientPanelState();
}

class _AuthGradientPanelState extends State<AuthGradientPanel>
    with SingleTickerProviderStateMixin {
  static const _period = Duration(seconds: 9);
  AnimationController? _drift;

  @override
  void initState() {
    super.initState();
    if (!widget.animate) return;
    final ms = _period.inMilliseconds;
    _drift = AnimationController(vsync: this, duration: _period)
      // Starts at the shared clock's moment, so every panel matches.
      ..value = (DateTime.now().millisecondsSinceEpoch % ms) / ms
      ..repeat();
  }

  @override
  void dispose() {
    _drift?.dispose();
    super.dispose();
  }

  /// The gradient at point [t] (0-1) of the loop.
  static LinearGradient _gradientAt(double t) {
    final turn = 2 * math.pi * t;
    // About 18 degrees either way of the diagonal.
    final angle = math.pi / 4 + 0.32 * math.sin(turn);
    final dx = math.cos(angle);
    final dy = math.sin(angle);
    return LinearGradient(
      begin: Alignment(-dx, -dy),
      end: Alignment(dx, dy),
      colors: AuthPalette.gradient.colors,
      stops: [0.0, 0.55 + 0.12 * math.cos(turn), 1.0],
    );
  }

  /// The soft light at point [t] of the loop: it circles the panel once.
  static RadialGradient _glowAt(double t) {
    final turn = 2 * math.pi * t;
    return RadialGradient(
      center: Alignment(0.55 * math.cos(turn), 0.45 * math.sin(turn)),
      radius: 0.9,
      colors: [
        Colors.white.withValues(alpha: 0.30),
        Colors.white.withValues(alpha: 0.0),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final padding = widget.padding;
    final content = LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: padding,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: (box.maxHeight - padding.vertical).clamp(
              0.0,
              double.infinity,
            ),
          ),
          child: Align(alignment: widget.alignment, child: widget.child),
        ),
      ),
    );
    final drift = _drift;
    if (drift == null || MediaQuery.disableAnimationsOf(context)) {
      return DecoratedBox(
        decoration: const BoxDecoration(gradient: AuthPalette.gradient),
        child: content,
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        // Only the background repaints as it drifts; the card above is
        // kept in its own layer and left alone.
        AnimatedBuilder(
          animation: drift,
          builder: (context, _) => DecoratedBox(
            decoration: BoxDecoration(gradient: _gradientAt(drift.value)),
            position: DecorationPosition.background,
            child: DecoratedBox(
              decoration: BoxDecoration(gradient: _glowAt(drift.value)),
            ),
          ),
        ),
        RepaintBoundary(child: content),
      ],
    );
  }
}

BoxDecoration _cardDecoration(double radius) => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: AuthPalette.cardBorder, width: 1.2),
  boxShadow: const [
    // A modest blur: much cheaper to draw while the panels swap.
    BoxShadow(color: Color(0x121B1F17), blurRadius: 18, offset: Offset(0, 8)),
  ],
);

/// The white rounded card a sign-in form sits on.
class AuthCard extends StatelessWidget {
  const AuthCard({
    super.key,
    required this.child,
    this.width = 400,
    this.padding = const EdgeInsets.fromLTRB(36, 32, 36, 32),
  });

  final Widget child;
  final double width;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    padding: padding,
    decoration: _cardDecoration(24),
    child: child,
  );
}

/// A full-width card of the setup screen with an icon-and-title header.
class AuthSectionCard extends StatelessWidget {
  const AuthSectionCard({
    super.key,
    this.icon,
    this.title,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(30, 26, 30, 30),
  });

  final IconData? icon;
  final String? title;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: _cardDecoration(22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) ...[
          Row(
            children: [
              if (icon != null) ...[
                Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: AuthPalette.iconTint,
                  ),
                  child: Icon(icon, size: 18, color: AuthPalette.greenDark),
                ),
                const SizedBox(width: 12),
              ],
              Text(
                title!,
                style: GoogleFonts.inter(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                  color: AuthPalette.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
        ],
        child,
      ],
    ),
  );
}

/// A card's title, e.g. "Welcome back!".
class AuthTitle extends StatelessWidget {
  const AuthTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: AuthText.title);
}

/// A field's label in small uppercase monospace, with an optional widget
/// at the far end of the same row (e.g. "Forgot password?").
class AuthLabel extends StatelessWidget {
  const AuthLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        // Expanded, so whatever comes after sits flush with the field's
        // right edge.
        Expanded(
          child: Text(
            text.toUpperCase(),
            style: AuthText.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ],
    ),
  );
}

/// A text field in the sign-in look.
class AuthTextField extends StatelessWidget {
  const AuthTextField({
    super.key,
    required this.controller,
    this.hint,
    this.obscure = false,
    this.suffixIcon,
    this.validator,
    this.focusNode,
    this.textInputAction,
    this.onFieldSubmitted,
    this.onChanged,
    this.keyboardType,
    this.inputFormatters,
    this.textCapitalization = TextCapitalization.none,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String? hint;
  final bool obscure;
  final Widget? suffixIcon;
  final FormFieldValidator<String>? validator;
  final FocusNode? focusNode;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onFieldSubmitted;
  final ValueChanged<String>? onChanged;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextCapitalization textCapitalization;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    focusNode: focusNode,
    obscureText: obscure,
    validator: validator,
    textInputAction: textInputAction,
    onFieldSubmitted: onFieldSubmitted,
    onChanged: onChanged,
    keyboardType: keyboardType,
    inputFormatters: inputFormatters,
    textCapitalization: textCapitalization,
    autofocus: autofocus,
    style: AuthText.input,
    cursorColor: AuthPalette.greenDark,
    decoration: authInputDecoration(hint: hint, suffixIcon: suffixIcon),
  );
}

/// The eye that shows or hides a password.
class AuthEyeButton extends StatelessWidget {
  const AuthEyeButton({
    super.key,
    required this.obscured,
    required this.onPressed,
  });

  final bool obscured;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onPressed,
    splashRadius: 18,
    icon: Icon(
      obscured ? Icons.visibility_outlined : Icons.visibility_off_outlined,
      size: 19,
      color: AuthPalette.ink.withValues(alpha: 0.75),
    ),
  );
}

/// A dropdown in the sign-in look. Controlled: it always shows [value].
class AuthDropdown<T> extends StatelessWidget {
  const AuthDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.hint,
  });

  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final String? hint;

  @override
  Widget build(BuildContext context) => InputDecorator(
    decoration: authInputDecoration().copyWith(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        value: value,
        items: items,
        onChanged: onChanged,
        isDense: true,
        isExpanded: true,
        hint: hint == null ? null : Text(hint!, style: AuthText.hint),
        icon: const Icon(
          Icons.keyboard_arrow_down_rounded,
          color: AuthPalette.ink,
        ),
        style: AuthText.input,
        dropdownColor: Colors.white,
        borderRadius: BorderRadius.circular(12),
        menuMaxHeight: 380,
      ),
    ),
  );
}

/// The main button: near-black, uppercase, with the green arrow. While
/// [loading] it is disabled and shows a spinner instead of its label.
class AuthPrimaryButton extends StatelessWidget {
  const AuthPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.width,
    this.height = 50,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  /// Null stretches the button across its column.
  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width ?? double.infinity,
    height: height,
    child: ElevatedButton(
      onPressed: loading ? null : onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: AuthPalette.ink,
        foregroundColor: Colors.white,
        disabledBackgroundColor: AuthPalette.ink.withValues(alpha: 0.6),
        disabledForegroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: loading
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: Colors.white,
              ),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label.toUpperCase(),
                  style: GoogleFonts.inter(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.7,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 10),
                const Icon(
                  Icons.arrow_forward_rounded,
                  size: 20,
                  color: AuthPalette.green,
                ),
              ],
            ),
    ),
  );
}

/// The white, outlined second button, e.g. "Create new account".
class AuthSecondaryButton extends StatelessWidget {
  const AuthSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: 46,
    child: OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: AuthPalette.ink,
        side: const BorderSide(color: AuthPalette.fieldBorder, width: 1.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      child: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AuthPalette.ink,
        ),
      ),
    ),
  );
}

/// The "Or" rule between the two buttons.
class AuthOrDivider extends StatelessWidget {
  const AuthOrDivider({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Row(
      children: [
        const Expanded(child: Divider(color: AuthPalette.line, thickness: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            'Or',
            style: GoogleFonts.inter(fontSize: 13, color: AuthPalette.muted),
          ),
        ),
        const Expanded(child: Divider(color: AuthPalette.line, thickness: 1)),
      ],
    ),
  );
}

/// Green link text. A plain tap target, as the screens' links always were:
/// it takes no keyboard focus, so Tab still goes field to field.
class AuthLink extends StatelessWidget {
  const AuthLink(this.text, {super.key, required this.onTap, this.style});

  final String text;
  final VoidCallback? onTap;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
    child: GestureDetector(
      onTap: onTap,
      child: Text(text, style: style ?? AuthText.link),
    ),
  );
}

/// What to show for an error from signing in, signing up or the emailed
/// codes. Offline, Supabase's client hands back the raw network failure
/// ("ClientException with SocketException: Failed host lookup …"); that
/// becomes a plain no-internet message. Anything else is shown as it is.
String authErrorText(String message) {
  final m = message.toLowerCase();
  const offline = [
    'socketexception',
    'failed host lookup',
    'clientexception',
    'connection refused',
    'connection reset',
    'connection closed',
    'connection timed out',
    'network is unreachable',
    'no route to host',
    'handshakeexception',
    'timeoutexception',
  ];
  return offline.any(m.contains)
      ? 'No internet connection. Please check your internet and try again.'
      : message;
}

OverlayEntry? _authBannerEntry;

/// Shows [message] in a small white card at the top centre of the window,
/// the way Sign in shows its errors: a red mark for a problem, a green one
/// when [success]. It slides in and goes with its X or by itself after a
/// few seconds; a new message replaces the one showing. It sits above the
/// screens, so a message shown just before moving on (e.g. 'Password
/// updated') stays in view on the next one.
void showAuthBanner(
  BuildContext context,
  String message, {
  bool success = false,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final old = _authBannerEntry;
  if (old != null && old.mounted) old.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _AuthBanner(
      message: success ? message : authErrorText(message),
      success: success,
      onGone: () {
        if (identical(_authBannerEntry, entry)) _authBannerEntry = null;
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _authBannerEntry = entry;
  overlay.insert(entry);
}

class _AuthBanner extends StatefulWidget {
  const _AuthBanner({
    required this.message,
    required this.success,
    required this.onGone,
  });

  final String message;
  final bool success;
  final VoidCallback onGone;

  @override
  State<_AuthBanner> createState() => _AuthBannerState();
}

class _AuthBannerState extends State<_AuthBanner>
    with SingleTickerProviderStateMixin {
  late final _show = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  )..forward();
  Timer? _timer;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 5), _dismiss);
  }

  Future<void> _dismiss() async {
    if (_leaving) return;
    _leaving = true;
    _timer?.cancel();
    await _show.reverse();
    if (mounted) widget.onGone();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _show.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.success ? AuthPalette.greenDark : AuthPalette.error;
    final eased = CurvedAnimation(parent: _show, curve: Curves.easeOut);
    return Positioned(
      top: 24,
      left: 0,
      right: 0,
      child: Center(
        child: FadeTransition(
          opacity: eased,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, -0.3),
              end: Offset.zero,
            ).animate(eased),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Material(
                type: MaterialType.transparency,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: color.withValues(alpha: 0.3)),
                    boxShadow: [
                      BoxShadow(
                        color: AuthPalette.ink.withValues(alpha: 0.12),
                        blurRadius: 28,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          widget.success
                              ? Icons.check_rounded
                              : Icons.error_outline_rounded,
                          color: color,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          widget.message,
                          style: GoogleFonts.inter(
                            color: AuthPalette.ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            height: 1.4,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: _dismiss,
                          child: const Icon(
                            Icons.close_rounded,
                            color: AuthPalette.hint,
                            size: 18,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A pick list in the sign-in look, working like the Settings ones and like
/// Windows lists. Click it, or press Enter or Space on it, for the list:
/// there, typing jumps to the first entry starting with what is typed (the
/// same letter again steps to the next one), the arrows move, Enter picks
/// and Esc closes. Typing a letter while the box itself has focus picks the
/// next entry starting with it straight away, as a Windows combo box does.
class AuthSelect extends StatefulWidget {
  const AuthSelect({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.hint = '',
    this.advanceOnPick = true,
  });

  /// The chosen entry's value; empty shows [hint].
  final String value;

  /// (value, shown as) pairs, in list order. Typing matches the value.
  final List<(String, String)> options;
  final ValueChanged<String> onChanged;
  final String hint;

  /// After a pick from the open list, move on to the next field, so Enter
  /// carries on down a form instead of opening the list again.
  final bool advanceOnPick;

  @override
  State<AuthSelect> createState() => _AuthSelectState();
}

class _AuthSelectState extends State<AuthSelect> {
  final _focus = FocusNode();
  bool _open = false;
  bool _hover = false;
  bool _focused = false;
  String _typed = '';
  DateTime _typedAt = DateTime(0);

  @override
  void initState() {
    super.initState();
    _focus.onKeyEvent = _onKey;
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _openList() async {
    if (_open || widget.options.isEmpty) return;
    final nav = Navigator.of(context);
    final box = context.findRenderObject() as RenderBox?;
    final overlay = nav.overlay?.context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;
    final anchor = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
    setState(() => _open = true);
    final picked = await nav.push(
      _AuthSelectRoute(
        anchor: anchor,
        options: widget.options,
        selected: widget.value,
        barrierLabel: MaterialLocalizations.of(
          context,
        ).modalBarrierDismissLabel,
      ),
    );
    if (!mounted) return;
    setState(() => _open = false);
    _focus.requestFocus();
    if (picked == null) return;
    if (picked != widget.value) widget.onChanged(picked);
    if (widget.advanceOnPick) {
      // Once the list's route has handed focus back to the box.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.nextFocus();
      });
    }
  }

  /// A letter typed on the closed box: the next entry starting with it, or
  /// with the letters typed close together.
  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final ch = e.character;
    // A space inside a name being typed ("Tamil N…") belongs to the name,
    // and so does one after a mistyped start that matches nothing, so the
    // rest of the name can't land on another entry. Any other space is the
    // one that opens the list.
    final midName =
        ch == ' ' &&
        _typed.isNotEmpty &&
        DateTime.now().difference(_typedAt) <= const Duration(seconds: 1) &&
        (_startsAny('$_typed ') || !_startsAny(_typed));
    if (ch == null ||
        ch.length != 1 ||
        (ch.trim().isEmpty && !midName) ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final hit = _typeAheadIndex(
      widget.options,
      widget.options.indexWhere((o) => o.$1 == widget.value),
      ch,
    );
    if (hit >= 0 && widget.options[hit].$1 != widget.value) {
      widget.onChanged(widget.options[hit].$1);
    }
    return KeyEventResult.handled;
  }

  /// Whether any entry starts with [typed] (lower case, as typed).
  bool _startsAny(String typed) =>
      widget.options.any((o) => o.$1.toLowerCase().startsWith(typed));

  /// Where typing [ch] lands from entry [from]: the same letter over and
  /// over steps through the entries starting with it; letters typed within
  /// a second of each other spell the start of an entry.
  int _typeAheadIndex(List<(String, String)> options, int from, String ch) {
    final now = DateTime.now();
    if (now.difference(_typedAt) > const Duration(seconds: 1)) _typed = '';
    _typedAt = now;
    _typed += ch.toLowerCase();
    return _typeAheadMatch(options, from, _typed);
  }

  @override
  Widget build(BuildContext context) {
    final shown = widget.options
        .firstWhere(
          (o) => o.$1 == widget.value,
          orElse: () => (widget.value, widget.value),
        )
        .$2;
    // Enter or Space on the focused box opens the list, as on Windows.
    return FocusableActionDetector(
      focusNode: _focus,
      mouseCursor: SystemMouseCursors.click,
      onShowHoverHighlight: (v) => setState(() => _hover = v),
      onFocusChange: (v) => setState(() => _focused = v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _openList();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _openList,
        child: InputDecorator(
          isFocused: _open || _focused,
          isHovering: _hover,
          isEmpty: widget.value.isEmpty,
          decoration: authInputDecoration(hint: widget.hint),
          child: Row(
            children: [
              Expanded(
                child: _selectLabel(
                  widget.value.isEmpty ? '' : shown,
                  AuthText.input,
                ),
              ),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: AuthPalette.ink,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The index [typed] lands on, counting from entry [from]: one letter
/// repeated steps to the next entry starting with it (wrapping round);
/// anything else is the first entry starting with all of [typed]. -1 when
/// nothing matches.
int _typeAheadMatch(List<(String, String)> options, int from, String typed) {
  if (typed.isEmpty || typed.trim().isEmpty) return -1;
  final names = [for (final o in options) o.$1.toLowerCase()];
  final first = typed[0];
  if (typed.split('').every((c) => c == first)) {
    for (var k = 1; k <= names.length; k++) {
      final i = (from + k) % names.length;
      if (i >= 0 && names[i].startsWith(first)) return i;
    }
    return -1;
  }
  return names.indexWhere((n) => n.startsWith(typed));
}

/// [text] on one line, shortened with "…" when it doesn't fit — except a
/// bracketed number at its end, like the GST code of 'Tamil Nadu (33)',
/// which stays in view while the name before it shortens.
Widget _selectLabel(String text, TextStyle style) {
  final code = RegExp(r'^(.*\S)( \(\d+\))$').firstMatch(text);
  if (code == null) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
  return Row(
    children: [
      Flexible(
        child: Text(
          code[1]!,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      ),
      Text(code[2]!, maxLines: 1, style: style),
    ],
  );
}

/// The open list of an [AuthSelect]: under its box (above it when the box
/// is near the bottom of the window) and as wide as it.
class _AuthSelectRoute extends PopupRoute<String> {
  _AuthSelectRoute({
    required this.anchor,
    required this.options,
    required this.selected,
    required this.barrierLabel,
  });

  final Rect anchor;
  final List<(String, String)> options;
  final String selected;
  @override
  final String barrierLabel;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 100);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => _AuthSelectList(anchor: anchor, options: options, selected: selected);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(opacity: animation, child: child);
}

class _AuthSelectList extends StatefulWidget {
  const _AuthSelectList({
    required this.anchor,
    required this.options,
    required this.selected,
  });

  final Rect anchor;
  final List<(String, String)> options;
  final String selected;

  @override
  State<_AuthSelectList> createState() => _AuthSelectListState();
}

class _AuthSelectListState extends State<_AuthSelectList>
    with WidgetsBindingObserver {
  static const _rowHeight = 34.0;
  static const _pad = 4.0;
  static const _maxHeight = 320.0;

  final _scroll = ScrollController();

  // The entry Enter picks: the current choice at first, then wherever
  // typing or the arrows move it.
  late int _active = widget.options.indexWhere((o) => o.$1 == widget.selected);
  String _typed = '';
  DateTime _typedAt = DateTime(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Open with the current choice in the middle of the list.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _active >= 0) _reveal(_active, center: true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    super.dispose();
  }

  // The window was resized: the list would no longer sit under its box.
  @override
  void didChangeMetrics() {
    if (ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context);
  }

  /// Scrolls entry [i] into view: to the middle when the list opens, to the
  /// top after a typed jump, and only as far as needed for the arrows.
  void _reveal(int i, {bool center = false, bool top = false}) {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    final y = _pad + i * _rowHeight;
    double? to;
    if (center) {
      to = y - (pos.viewportDimension - _rowHeight) / 2;
    } else if (top || y < pos.pixels) {
      to = y - _pad;
    } else if (y + _rowHeight > pos.pixels + pos.viewportDimension) {
      to = y + _rowHeight + _pad - pos.viewportDimension;
    }
    if (to != null) {
      pos.jumpTo(to.clamp(pos.minScrollExtent, pos.maxScrollExtent));
    }
  }

  void _moveTo(int i, {bool jump = false}) {
    setState(() => _active = i);
    _reveal(i, top: jump);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final last = widget.options.length - 1;
    final key = e.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      _moveTo((_active + 1).clamp(0, last));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _moveTo((_active - 1).clamp(0, last));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home || key == LogicalKeyboardKey.end) {
      _moveTo(key == LogicalKeyboardKey.home ? 0 : last);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      // Nothing highlighted yet (State still empty): Enter keeps the choice
      // as it is and moves on, as a pick does, instead of doing nothing.
      if (e is KeyDownEvent) {
        Navigator.pop(
          context,
          _active >= 0 ? widget.options[_active].$1 : widget.selected,
        );
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (e is KeyDownEvent) Navigator.pop(context);
      return KeyEventResult.handled;
    }
    final ch = e.character;
    if (e is KeyDownEvent &&
        ch != null &&
        ch.length == 1 &&
        !HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isAltPressed) {
      final now = DateTime.now();
      if (now.difference(_typedAt) > const Duration(seconds: 1)) _typed = '';
      _typedAt = now;
      // A space only counts inside a word ("Tamil N…").
      if (_typed.isEmpty && ch.trim().isEmpty) return KeyEventResult.handled;
      _typed += ch.toLowerCase();
      final hit = _typeAheadMatch(widget.options, _active, _typed);
      if (hit >= 0) _moveTo(hit, jump: true);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _row(int i) {
    final (value, shown) = widget.options[i];
    final isCurrent = value == widget.selected;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      child: Material(
        color: i == _active ? AuthPalette.field : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          canRequestFocus: false,
          borderRadius: BorderRadius.circular(7),
          hoverColor: AuthPalette.field.withValues(alpha: 0.6),
          onTap: () => Navigator.pop(context, value),
          child: Row(
            children: [
              // Accent pill on the current choice.
              Container(
                width: 3,
                height: 16,
                margin: const EdgeInsets.only(left: 2, right: 9),
                decoration: BoxDecoration(
                  color: isCurrent ? AuthPalette.greenDark : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Expanded(
                child: _selectLabel(
                  shown,
                  GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w400,
                    color: AuthPalette.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final a = widget.anchor;
      final want = (widget.options.length * _rowHeight + _pad * 2).clamp(
        0.0,
        _maxHeight,
      );
      final below = c.maxHeight - a.bottom - 12;
      final above = a.top - 12;
      final down = below >= want || below >= above;
      final height = (down ? below : above).clamp(0.0, want);
      return Stack(
        children: [
          Positioned(
            left: a.left,
            top: down ? a.bottom + 4 : a.top - 4 - height,
            width: a.width,
            height: height,
            child: Focus(
              autofocus: true,
              onKeyEvent: _onKey,
              child: Material(
                color: Colors.white,
                elevation: 8,
                shadowColor: Colors.black26,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: const BorderSide(color: AuthPalette.cardBorder),
                ),
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.symmetric(vertical: _pad),
                  itemExtent: _rowHeight,
                  itemCount: widget.options.length,
                  itemBuilder: (context, i) => _row(i),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}
