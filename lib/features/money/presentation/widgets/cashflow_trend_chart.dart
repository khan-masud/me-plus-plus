import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../data/money_provider.dart';
import '../../../../core/l10n/tr.dart';

class CashflowTrendChart extends ConsumerWidget {
  const CashflowTrendChart({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cashflowAsync = ref.watch(cashflow6MonthsProvider);
    final burnRateAsync = ref.watch(dailyBurnRateProvider);

    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHead(
            tr('6-Month Cashflow'),
            trailing: Text(
              tr('{0} spent a day', [formatMoney(burnRateAsync.valueOrNull ?? 0)]),
              style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: context.me.mute),
            ),
          ),
          // Legend
          Row(
            children: [
              _LegendItem(color: context.me.accent, label: tr('Income')),
              const SizedBox(width: 14),
              _LegendItem(color: context.me.bar, label: tr('Expense')),
            ],
          ),

          const SizedBox(height: 20),

          // Bar Chart
          cashflowAsync.when(
            data: (data) {
              if (data.isEmpty) {
                return SizedBox(height: 150, child: Center(child: Text(tr('No historical data'))));
              }

              double maxY = 0;
              for (final d in data) {
                if (d.income > maxY) maxY = d.income;
                if (d.expense > maxY) maxY = d.expense;
              }
              if (maxY == 0) maxY = 1000;
              maxY = maxY * 1.2;

              return SizedBox(
                height: 160,
                child: BarChart(
                  BarChartData(
                    alignment: BarChartAlignment.spaceAround,
                    maxY: maxY,
                    barTouchData: BarTouchData(
                      touchTooltipData: BarTouchTooltipData(
                          getTooltipColor: (_) => context.me.ink,
                        getTooltipItem: (group, groupIndex, rod, rodIndex) {
                          final isIncome = rodIndex == 0;
                          final label = isIncome ? tr('Income') : tr('Expense');
                          return BarTooltipItem(
                            '$label\n${formatMoney(rod.toY)}',
                            TextStyle(color: context.me.bg, fontWeight: FontWeight.bold, fontSize: 12),
                          );
                        },
                      ),
                    ),
                    titlesData: FlTitlesData(
                      show: true,
                      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          getTitlesWidget: (value, meta) {
                            final idx = value.toInt();
                            if (idx >= 0 && idx < data.length) {
                              try {
                                final parts = data[idx].month.split('-');
                                final dt = DateTime(int.parse(parts[0]), int.parse(parts[1]));
                                return Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    DateFormat('MMM').format(dt),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                );
                              } catch (_) {}
                            }
                            return const SizedBox.shrink();
                          },
                        ),
                      ),
                    ),
                    borderData: FlBorderData(show: false),
                    gridData: const FlGridData(show: false),
                    barGroups:
                        data.asMap().entries.map((e) {
                          final i = e.key;
                          final d = e.value;
                          return BarChartGroupData(
                            x: i,
                            barsSpace: 4,
                            barRods: [
                              BarChartRodData(
                                toY: d.income,
                                color: context.me.accent,
                                width: 10,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                              ),
                              BarChartRodData(
                                toY: d.expense,
                                color: context.me.bar,
                                width: 10,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                              ),
                            ],
                          );
                        }).toList(),
                  ),
                ),
              );
            },
            loading: () => const SizedBox(height: 150, child: Center(child: CircularProgressIndicator())),
            error: (e, _) => SizedBox(height: 100, child: Center(child: Text(tr('Could not load cashflow: {0}', [e])))),
          ),
        ],
      );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendItem({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(
          label,
          style: AppTypography.labelSmall.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
