import 'package:flutter/material.dart';

import '../../../core/auth_service.dart';
import '../../../core/theme/app_spacing.dart';
import '../widgets/auth_widgets.dart';
import 'register_screen.dart';

/// What a new user wants to do first.
enum StartRole { passenger, driver }

/// Opens sign-up: the role step, then the details, password and code steps.
/// [onSignedUp] gets the role once the code is confirmed and the new user is signed in.
Route<void> signUpRoute({
  required AuthService auth,
  required void Function(AuthService auth, StartRole role) onSignedUp,
  VoidCallback? onSignIn,
}) {
  return MaterialPageRoute<void>(
    builder: (context) => ChooseRoleScreen(
      onSignIn: onSignIn,
      onChosen: (role) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => RegisterScreen(
            auth: auth,
            wantsToDrive: role == StartRole.driver,
            onSignedIn: (signedIn) => onSignedUp(signedIn, role),
            onSignIn: onSignIn,
          ),
        ),
      ),
    ),
  );
}

/// Sign-up step 1 of 4: the user picks passenger or driver, and the app opens on that side afterwards.
class ChooseRoleScreen extends StatefulWidget {
  final ValueChanged<StartRole> onChosen;

  /// Opens sign in. Without it the link is hidden.
  final VoidCallback? onSignIn;
  const ChooseRoleScreen({super.key, required this.onChosen, this.onSignIn});

  @override
  State<ChooseRoleScreen> createState() => _ChooseRoleScreenState();
}

class _ChooseRoleScreenState extends State<ChooseRoleScreen> {
  StartRole _role = StartRole.passenger;

  @override
  Widget build(BuildContext context) {
    final onSignIn = widget.onSignIn;
    return SignUpStepPage(
      barTitle: 'Create my account',
      step: 1,
      bottom: [
        PillButton(
          label: _role == StartRole.passenger ? 'Continue as passenger' : 'Continue as driver',
          arrow: true,
          onPressed: () => widget.onChosen(_role),
        ),
        if (onSignIn != null) AuthLinkLine(text: 'Already have an account?', link: 'Sign in', onPressed: onSignIn),
      ],
      children: [
        const AuthHeading(
          title: 'How will you travel?',
          subtitle: 'Pick one to start. You can switch any time from the app.',
        ),
        const SizedBox(height: AppSpacing.xl),
        _RoleCard(
          icon: Icons.airline_seat_recline_normal,
          title: 'Passenger',
          text: 'Find a ride, book a seat or bid for one.',
          selected: _role == StartRole.passenger,
          onTap: () => setState(() => _role = StartRole.passenger),
        ),
        const SizedBox(height: AppSpacing.md),
        _RoleCard(
          icon: Icons.directions_car,
          title: 'Driver',
          text: 'Offer your empty seats and share the fuel cost.',
          selected: _role == StartRole.driver,
          onTap: () => setState(() => _role = StartRole.driver),
        ),
        const SizedBox(height: AppSpacing.lg),
        ExcludeSemantics(
          child: Image.asset('assets/images/role_illustration.png', height: 200, fit: BoxFit.contain),
        ),
      ],
    );
  }
}

class _RoleCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final bool selected;
  final VoidCallback onTap;
  const _RoleCard({
    required this.icon,
    required this.title,
    required this.text,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      button: true,
      child: Material(
        color: selected ? colors.secondaryContainer : colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: selected ? colors.primary : colors.outlineVariant, width: selected ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Row(children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: selected ? colors.primary : colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(icon, color: selected ? colors.onPrimary : colors.onPrimaryContainer),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(text, style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                ]),
              ),
              const SizedBox(width: AppSpacing.sm),
              Icon(
                selected ? Icons.check_circle : Icons.radio_button_unchecked,
                color: selected ? colors.primary : colors.outline,
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
