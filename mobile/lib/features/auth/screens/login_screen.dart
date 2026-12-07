import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../../core/api_client.dart';
import '../../../core/auth_service.dart';
import '../../../core/session_store.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../widgets/auth_widgets.dart';
import 'forgot_password_screen.dart';
import 'choose_role_screen.dart';
import 'register_screen.dart' show PhoneNumberField;
import 'verify_phone_screen.dart';

/// The API address used when none was saved. Release builds get it at build time:
/// `flutter build apk --dart-define=API_BASE_URL=http://<server>:4000/api/v1`.
/// Without it the app talks to your computer: localhost on web, 10.0.2.2 from the Android emulator.
String defaultApiBaseUrl({
  String fromEnvironment = const String.fromEnvironment('API_BASE_URL'),
  bool isWeb = kIsWeb,
}) {
  if (fromEnvironment.isNotEmpty) return fromEnvironment;
  return isWeb ? 'http://localhost:4000/api/v1' : 'http://10.0.2.2:4000/api/v1';
}

/// First screen of the app. Registration and password reset open from here.
class LoginScreen extends StatefulWidget {
  final void Function(AuthService auth) onSignedIn;

  /// Keeps the user signed in after the app closes.
  final SessionStore? store;

  /// The API address used last time, if any.
  final String? initialBaseUrl;

  /// The API address when none was saved. Defaults to [defaultApiBaseUrl].
  final String? defaultBaseUrl;

  /// Lets tests answer the API calls.
  final http.Client? httpClient;

  /// Shows the API address field. Release builds hide it, so users cannot change the server.
  final bool showDeveloperSettings;

  /// Called when someone signs up from here and confirms their code, with the role they picked.
  /// Defaults to [onSignedIn].
  final void Function(AuthService auth, StartRole role)? onSignedUp;

  const LoginScreen({
    super.key,
    required this.onSignedIn,
    this.store,
    this.initialBaseUrl,
    this.defaultBaseUrl,
    this.httpClient,
    this.showDeveloperSettings = !kReleaseMode,
    this.onSignedUp,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _baseUrl = TextEditingController(
    text: widget.initialBaseUrl ?? widget.defaultBaseUrl ?? defaultApiBaseUrl(),
  );
  final _phone = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _baseUrl.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  AuthService? _createAuth() {
    final url = _baseUrl.text.trim().replaceAll(RegExp(r'/+$'), '');
    if (!url.startsWith('http')) {
      setState(() => _error = 'Check the API base URL in Developer settings.');
      return null;
    }
    return AuthService(url, httpClient: widget.httpClient, store: widget.store);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = _createAuth();
    if (auth == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await auth.login(fullPhoneNumber(_phone.text), _password.text);
      if (mounted) widget.onSignedIn(auth);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'PHONE_NOT_VERIFIED') {
        await _verifyPhone(auth);
      } else {
        setState(() => _error = authErrorText(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The account exists but its phone was never verified, so send a code and ask for it.
  Future<void> _verifyPhone(AuthService auth) async {
    final phone = fullPhoneNumber(_phone.text);
    try {
      await auth.resendOtp(phone);
    } on ApiException catch (e) {
      // A code sent moments ago still works, so only other failures stop here.
      if (e.code != 'OTP_COOLDOWN') {
        if (mounted) setState(() => _error = authErrorText(e));
        return;
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VerifyPhoneScreen(auth: auth, phone: phone, onSignedIn: widget.onSignedIn),
      ),
    );
  }

  Future<void> _forgotPassword() async {
    final auth = _createAuth();
    if (auth == null) return;
    setState(() => _error = null);
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
          builder: (_) => ForgotPasswordScreen(
              auth: auth, initialPhone: _phone.text.trim().isEmpty ? '' : fullPhoneNumber(_phone.text))),
    );
    if (changed == true && mounted) {
      _password.clear();
      showSnack(context, 'Password changed. Sign in with your new password.');
    }
  }

  void _signUp() {
    final auth = _createAuth();
    if (auth == null) return;
    setState(() => _error = null);
    final navigator = Navigator.of(context);
    navigator.push(
      signUpRoute(
        auth: auth,
        onSignedUp: widget.onSignedUp ?? (signedIn, _) => widget.onSignedIn(signedIn),
        onSignIn: () => navigator.popUntil((route) => route.isFirst),
      ),
    );
  }

  void _comingSoon(String what) => showSnack(context, '$what is coming soon.');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: Navigator.canPop(context) ? AppBar(backgroundColor: colors.surface) : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.sm, AppSpacing.xl, AppSpacing.xl),
              children: [
                const Center(child: AppLogo(size: 168)),
                const AuthHeading(
                  title: 'Login to Your Account',
                  subtitle: 'Book your seat, bid fairly, travel safely.',
                  centered: true,
                ),
                const SizedBox(height: AppSpacing.xl),
                AuthFieldTheme(
                  child: Form(
                    key: _formKey,
                    child: AutofillGroup(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        LabeledField(
                          label: 'Mobile number',
                          field: PhoneNumberField(controller: _phone, helperText: null),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        LabeledField(
                          label: 'Password',
                          field: PasswordField(
                            controller: _password,
                            validator: (v) => (v == null || v.isEmpty) ? 'Enter your password' : null,
                            onSubmitted: (_) => _busy ? null : _submit(),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(onPressed: _forgotPassword, child: const Text('Forgot password?')),
                ),
                const SizedBox(height: AppSpacing.xs),
                AuthError(_error),
                PillButton(label: 'Sign in', busy: _busy, onPressed: _submit),
                const SizedBox(height: AppSpacing.xl),
                Row(children: [
                  const Expanded(child: Divider()),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                    child: Text(
                      'or find us on',
                      style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                    ),
                  ),
                  const Expanded(child: Divider()),
                ]),
                const SizedBox(height: AppSpacing.lg),
                // The Facebook page and the website are not made yet, so these say so for now.
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  SocialButton(
                    label: 'Our Facebook page',
                    logo: const Icon(Icons.facebook, size: 30, color: facebookBlue),
                    onPressed: () => _comingSoon('Our Facebook page'),
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  SocialButton(
                    label: 'Our website',
                    logo: const GoogleLogo(),
                    onPressed: () => _comingSoon('Our website'),
                  ),
                ]),
                const SizedBox(height: AppSpacing.md),
                AuthLinkLine(
                  text: "Don't have an account?",
                  link: 'Sign up',
                  onPressed: _signUp,
                ),
                if (widget.showDeveloperSettings) ...[
                  const SizedBox(height: AppSpacing.md),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Developer settings'),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: TextField(
                          controller: _baseUrl,
                          decoration: const InputDecoration(
                            labelText: 'API base URL',
                            helperText:
                                "Android emulator: 10.0.2.2 · iOS simulator: localhost · phone: your computer's Wi-Fi IP",
                            helperMaxLines: 2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
