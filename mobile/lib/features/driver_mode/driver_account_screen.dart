import 'package:flutter/material.dart';

import '../../core/auth_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/common_widgets.dart';
import '../account/account_screen.dart' show ModeSwitchCard;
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
                _ProfileCard(user: widget.user, driver: driver, onEdit: _editProfile),
                const SizedBox(height: AppSpacing.md),
                ModeSwitchCard(
                  title: 'You are in driver mode',
                  message: 'Need a seat yourself? Book as a passenger.',
                  onSwitch: widget.onSwitchToPassenger,
                ),
                const SizedBox(height: AppSpacing.xl),
                const _SmallCaps('DRIVING'),
                const SizedBox(height: AppSpacing.sm),
                _LinkGroup(links: [
                  if (loaded && driver == null)
                    _Link(Icons.badge_outlined, 'Register as a driver', 'Your licence and documents', _register),
                  _Link(Icons.directions_car_outlined, 'My vehicles', 'Add a vehicle and see its review',
                      () => Navigator.of(context).pushNamed('/vehicles')),
                  if (driver != null) ...[
                    _Link(
                      Icons.description_outlined,
                      'Documents',
                      'Licence, ID and photos',
                      () => _push(DriverDocumentsScreen(repository: widget.repository)),
                      badge: _documentsBadge(driver),
                    ),
                    _Link(Icons.badge_outlined, 'Driver details', 'Licence, address and emergency contact',
                        () => _openDriverProfile(driver)),
                  ],
                  _Link(
                      Icons.alt_route, 'Saved routes', 'Routes ready to reuse', () => _push(const SavedRoutesScreen())),
                  _Link(
                    Icons.history,
                    'Trip history',
                    driver == null
                        ? 'Every trip you offered'
                        : '${driver.completedTrips} completed ${driver.completedTrips == 1 ? 'trip' : 'trips'}',
                    () => _push(DriverTripHistoryScreen(repository: widget.repository)),
                  ),
                ]),
                const SizedBox(height: AppSpacing.xl),
                const _SmallCaps('ACCOUNT'),
                const SizedBox(height: AppSpacing.sm),
                _LinkGroup(links: [
                  if (widget.onOpenRatings != null)
                    _Link(Icons.star_outline_rounded, 'Ratings from passengers', null, widget.onOpenRatings!),
                  _Link(Icons.person_outline, 'Edit profile', null, _editProfile),
                  _Link(Icons.logout, 'Sign out', null, _signOut, danger: true),
                ]),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A small grey heading such as DRIVING.
class _SmallCaps extends StatelessWidget {
  final String text;
  const _SmallCaps(this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: AppSpacing.xs),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
        ),
      ),
    );
  }
}

/// How many documents are still missing, or the review state, as a small badge.
(String, StatusTone)? _documentsBadge(DriverProfile driver) {
  final uploaded = driverDocumentTypes.where((t) => driver.documents.any((d) => d.type == t)).length;
  final missing = driverDocumentTypes.length - uploaded;
  if (missing > 0) return ('$missing to upload', StatusTone.warning);
  if (driver.verification == 'REJECTED') return ('Needs changes', StatusTone.danger);
  if (driver.isApproved) return ('Approved', StatusTone.success);
  return ('In review', StatusTone.info);
}

class _ProfileCard extends StatelessWidget {
  final AppUser user;
  final DriverProfile? driver;
  final VoidCallback onEdit;
  const _ProfileCard({required this.user, required this.driver, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final d = driver;
    final success = AppStatusColors.of(context, StatusTone.success).foreground;
    final rating = d != null && d.ratingCount > 0 ? ' · ★ ${d.averageRating.toStringAsFixed(1)}' : '';
    return DriverCard(
      padding: const EdgeInsets.all(AppSpacing.md + 2),
      child: Row(children: [
        CircleAvatar(
          radius: 30,
          backgroundColor: colors.primary,
          child: Text(
            user.initials,
            style: theme.textTheme.titleLarge?.copyWith(color: colors.onPrimary, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(width: AppSpacing.md + 2),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              user.fullName,
              style:
                  theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: colors.onPrimaryContainer),
            ),
            if (d != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  Icon(
                    d.isApproved ? Icons.verified_user_outlined : Icons.hourglass_top,
                    size: 15,
                    color: d.isApproved ? success : AppStatusColors.of(context, StatusTone.warning).foreground,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      '${d.isApproved ? 'Verified driver' : 'In review'}$rating',
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: d.isApproved ? success : AppStatusColors.of(context, StatusTone.warning).foreground,
                      ),
                    ),
                  ),
                ]),
              ),
            Text(user.phone, style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
          ]),
        ),
        IconButton.outlined(
          tooltip: 'Edit profile',
          onPressed: onEdit,
          style: IconButton.styleFrom(side: BorderSide(color: colors.outlineVariant)),
          icon: Icon(Icons.edit_outlined, size: 18, color: colors.onPrimaryContainer),
        ),
      ]),
    );
  }
}

class _Link {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final (String, StatusTone)? badge;
  final bool danger;
  const _Link(this.icon, this.title, this.subtitle, this.onTap, {this.badge, this.danger = false});
}

class _LinkGroup extends StatelessWidget {
  final List<_Link> links;
  const _LinkGroup({required this.links});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DriverCard(
      padding: EdgeInsets.zero,
      child: Column(children: [
        for (var i = 0; i < links.length; i++) ...[
          if (i > 0) Divider(height: 1, color: colors.outlineVariant.withValues(alpha: 0.6)),
          _row(context, links[i]),
        ],
      ]),
    );
  }

  Widget _row(BuildContext context, _Link link) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final color = link.danger ? colors.error : colors.primary;
    final badge = link.badge;
    return ListTile(
      minTileHeight: link.subtitle == null ? 52 : 58,
      leading: Icon(link.icon, color: color),
      title: Text(
        link.title,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: link.danger ? colors.error : null,
        ),
      ),
      subtitle: link.subtitle == null
          ? null
          : Text(link.subtitle!, style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
      trailing: link.danger
          ? null
          : badge != null
              ? AppBadge(badge.$1, tone: badge.$2)
              : Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
      onTap: link.onTap,
    );
  }
}
