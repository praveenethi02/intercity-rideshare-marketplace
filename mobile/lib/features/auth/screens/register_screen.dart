import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/auth_service.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../widgets/auth_widgets.dart';
import 'create_password_screen.dart';

/// Same rule as personName in the backend.
String? validatePersonName(String? value, String label) {
  final name = (value ?? '').trim();
  if (name.isEmpty) return 'Enter your $label';
  return name.length > 50 ? 'Use 50 characters or fewer' : null;
}

String? validateOptionalEmail(String? value) {
  final email = (value ?? '').trim();
  return email.isEmpty || RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email) ? null : 'Enter a valid email address';
}

/// Sign-up step 2 of 4: name, email and mobile number. Continue opens the password step.
/// Everyone signs up as a passenger; drivers register later from the Driver tab.
class RegisterScreen extends StatefulWidget {
  final AuthService auth;

  /// Picked Driver in the first step. Saved with the account so the app opens on the driver side.
  final bool wantsToDrive;

  /// Called once the code is confirmed and the new user is signed in.
  final void Function(AuthService auth) onSignedIn;

  /// Opens sign in. Without it the link goes back to the screen before.
  final VoidCallback? onSignIn;
  const RegisterScreen({
    super.key,
    required this.auth,
    required this.onSignedIn,
    this.onSignIn,
    this.wantsToDrive = false,
  });

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();

  @override
  void dispose() {
    for (final controller in [_firstName, _lastName, _phone, _email]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _continue() {
    if (!_formKey.currentState!.validate()) return;
    final email = _email.text.trim();
    final details = SignUpDetails(
      firstName: _firstName.text.trim(),
      lastName: _lastName.text.trim(),
      phone: fullPhoneNumber(_phone.text),
      // The backend rejects an empty email, so leave it out.
      email: email.isEmpty ? null : email,
      wantsToDrive: widget.wantsToDrive,
    );
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CreatePasswordScreen(auth: widget.auth, details: details, onSignedIn: widget.onSignedIn),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SignUpStepPage(
      barTitle: 'Sign up',
      step: 2,
      bottom: [
        PillButton(label: 'Continue', arrow: true, onPressed: _continue),
        AuthLinkLine(
          text: 'Already have an account?',
          link: 'Sign in',
          onPressed: widget.onSignIn ?? () => Navigator.of(context).maybePop(),
        ),
      ],
      children: [
        const Center(child: AppMark(size: 96)),
        const SizedBox(height: AppSpacing.sm),
        const AuthHeading(
          title: 'Create Your Account',
          subtitle: 'Share rides between cities across Sri Lanka.',
          centered: true,
        ),
        const SizedBox(height: AppSpacing.xl),
        AuthFieldTheme(
          child: Form(
            key: _formKey,
            child: AutofillGroup(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: LabeledField(
                      label: 'First name',
                      field: TextFormField(
                        controller: _firstName,
                        autofillHints: const [AutofillHints.givenName],
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(labelText: 'First name'),
                        validator: (v) => validatePersonName(v, 'first name'),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: LabeledField(
                      label: 'Last name',
                      field: TextFormField(
                        controller: _lastName,
                        autofillHints: const [AutofillHints.familyName],
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(labelText: 'Last name'),
                        validator: (v) => validatePersonName(v, 'last name'),
                      ),
                    ),
                  ),
                ]),
                const SizedBox(height: AppSpacing.lg),
                LabeledField(
                  label: 'Email address (optional)',
                  field: TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Email (optional)',
                      prefixIcon: Icon(Icons.mail_outline),
                    ),
                    validator: validateOptionalEmail,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                LabeledField(
                  label: 'Mobile number',
                  field: PhoneNumberField(controller: _phone, onSubmitted: (_) => _continue()),
                ),
              ]),
            ),
          ),
        ),
      ],
    );
  }
}

/// A mobile number field with a fixed +94 in front. Use [fullPhoneNumber] on its text.
class PhoneNumberField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String>? onSubmitted;
  final String? helperText;
  const PhoneNumberField({
    super.key,
    required this.controller,
    this.onSubmitted,
    this.helperText = 'We will text a 6-digit code to this number.',
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.phone,
      autofillHints: const [AutofillHints.telephoneNumberNational],
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9 +-]'))],
      textInputAction: onSubmitted == null ? TextInputAction.next : TextInputAction.done,
      onFieldSubmitted: onSubmitted,
      decoration: InputDecoration(
        labelText: 'Mobile number',
        hintText: '77 123 4567',
        helperText: helperText,
        prefixIcon: Padding(
          padding: const EdgeInsets.only(left: AppSpacing.lg, right: AppSpacing.sm),
          child: Text(
            '+94',
            style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.onPrimaryContainer),
          ),
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
      ),
      validator: (v) => validatePhone(fullPhoneNumber(v ?? '')),
    );
  }
}
