import 'package:flutter/material.dart';

import '../../core/auth_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/common_widgets.dart';
import 'edit_profile_screen.dart';

/// The Account tab (SCRUM-298): who is signed in, editing the profile, and signing out.
class AccountScreen extends StatelessWidget {
  final AppUser user;
  final SaveProfile onSaveProfile;
  final Future<void> Function() onSignOut;

  /// Changes the app to driver mode, or opens the driver form for someone who does not drive yet.
  /// Null for admins.
  final VoidCallback? onSwitchToDriver;

  /// Opens My bookings.
  final VoidCallback? onOpenBookings;

  /// Opens the people the user can still rate.
  final VoidCallback? onRateTrips;

  /// Opens the ratings the user received.
  final VoidCallback? onOpenRatings;

  const AccountScreen({
    super.key,
    required this.user,
    required this.onSaveProfile,
    required this.onSignOut,
    this.onSwitchToDriver,
    this.onOpenBookings,
    this.onRateTrips,
    this.onOpenRatings,
  });

  Future<void> _editProfile(BuildContext context) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => EditProfileScreen(user: user, onSave: onSaveProfile)),
    );
    if (saved == true && context.mounted) showSnack(context, 'Profile updated');
  }

  Future<void> _signOut(BuildContext context) async {
    final ok = await confirmDialog(
      context,
      title: 'Sign out?',
      message: 'You are signed in as ${user.fullName}.',
      confirmLabel: 'Sign out',
      destructive: true,
    );
    if (ok) await onSignOut();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: ListView(
        padding: AppSpacing.screen,
        children: [
          _ProfileHeader(user: user),
          if (onSwitchToDriver case final onSwitch?) ...[
            const SizedBox(height: AppSpacing.md),
            ModeSwitchCard(
              title: 'You are in passenger mode',
              message: user.showsDriverSide
                  ? 'Offering a trip? Switch to driver mode.'
                  : 'Have a vehicle? Become a driver and earn from your empty seats.',
              onSwitch: onSwitch,
            ),
          ],
          if (onOpenBookings != null) ...[
            const SectionTitle('Trips'),
            Card(
              child: ListTile(
                leading: const Icon(Icons.confirmation_number_outlined),
                title: const Text('My bookings'),
                subtitle: const Text('Your seats on upcoming and past trips'),
                trailing: const Icon(Icons.chevron_right),
                onTap: onOpenBookings,
              ),
            ),
          ],
          if (onRateTrips != null && onOpenRatings != null) ...[
            const SectionTitle('Ratings'),
            Card(
              child: Column(children: [
                ListTile(
                  leading: const Icon(Icons.rate_review_outlined),
                  title: const Text('Rate your trips'),
                  subtitle: const Text('People from your completed trips'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onRateTrips,
                ),
                const Divider(indent: AppSpacing.lg, endIndent: AppSpacing.lg),
                ListTile(
                  leading: const Icon(Icons.star_outline_rounded),
                  title: const Text('My ratings'),
                  subtitle: const Text('What others said about you'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onOpenRatings,
                ),
              ]),
            ),
          ],
          const SectionTitle('Profile'),
          Card(
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: const Text('Edit profile'),
                subtitle: const Text('Your name and email'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _editProfile(context),
              ),
            ]),
          ),
          const SizedBox(height: AppSpacing.xl),
          OutlinedButton.icon(
            onPressed: () => _signOut(context),
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
              side: BorderSide(color: theme.colorScheme.errorContainer),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Ride Share',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  final AppUser user;
  const _ProfileHeader({required this.user});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final email = user.email;
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(children: [
        CircleAvatar(
          radius: 40,
          backgroundColor: colors.primaryContainer,
          child: Text(
            user.initials,
            style: theme.textTheme.headlineSmall?.copyWith(color: colors.onPrimaryContainer),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(user.fullName, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        AppBadge(
          user.roleLabel,
          tone: user.isDriver ? StatusTone.success : StatusTone.info,
          icon: user.isDriver ? Icons.directions_car : Icons.person,
        ),
        const SizedBox(height: AppSpacing.lg),
        _Detail(icon: Icons.phone_outlined, text: user.phone),
        if (email != null && email.isNotEmpty) _Detail(icon: Icons.mail_outline, text: email),
      ]),
    );
  }
}

class _Detail extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Detail({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: AppSpacing.sm),
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      ]),
    );
  }
}

/// "You are in passenger mode" or "You are in driver mode", with a blue Switch button.
class ModeSwitchCard extends StatelessWidget {
  final String title;
  final String message;
  final VoidCallback onSwitch;
  const ModeSwitchCard({super.key, required this.title, required this.message, required this.onSwitch});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.secondaryContainer,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.md + 2, AppSpacing.md, AppSpacing.md + 2, AppSpacing.md),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.swap_horiz_rounded, color: colors.primary),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                title,
                style:
                    theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: colors.onPrimaryContainer),
              ),
              const SizedBox(height: 2),
              Text(message, style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
            ]),
          ),
          const SizedBox(width: AppSpacing.sm),
          FilledButton(
            onPressed: onSwitch,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            ),
            child: const Text('Switch'),
          ),
        ]),
      ),
    );
  }
}
