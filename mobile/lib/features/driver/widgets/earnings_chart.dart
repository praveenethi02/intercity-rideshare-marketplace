import 'package:flutter/material.dart';

import '../../../core/formatters.dart';
import '../models/driver_models.dart';

const _monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// SCRUM-45: seat earnings per month as a bar chart, latest months on the right.
class EarningsChart extends StatelessWidget {
  final List<EarningsMonth> months;

  /// Draws for a navy card: soft blue bars with the latest month brighter, and light labels.
  final bool onDark;

  /// The most bars shown, so each one stays readable on a phone.
  static const maxBars = 6;
  static const _barAreaHeight = 140.0;

  const EarningsChart({super.key, required this.months, this.onDark = false});

  /// Adds the empty months between the first and last month, and keeps the latest [maxBars].
  static List<EarningsMonth> withGapsFilled(List<EarningsMonth> months) {
    if (months.isEmpty) return const [];
    final byKey = {for (final m in months) m.year * 12 + m.month - 1: m};
    final keys = byKey.keys.toList()..sort();
    final last = keys.last;
    final first = keys.first > last - maxBars + 1 ? keys.first : last - maxBars + 1;
    return [
      for (var key = first; key <= last; key++)
        byKey[key] ?? EarningsMonth(year: key ~/ 12, month: key % 12 + 1, seatEarnings: 0, completedTrips: 0),
    ];
  }

  /// 120000 cents -> "1.2k", 25000000 -> "250k", 150000000 -> "1.5M".
  static String compactLkr(int cents) {
    final rupees = cents / 100;
    String trim(double v) => v.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');
    if (rupees >= 1000000) return '${trim(rupees / 1000000)}M';
    if (rupees >= 10000) return '${(rupees / 1000).round()}k';
    if (rupees >= 1000) return '${trim(rupees / 1000)}k';
    return rupees.round().toString();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const light = Color(0xFFD8E3FF);
    final labelColor = onDark ? light : null;
    final mutedColor = onDark ? light : theme.colorScheme.onSurfaceVariant;
    final bars = withGapsFilled(months);
    if (bars.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(
          'No completed trips in this period yet.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: mutedColor),
        ),
      );
    }

    final highest = bars.map((m) => m.seatEarnings).reduce((a, b) => a > b ? a : b);
    final showYear = bars.first.year != bars.last.year;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final m in bars)
          Expanded(
            child: Semantics(
              container: true,
              label: '${_monthNames[m.month - 1]} ${m.year}: ${formatLkr(m.seatEarnings)}, '
                  '${m.completedTrips} completed ${m.completedTrips == 1 ? 'trip' : 'trips'}',
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(children: [
                  Text(compactLkr(m.seatEarnings), style: theme.textTheme.labelSmall?.copyWith(color: labelColor)),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: _barAreaHeight,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        key: ValueKey('earnings-bar-${m.year}-${m.month}'),
                        height: highest == 0 || m.seatEarnings == 0
                            ? 2
                            : (_barAreaHeight * m.seatEarnings / highest).clamp(4, _barAreaHeight).toDouble(),
                        decoration: BoxDecoration(
                          color: onDark
                              ? (identical(m, bars.last) ? const Color(0xFF6FA0FF) : const Color(0xFF3A5688))
                              : m.seatEarnings == 0
                                  ? theme.colorScheme.outlineVariant
                                  : theme.colorScheme.primary,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(_monthNames[m.month - 1], style: theme.textTheme.labelMedium?.copyWith(color: labelColor)),
                  if (showYear)
                    Text(
                      '${m.year}',
                      style: theme.textTheme.labelSmall?.copyWith(color: mutedColor),
                    ),
                ]),
              ),
            ),
          ),
      ],
    );
  }
}
