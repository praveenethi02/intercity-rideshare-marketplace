import 'package:flutter/material.dart';

import '../../core/theme/app_spacing.dart';
import '../../core/widgets/common_widgets.dart';

/// Shown while the app signs the user back in from a saved session (SCRUM-298).
/// The brand-blue screen from the onboarding redesign: the car mark on a white tile, the name and
/// the tagline, with a spinner at the bottom.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  static const tagline = 'Share a ride · Go together';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ring = colors.onPrimary.withValues(alpha: 0.14);
    return Scaffold(
      backgroundColor: colors.primary,
      body: Stack(children: [
        // Two thin rings behind the logo, only for decoration.
        Positioned.fill(
          child: IgnorePointer(
            child: Align(
              alignment: const Alignment(0, -0.2),
              child: OverflowBox(
                maxWidth: 520,
                maxHeight: 520,
                child: Stack(alignment: Alignment.center, children: [
                  _Ring(size: 520, color: ring),
                  _Ring(size: 380, color: ring),
                ]),
              ),
            ),
          ),
        ),
        SafeArea(
          child: SizedBox(
            width: double.infinity,
            child: Column(children: [
              const Spacer(flex: 3),
              Container(
                width: 148,
                height: 148,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(40),
                  boxShadow: [BoxShadow(color: colors.shadow, blurRadius: 40, offset: const Offset(0, 20))],
                ),
                child: const AppMark(size: 148),
              ),
              const SizedBox(height: AppSpacing.xl),
              Text.rich(
                TextSpan(children: [
                  const TextSpan(text: 'Ride '),
                  TextSpan(text: 'Share', style: TextStyle(color: colors.primaryContainer)),
                ]),
                style: theme.textTheme.displaySmall?.copyWith(
                  color: colors.onPrimary,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                tagline,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(color: colors.onPrimary.withValues(alpha: 0.85)),
              ),
              const Spacer(flex: 2),
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 3, color: colors.onPrimary),
              ),
              const SizedBox(height: AppSpacing.xxl * 2),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Ring extends StatelessWidget {
  final double size;
  final Color color;
  const _Ring({required this.size, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: color)),
      );
}
