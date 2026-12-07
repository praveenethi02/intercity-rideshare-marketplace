import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/api_client.dart';
import '../../../core/theme/app_spacing.dart';

/// Seconds the backend makes a user wait between codes.
const otpCooldownSeconds = 60;

/// Same rule as normalizePhone in the backend.
String? validatePhone(String? value) {
  final phone = (value ?? '').replaceAll(RegExp(r'[\s-]'), '');
  return RegExp(r'^(\+94|94|0)7\d{8}$').hasMatch(phone) ? null : 'Enter a valid mobile number, like 0771234567';
}

/// Same rule as newPassword in the backend.
String? validateNewPassword(String? value) {
  final password = value ?? '';
  if (password.length < 8) return 'Use at least 8 characters';
  if (utf8.encode(password).length > 72) return 'Use a shorter password';
  if (!RegExp(r'\p{L}', unicode: true).hasMatch(password) || !RegExp(r'\d').hasMatch(password)) {
    return 'Use at least one letter and one number';
  }
  return null;
}

String? validateOtp(String? value) =>
    RegExp(r'^\d{6}$').hasMatch((value ?? '').trim()) ? null : 'Enter the 6-digit code';

/// The message to show for a failed request.
String authErrorText(Object error) {
  if (error is ApiException && error.fieldErrors.isNotEmpty) {
    return error.fieldErrors.map((e) => e.message).join('\n');
  }
  return error is ApiException ? error.message : '$error';
}

/// Page layout shared by every sign-in screen.
class AuthPage extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<Widget> children;

  /// Shown above the title, e.g. the logo on the sign-in screen.
  final Widget? header;
  const AuthPage({super.key, required this.title, required this.subtitle, required this.children, this.header});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surface = theme.colorScheme.surface;
    return Scaffold(
      backgroundColor: surface,
      appBar: Navigator.canPop(context) ? AppBar(backgroundColor: surface) : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(AppSpacing.xl),
              children: [
                if (header case final header?) ...[header, const SizedBox(height: AppSpacing.lg)],
                Text(title, style: theme.textTheme.headlineSmall),
                const SizedBox(height: AppSpacing.xs),
                Text(subtitle, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                const SizedBox(height: AppSpacing.xl),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Error message under a form. Draws nothing when there is no error.
class AuthError extends StatelessWidget {
  final String? message;
  const AuthError(this.message, {super.key});

  @override
  Widget build(BuildContext context) {
    final text = message;
    if (text == null) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Semantics(
        liveRegion: true,
        child: Text(text, style: TextStyle(color: colors.error)),
      ),
    );
  }
}

/// Password field with a show or hide button.
class PasswordField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String? Function(String?) validator;
  final ValueChanged<String>? onSubmitted;
  final List<String> autofillHints;
  const PasswordField({
    super.key,
    required this.controller,
    required this.validator,
    this.label = 'Password',
    this.onSubmitted,
    this.autofillHints = const [AutofillHints.password],
  });

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: _hidden,
      autofillHints: widget.autofillHints,
      validator: widget.validator,
      onFieldSubmitted: widget.onSubmitted,
      decoration: InputDecoration(
        labelText: widget.label,
        suffixIcon: IconButton(
          tooltip: _hidden ? 'Show password' : 'Hide password',
          icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
          onPressed: () => setState(() => _hidden = !_hidden),
        ),
      ),
    );
  }
}

/// Asks for a new code, then counts down until another one is allowed.
class ResendCodeButton extends StatefulWidget {
  final Future<void> Function() onResend;
  final ValueChanged<String?> onResult;
  const ResendCodeButton({super.key, required this.onResend, required this.onResult});

  @override
  State<ResendCodeButton> createState() => _ResendCodeButtonState();
}

class _ResendCodeButtonState extends State<ResendCodeButton> {
  Timer? _timer;
  int _seconds = otpCooldownSeconds;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _seconds = otpCooldownSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() => _seconds -= 1);
      if (_seconds <= 0) timer.cancel();
    });
  }

  Future<void> _resend() async {
    setState(() => _sending = true);
    try {
      await widget.onResend();
      if (!mounted) return;
      _startCountdown();
      widget.onResult(null);
    } catch (e) {
      if (mounted) widget.onResult(authErrorText(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final waiting = _seconds > 0;
    return TextButton(
      onPressed: waiting || _sending ? null : _resend,
      child: Text(waiting ? 'Send a new code in ${_seconds}s' : 'Send a new code'),
    );
  }
}

/// The large rounded button of the sign-up and onboarding screens, with an optional trailing arrow.
/// Shows a spinner instead of the label while [busy].
class PillButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final bool arrow;
  const PillButton({super.key, required this.label, required this.onPressed, this.busy = false, this.arrow = false});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        shape: const StadiumBorder(),
        elevation: 6,
        shadowColor: colors.primary.withValues(alpha: 0.45),
        textStyle: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
      child: busy
          ? SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: colors.onPrimary))
          : Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
              if (arrow) ...[const SizedBox(width: AppSpacing.sm), const Icon(Icons.arrow_forward, size: 20)],
            ]),
    );
  }
}

/// Dots that show which onboarding step is open: a long dot for the current one.
class StepDots extends StatelessWidget {
  final int count;
  final int current;
  const StepDots({super.key, required this.count, required this.current});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Step ${current + 1} of $count',
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == current ? 28 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: i == current ? colors.primary : colors.outlineVariant,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
      ]),
    );
  }
}

/// Number of steps in sign-up: role, details, password, then the code.
const signUpSteps = 4;

/// Turns what the user typed after the +94 prefix into the number the backend expects,
/// for example "077 123 4567" or "771234567" into "+94771234567".
String fullPhoneNumber(String typed) {
  var digits = typed.replaceAll(RegExp(r'[\s-]'), '');
  if (digits.startsWith('+94')) return digits;
  if (digits.startsWith('94') && digits.length == 11) return '+$digits';
  if (digits.startsWith('0')) digits = digits.substring(1);
  return '+94$digits';
}

/// Grey, borderless fields with a blue outline when focused, used only on the sign-up and
/// sign-in screens. Wrap a form in it.
class AuthFieldTheme extends StatelessWidget {
  final Widget child;
  const AuthFieldTheme({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    OutlineInputBorder border(Color color, [double width = 0]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          borderSide: width == 0 ? BorderSide.none : BorderSide(color: color, width: width),
        );
    return Theme(
      data: theme.copyWith(
        inputDecorationTheme: theme.inputDecorationTheme.copyWith(
          filled: true,
          fillColor: colors.surfaceContainerLow,
          border: border(colors.surfaceContainerLow),
          enabledBorder: border(colors.surfaceContainerLow),
          focusedBorder: border(colors.primary, 2),
          errorBorder: border(colors.error, 1),
          focusedErrorBorder: border(colors.error, 2),
          floatingLabelBehavior: FloatingLabelBehavior.never,
          prefixIconColor: colors.onSurfaceVariant,
          suffixIconColor: colors.onSurfaceVariant,
        ),
      ),
      child: child,
    );
  }
}

/// A field with its label above it, as on the sign-up designs.
class LabeledField extends StatelessWidget {
  final String label;
  final Widget field;
  const LabeledField({super.key, required this.label, required this.field});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ExcludeSemantics(
        child: Text(
          label,
          style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onPrimaryContainer),
        ),
      ),
      const SizedBox(height: 6),
      field,
    ]);
  }
}

/// Page layout of the sign-up steps: back button, a small title, "1/3" and a progress bar
/// at the top, the scrolling [children] and the [bottom] buttons.
class SignUpStepPage extends StatelessWidget {
  final String barTitle;

  /// 1-based. Null hides the step counter and progress bar, as when an existing account verifies
  /// its number from sign in.
  final int? step;
  final List<Widget> children;
  final List<Widget> bottom;
  const SignUpStepPage({
    super.key,
    required this.barTitle,
    required this.step,
    required this.children,
    required this.bottom,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final step = this.step;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        backgroundColor: colors.surface,
        centerTitle: true,
        title: Text(barTitle, style: theme.textTheme.titleMedium?.copyWith(color: colors.onPrimaryContainer)),
        actions: [
          if (step != null)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.lg),
              child: Center(
                child: Text(
                  '$step/$signUpSteps',
                  semanticsLabel: 'Step $step of $signUpSteps',
                  style: theme.textTheme.labelLarge?.copyWith(color: colors.primary, fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
        bottom: step == null
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(12),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.xl, 0, AppSpacing.xl, AppSpacing.sm),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: step / signUpSteps,
                      minHeight: 4,
                      backgroundColor: colors.secondaryContainer,
                    ),
                  ),
                ),
              ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.lg, AppSpacing.xl, AppSpacing.lg),
                  children: children,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.sm, AppSpacing.xl, AppSpacing.xl),
                child: Column(
                    mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: bottom),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A large title with a line of text under it, for the top of an auth screen.
class AuthHeading extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool centered;
  const AuthHeading({super.key, required this.title, required this.subtitle, this.centered = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final align = centered ? TextAlign.center : TextAlign.start;
    return Column(
      crossAxisAlignment: centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            textAlign: align,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.onPrimaryContainer,
              letterSpacing: -0.5,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          textAlign: align,
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// "Already have an account? Sign in" style line with a link.
class AuthLinkLine extends StatelessWidget {
  final String text;
  final String link;
  final VoidCallback onPressed;
  const AuthLinkLine({super.key, required this.text, required this.link, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
      Text(text, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(textStyle: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
        child: Text(link),
      ),
    ]);
  }
}

/// Facebook's brand blue, used only for its logo.
const facebookBlue = Color(0xFF1877F2);

/// A square outlined button with a brand logo, such as Facebook or Google.
class SocialButton extends StatelessWidget {
  final String label;
  final Widget logo;
  final VoidCallback onPressed;
  const SocialButton({super.key, required this.label, required this.logo, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: Material(
          color: colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: InkWell(
            onTap: onPressed,
            customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
            child: SizedBox(width: 76, height: 56, child: Center(child: logo)),
          ),
        ),
      ),
    );
  }
}

/// Google's four-colour "G", drawn so the app needs no image for it.
class GoogleLogo extends StatelessWidget {
  final double size;
  const GoogleLogo({super.key, this.size = 26});

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _GooglePainter());
}

class _GooglePainter extends CustomPainter {
  // Google's brand colours, used only for its logo.
  static const _blue = Color(0xFF4285F4);
  static const _green = Color(0xFF34A853);
  static const _yellow = Color(0xFFFBBC05);
  static const _red = Color(0xFFEA4335);

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.2;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: (size.width - stroke) / 2);
    double rad(double degrees) => degrees * 3.141592653589793 / 180;
    Paint paint(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    // Clockwise from the right: blue, green, yellow, red, leaving the opening at the top right.
    canvas.drawArc(rect, rad(0), rad(45), false, paint(_blue));
    canvas.drawArc(rect, rad(45), rad(95), false, paint(_green));
    canvas.drawArc(rect, rad(140), rad(80), false, paint(_yellow));
    canvas.drawArc(rect, rad(220), rad(100), false, paint(_red));
    canvas.drawRect(
      Rect.fromLTWH(size.width / 2, size.height / 2 - stroke / 2, size.width / 2, stroke),
      Paint()..color = _blue,
    );
  }

  @override
  bool shouldRepaint(_GooglePainter oldDelegate) => false;
}
