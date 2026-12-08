import 'package:flutter/material.dart';

import '../../core/auth_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/common_widgets.dart';
import '../account/edit_profile_screen.dart';
import '../driver/driver.dart';
import '../trips/trips.dart';
import 'widgets/driver_mode_widgets.dart';

/// The driver Account tab: who is driving, a switch back to passenger mode, the driving pages
/// (vehicles, documents, saved routes, trip history) and the account itself.
class DriverAccountScreen extends StatefulWidget {
  final AppUser user;
  final DriverRepository repository;
  final SaveProfile onSaveProfile;
  final Future<void> Function() onSignOut;

  /// Changes the app to passenger mode.
  final VoidCallback onSwitchToPassenger;

  /// Opens the ratings this user received.
  final VoidCallback? onOpenRatings;

  /// Lets the app know the user registered as a driver from here.
  final VoidCallback? onBecameDriver;

  const DriverAccountScreen({
    super.key,
    required this.user,
    required this.repository,
    required this.onSaveProfile,
    required this.onSignOut,
    required this.onSwitchToPassenger,
    this.onOpenRatings,
    this.onBecameDriver,
  });

  @override
  State<DriverAccountScreen> createState() => _DriverAccountScreenState();
}

class _DriverAccountScreenState extends State<DriverAccountScreen> {
  late Future<DriverProfile?> _driver = _load();

  /// The profile only adds the rating and verified badge, so the page still works without it.
  Future<DriverProfile?> _load() => widget.repository.myProfile().catchError((Object _) => null);

  void _reload() => setState(() {
        _driver = _load();
      });

  Future<void> _push(Widget screen) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _register() async {
    final registered = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => BecomeDriverScreen(repository: widget.repository)),
    );
    if (registered != true) return;
    widget.onBecameDriver?.call();
    if (mounted) _reload();
  }

  Future<void> _openDriverProfile(DriverProfile driver) async {
    await _push(DriverProfileScreen(repository: widget.repository, driver: driver));
    if (mounted) _reload();
  }

  Future<void> _editProfile() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => EditProfileScreen(user: widget.user, onSave: widget.onSaveProfile)),
    );
    if (saved == true && mounted) showSnack(context, 'Profile updated');
  }

  Future<void> _signOut() async {
    final ok = await confirmDialog(
      context,
      title: 'Sign out?',
      message: 'You are signed in as ${widget.user.fullName}.',
      confirmLabel: 'Sign out',
      destructive: true,
    );
    if (ok) await widget.onSignOut();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: FutureBuilder<DriverProfile?>(
          future: _driver,
          builder: (context, snap) {
            final loaded = snap.connectionState == ConnectionState.done;
            final driver = snap.data;
            return ListView(
              padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.xxl),
              children: [
                const DriverPageTitle('Account'),
                const SizedBox(height: AppSpacing.lg),
                _ProfileCard(user: widget.user, driver: driver),
                const SizedBox(height: AppSpacing.md),
                _ModeCard(onSwitch: widget.onSwitchToPassenger),
                const SizedBox(height: AppSpacing.xl),
                const DriverSectionHeader('Driving'),
                const SizedBox(height: AppSpacing.sm),
                _LinkGroup(links: [
                  if (loaded && driver == null)
                    _Link(Icons.badge_outlined, 'Register as a driver', 'Your licence and documents', _register),
                  _Link(Icons.directions_car_outlined, 'My vehicles', 'Add a vehicle and see its review',
                      () => Navigator.of(context).pushNamed('/vehicles')),
                  if (driver != null) ...[
                    _Link(Icons.folder_outlined, 'Documents', 'Licence, NIC and photos',
                        () => _push(DriverDocumentsScreen(repository: widget.repository))),
                    _Link(Icons.badge_outlined, 'Driver details', 'Licence, address and emergency contact',
                        () => _openDriverProfile(driver)),
                  ],
                  _Link(Icons.alt_route, 'Saved routes', 'Routes you drive often',
                      () => _push(const SavedRoutesScreen())),
                  _Link(Icons.event_note_outlined, 'My trips', 'Upcoming and past trips',
                      () => _push(const DriverTripsScreen())),
                  _Link(Icons.history, 'Trip history', 'Every trip you offered',
                      () => _push(DriverTripHistoryScreen(repository: widget.repository))),
                ]),
                const SizedBox(height: AppSpacing.xl),
                const DriverSectionHeader('Account'),
                const SizedBox(height: AppSpacing.sm),
                _LinkGroup(links: [
                  if (widget.onOpenRatings != null)
                    _Link(Icons.star_outline_rounded, 'My ratings', 'What passengers said about you',
                        widget.onOpenRatings!),
                  _Link(Icons.person_outline, 'Edit profile', 'Your name and email', _editProfile),
                ]),
                const SizedBox(height: AppSpacing.xl),
                OutlinedButton.icon(
                  onPressed: _signOut,
                  icon: const Icon(Icons.logout),
                  label: const Text('Sign out'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                    side: BorderSide(color: Theme.of(context).colorScheme.errorContainer),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  final AppUser user;
  final DriverProfile? driver;
  const _ProfileCard({required this.user, required this.driver});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final d = driver;
    return DriverCard(
      child: Row(children: [
        CircleAvatar(
          radius: 30,
          backgroundColor: colors.primaryContainer,
          child: Text(
            user.initials,
            style: theme.textTheme.titleLarge?.copyWith(color: colors.onPrimaryContainer, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(width: AppSpacing.lg),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              user.fullName,
              style:
                  theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: colors.onPrimaryContainer),
            ),
            Text(user.phone, style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
            if (d != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.xs, children: [
                if (d.ratingCount > 0)
                  Semantics(
                    label: 'Rated ${d.averageRating.toStringAsFixed(1)} from ${d.ratingCount} '
                        '${d.ratingCount == 1 ? 'rating' : 'ratings'}',
                    excludeSemantics: true,
                    child: AppBadge(
                      '${d.averageRating.toStringAsFixed(1)} (${d.ratingCount})',
                      tone: StatusTone.info,
                      icon: Icons.star_rounded,
                    ),
                  ),
                if (d.isApproved)
                  const AppBadge('Verified', tone: StatusTone.success, icon: Icons.verified_outlined)
                else
                  const AppBadge('In review', tone: StatusTone.warning, icon: Icons.hourglass_top),
              ]),
            ],
          ]),
        ),
      ]),
    );
  }
}

class _ModeCard extends StatelessWidget {
  final VoidCallback onSwitch;
  const _ModeCard({required this.onSwitch});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.secondaryContainer,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(children: [
          Icon(Icons.swap_horiz_rounded, color: colors.primary),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                'You are in driver mode',
                style:
                    theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: colors.onPrimaryContainer),
              ),
              Text(
                'Switch to book seats on other trips.',
                style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
              ),
            ]),
          ),
          const SizedBox(width: AppSpacing.sm),
          FilledButton(onPressed: onSwitch, child: const Text('Switch')),
        ]),
      ),
    );
  }
}

class _Link {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const _Link(this.icon, this.title, this.subtitle, this.onTap);
}

class _LinkGroup extends StatelessWidget {
  final List<_Link> links;
  const _LinkGroup({required this.links});

  @override
  Widget build(BuildContext context) {
    return DriverCard(
      padding: EdgeInsets.zero,
      child: Column(children: [
        for (var i = 0; i < links.length; i++) ...[
          if (i > 0) const Divider(height: 1, indent: AppSpacing.lg, endIndent: AppSpacing.lg),
          ListTile(
            leading: Icon(links[i].icon),
            title: Text(links[i].title),
            subtitle: Text(links[i].subtitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: links[i].onTap,
          ),
        ],
      ]),
    );
  }
}
