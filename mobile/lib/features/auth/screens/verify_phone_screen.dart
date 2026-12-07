import 'package:flutter/material.dart';

import '../../../core/auth_service.dart';
import '../../../core/theme/app_spacing.dart';
import '../widgets/auth_widgets.dart';

/// Length of the codes the backend sends.
const otpLength = 6;

/// Confirms the code sent to the phone. A correct code activates the account and signs the user in.
/// The code is typed on a number pad on the screen.
class VerifyPhoneScreen extends StatefulWidget {
  final AuthService auth;
  final String phone;
  final void Function(AuthService auth) onSignedIn;

  /// The sign-up step this is, or null when an existing account verifies its number from sign in.
  final int? step;
  const VerifyPhoneScreen({super.key, required this.auth, required this.phone, required this.onSignedIn, this.step});

  @override
  State<VerifyPhoneScreen> createState() => _VerifyPhoneScreenState();
}

class _VerifyPhoneScreenState extends State<VerifyPhoneScreen> {
  String _code = '';
  bool _busy = false;
  String? _error;

  void _type(String digit) {
    if (_busy || _code.length >= otpLength) return;
    setState(() {
      _code += digit;
      _error = null;
    });
  }

  void _delete() {
    if (_busy || _code.isEmpty) return;
    setState(() => _code = _code.substring(0, _code.length - 1));
  }

  Future<void> _submit() async {
    final invalid = validateOtp(_code);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.auth.verifyOtp(widget.phone, _code);
      if (!mounted) return;
      // The next screen replaces the first one, so remove the screens opened on top of it.
      Navigator.of(context).popUntil((route) => route.isFirst);
      widget.onSignedIn(widget.auth);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = authErrorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SignUpStepPage(
      barTitle: 'Verification',
      step: widget.step,
      bottom: [
        AuthError(_error),
        PillButton(label: 'Verify code', busy: _busy, onPressed: _submit),
        const SizedBox(height: AppSpacing.md),
        NumberPad(onDigit: _type, onDelete: _delete),
      ],
      children: [
        AuthHeading(
          title: 'Phone verification',
          subtitle: 'Enter the $otpLength-digit code we sent to ${widget.phone}. It expires in 5 minutes.',
        ),
        const SizedBox(height: AppSpacing.xxl),
        CodeSlots(code: _code, length: otpLength),
        const SizedBox(height: AppSpacing.lg),
        Center(
          child: ResendCodeButton(
            onResend: () => widget.auth.resendOtp(widget.phone),
            onResult: (error) => setState(() => _error = error),
          ),
        ),
      ],
    );
  }
}

/// The typed digits in large type, a caret at the next place and dots for the places left.
class CodeSlots extends StatelessWidget {
  final String code;
  final int length;
  const CodeSlots({super.key, required this.code, required this.length});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      label: 'Code, ${code.length} of $length digits entered',
      excludeSemantics: true,
      child: SizedBox(
        height: 64,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < length; i++)
            SizedBox(
              width: 40,
              child: Center(
                child: i < code.length
                    ? Text(
                        code[i],
                        style: theme.textTheme.headlineLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: colors.onPrimaryContainer,
                        ),
                      )
                    : i == code.length
                        ? Container(
                            width: 3,
                            height: 36,
                            decoration: BoxDecoration(color: colors.primary, borderRadius: BorderRadius.circular(2)),
                          )
                        : Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(color: colors.outlineVariant, shape: BoxShape.circle),
                          ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Digits 1 to 9, then 0 and a delete key, on a grey panel.
class NumberPad extends StatelessWidget {
  final ValueChanged<String> onDigit;
  final VoidCallback onDelete;
  const NumberPad({super.key, required this.onDigit, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    Widget key(String digit) => _Key(
          label: digit,
          onTap: () => onDigit(digit),
          child: Text(digit, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600)),
        );
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(color: colors.surfaceContainerLow, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Column(children: [
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(children: [for (final digit in row) Expanded(child: key(digit))]),
        Row(children: [
          const Expanded(child: SizedBox()),
          Expanded(child: key('0')),
          Expanded(
            child: _Key(
              label: 'Delete',
              onTap: onDelete,
              child: Icon(Icons.backspace_outlined, color: colors.onPrimaryContainer),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _Key extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Widget child;
  const _Key({required this.label, required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: SizedBox(height: 52, child: Center(child: child)),
      ),
    );
  }
}
