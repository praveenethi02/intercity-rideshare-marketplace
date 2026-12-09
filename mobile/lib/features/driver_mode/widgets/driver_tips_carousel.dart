import 'package:flutter/material.dart';

import '../../../core/theme/app_spacing.dart';

typedef _Tip = ({IconData icon, String title, String message});

const _tips = <_Tip>[
  (
    icon: Icons.local_gas_station_rounded,
    title: 'Drive more, earn more',
    message: 'Every seat you share helps pay for your fuel. Post your next trip today.',
  ),
  (
    icon: Icons.event_available_rounded,
    title: 'Post early, fill every seat',
    message: 'Passengers plan ahead. Trips posted a few days before fill up faster.',
  ),
  (
    icon: Icons.star_rounded,
    title: 'Good ratings bring riders',
    message: 'Be on time and keep your car clean. Passengers choose drivers they trust.',
  ),
];

/// A swipeable banner of tips that cheer the driver on, with dots showing which one is open.
class DriverTipsCarousel extends StatefulWidget {
  const DriverTipsCarousel({super.key});

  @override
  State<DriverTipsCarousel> createState() => _DriverTipsCarouselState();
}

class _DriverTipsCarouselState extends State<DriverTipsCarousel> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final height = 128 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4);
    return Column(children: [
      SizedBox(
        height: height,
        child: PageView.builder(
          controller: _controller,
          itemCount: _tips.length,
          onPageChanged: (i) => setState(() => _page = i),
          itemBuilder: (context, i) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: _TipCard(tip: _tips[i], index: i),
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      Semantics(
        label: 'Tip ${_page + 1} of ${_tips.length}',
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < _tips.length; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: i == _page ? 18 : 6,
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: i == _page ? colors.primary : colors.outlineVariant,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ]),
      ),
    ]);
  }
}

class _TipCard extends StatelessWidget {
  final _Tip tip;
  final int index;
  const _TipCard({required this.tip, required this.index});

  static const _gradients = [
    [Color(0xFF1257D9), Color(0xFF3E7BFA)],
    [Color(0xFF0E7A55), Color(0xFF26A774)],
    [Color(0xFFB4590A), Color(0xFFE38A2C)],
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: _gradients[index % _gradients.length],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                tip.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                tip.message,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(color: Colors.white.withValues(alpha: 0.92)),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), shape: BoxShape.circle),
          child: Icon(tip.icon, color: Colors.white, size: 28),
        ),
      ]),
    );
  }
}
