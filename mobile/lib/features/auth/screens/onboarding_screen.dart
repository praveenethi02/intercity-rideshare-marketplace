import 'package:flutter/material.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../widgets/auth_widgets.dart';

/// One page of the onboarding carousel.
class OnboardingPage {
  final String title;
  final String message;

  /// Three short labels that float around the logo.
  final List<String> badges;
  const OnboardingPage({required this.title, required this.message, required this.badges});
}

/// The pages shown before Get started. Get started is the last step of the dots.
const onboardingPages = [
  OnboardingPage(
    title: 'Share the ride,\nsplit the cost',
    message: 'Travel between cities with verified drivers already going your way.',
    badges: ['Split the fuel cost', 'Verified drivers', 'Colombo → Kandy'],
  ),
  OnboardingPage(
    title: 'Book a seat\nor bid for it',
    message: 'Pay a fixed price, or name your price on auction trips. Get on at any stop on the route.',
    badges: ['Fixed price', 'Seat auction', 'Join on the way'],
  ),
];

/// Swipeable introduction for people who have not used the app before.
/// Next moves through [onboardingPages]; Next on the last page and Skip call [onFinished].
class OnboardingScreen extends StatefulWidget {
  final VoidCallback onFinished;
  const OnboardingScreen({super.key, required this.onFinished});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_page == onboardingPages.length - 1) {
      widget.onFinished();
      return;
    }
    _pages.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: Column(children: [
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, AppSpacing.md, AppSpacing.xl, 0),
              child: TextButton(
                onPressed: widget.onFinished,
                style: TextButton.styleFrom(
                  backgroundColor: colors.surfaceContainerLow,
                  foregroundColor: colors.onPrimaryContainer,
                  shape: const StadiumBorder(),
                  minimumSize: const Size(64, 44),
                ),
                child: const Text('Skip'),
              ),
            ),
          ),
          Expanded(
            child: PageView(
              controller: _pages,
              onPageChanged: (page) => setState(() => _page = page),
              children: [for (final page in onboardingPages) _PageBody(page: page)],
            ),
          ),
          // Get started is the last step, so it has a dot too.
          StepDots(count: onboardingPages.length + 1, current: _page),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.xl, AppSpacing.xl, AppSpacing.xxl),
            child: PillButton(label: 'Next', arrow: true, onPressed: _next),
          ),
        ]),
      ),
    );
  }
}

class _PageBody extends StatelessWidget {
  final OnboardingPage page;
  const _PageBody({required this.page});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            _Illustration(badges: page.badges),
            const SizedBox(height: AppSpacing.xxl),
            Text(
              page.title,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: colors.onPrimaryContainer,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              page.message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.xl),
          ]),
        ),
      ),
    );
  }
}

/// The car mark in a tinted circle with three labels floating around it.
class _Illustration extends StatelessWidget {
  final List<String> badges;
  const _Illustration({required this.badges});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: 300,
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        Container(decoration: BoxDecoration(shape: BoxShape.circle, color: colors.secondaryContainer)),
        Container(
          width: 200,
          height: 200,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: colors.surface,
            boxShadow: [
              BoxShadow(color: colors.primary.withValues(alpha: 0.18), blurRadius: 36, offset: const Offset(0, 16))
            ],
          ),
          child: const AppMark(size: 200),
        ),
        Positioned(top: 24, left: -8, child: _Badge(badges[0])),
        Positioned(top: 140, right: -12, child: _Badge(badges[1])),
        Positioned(bottom: 16, left: 16, child: _Badge(badges[2], dark: true)),
      ]),
    );
  }
}

class _Badge extends StatelessWidget {
  final String text;
  final bool dark;
  const _Badge(this.text, {this.dark = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        color: dark ? colors.onPrimaryContainer : colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        boxShadow: [BoxShadow(color: colors.shadow, blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: dark ? colors.onPrimary : colors.onPrimaryContainer,
        ),
      ),
    );
  }
}
