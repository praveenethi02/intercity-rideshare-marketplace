import 'package:flutter/material.dart';

import '../../../core/auth_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../widgets/auth_widgets.dart';
import 'verify_phone_screen.dart';

/// What the first sign-up step collects.
class SignUpDetails {
  final String firstName;
  final String lastName;

  /// With the country code, like +94771234567.
  final String phone;
  final String? email;

  /// Picked Driver in the first step.
  final bool wantsToDrive;
  const SignUpDetails({
    required this.firstName,
    required this.lastName,
    required this.phone,
    this.email,
    this.wantsToDrive = false,
  });
}

/// The password rules of the backend, each with the words shown in the checklist.
final passwordRules = <(String, bool Function(String))>[
  ('8 or more characters', (p) => p.length >= 8),
  ('A letter', (p) => RegExp(r'\p{L}', unicode: true).hasMatch(p)),
  ('A number', (p) => RegExp(r'\d').hasMatch(p)),
];

/// 0 to 4 bars for the strength meter: one per rule met, and one more for 12 or more characters
/// once every rule is met.
int passwordStrength(String password) {
  if (password.isEmpty) return 0;
  final met = passwordRules.where((rule) => rule.$2(password)).length;
  return met + (met == passwordRules.length && password.length >= 12 ? 1 : 0);
}

/// Sign-up step 3 of 4: choose a password. Send OTP creates the account, which texts a code,
/// and opens the code step.
class CreatePasswordScreen extends StatefulWidget {
  final AuthService auth;
  final SignUpDetails details;

  /// Called once the code is confirmed and the new user is signed in.
  final void Function(AuthService auth) onSignedIn;
  const CreatePasswordScreen({super.key, required this.auth, required this.details, required this.onSignedIn});

  @override
  State<CreatePasswordScreen> createState() => _CreatePasswordScreenState();
}

class _CreatePasswordScreenState extends State<CreatePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Redraw the meter, the checklist and the match line as the user types.
    _password.addListener(() => setState(() {}));
    _confirm.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final d = widget.details;
    try {
      await widget.auth.register(
        firstName: d.firstName,
        lastName: d.lastName,
        phone: d.phone,
        email: d.email,
        password: _password.text,
        wantsToDrive: d.wantsToDrive,
      );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => VerifyPhoneScreen(
            auth: widget.auth,
            phone: d.phone,
            onSignedIn: widget.onSignedIn,
            step: 4,
          ),
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = authErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final password = _password.text;
    final matches = _confirm.text.isNotEmpty && _confirm.text == password;
    return SignUpStepPage(
      barTitle: 'Password',
      step: 3,
      bottom: [
        AuthError(_error),
        PillButton(label: 'Send OTP', arrow: true, busy: _busy, onPressed: _submit),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'We will text a 6-digit code to ${widget.details.phone}.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
        ),
      ],
      children: [
        const AuthHeading(
          title: 'Create a strong password',
          subtitle: 'You will use it with your mobile number to sign in.',
        ),
        const SizedBox(height: AppSpacing.xl),
        AuthFieldTheme(
          child: Form(
            key: _formKey,
            child: AutofillGroup(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                LabeledField(
                  label: 'Password',
                  field: PasswordField(
                    controller: _password,
                    autofillHints: const [AutofillHints.newPassword],
                    validator: validateNewPassword,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                _StrengthMeter(password: password),
                const SizedBox(height: AppSpacing.lg),
                LabeledField(
                  label: 'Confirm password',
                  field: PasswordField(
                    controller: _confirm,
                    label: 'Confirm password',
                    autofillHints: const [AutofillHints.newPassword],
                    validator: (v) => v == _password.text ? null : 'The passwords do not match',
                    onSubmitted: (_) => _busy ? null : _submit(),
                  ),
                ),
                if (matches) ...[
                  const SizedBox(height: 6),
                  Row(children: [
                    Icon(Icons.check_circle, size: 16, color: colors.tertiary),
                    const SizedBox(width: 6),
                    Text(
                      'Passwords match',
                      style: theme.textTheme.labelMedium?.copyWith(color: colors.tertiary),
                    ),
                  ]),
                ],
              ]),
            ),
          ),
        ),
      ],
    );
  }
}

/// Four bars and a word for the strength, then the rules with a tick for each one met.
class _StrengthMeter extends StatelessWidget {
  final String password;
  const _StrengthMeter({required this.password});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final strength = passwordStrength(password);
    final (word, color) = switch (strength) {
      0 => ('', colors.outlineVariant),
      1 || 2 => ('Weak', colors.error),
      3 => ('Good', AppStatusColors.of(context, StatusTone.success).foreground),
      _ => ('Strong', AppStatusColors.of(context, StatusTone.success).foreground),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(
        label: word.isEmpty ? null : 'Password strength: $word',
        child: Row(children: [
          for (var i = 0; i < 4; i++) ...[
            Expanded(
              child: Container(
                height: 5,
                decoration: BoxDecoration(
                  color: i < strength ? color : colors.outlineVariant,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            if (i < 3) const SizedBox(width: 6),
          ],
          SizedBox(
            width: 64,
            child: Text(
              word,
              textAlign: TextAlign.end,
              style: theme.textTheme.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w700),
            ),
          ),
        ]),
      ),
      const SizedBox(height: AppSpacing.sm),
      Wrap(spacing: AppSpacing.lg, runSpacing: 6, children: [
        for (final (label, test) in passwordRules) _Rule(label: label, met: test(password)),
      ]),
    ]);
  }
}

class _Rule extends StatelessWidget {
  final String label;
  final bool met;
  const _Rule({required this.label, required this.met});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final done = AppStatusColors.of(context, StatusTone.success).foreground;
    return Semantics(
      label: '$label, ${met ? 'done' : 'not yet'}',
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(met ? Icons.check_circle : Icons.radio_button_unchecked, size: 16, color: met ? done : colors.outline),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: met ? done : colors.onSurfaceVariant,
            fontWeight: met ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ]),
    );
  }
}
