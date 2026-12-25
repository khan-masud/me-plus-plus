import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/add/add_sheet.dart';
import '../../features/dashboard/presentation/screens/dashboard_screen.dart';
import '../../features/more/presentation/screens/more_screen.dart';
import '../../features/money/presentation/screens/money_screen.dart';
import '../../features/todo/presentation/screens/todo_screen.dart';
import '../../features/todo/data/todo_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../l10n/tr.dart';

/// The tabs of the app, in order.
abstract final class ShellTab {
  static const today = 0, tasks = 1, money = 2, more = 3;
}

/// The visible tab.
final shellTabProvider = StateProvider<int>((ref) => ShellTab.today);

class MainShell extends ConsumerWidget {
  const MainShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    final current = ref.watch(shellTabProvider);
    final late = ref.watch(todoCountsProvider).valueOrNull?.overdue ?? 0;
    void open(int tab) => ref.read(shellTabProvider.notifier).state = tab;

    return PopScope(
      // Back goes to Today first, then leaves the app.
      canPop: current == ShellTab.today,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) open(ShellTab.today);
      },
      child: Scaffold(
        body: IndexedStack(
          index: current,
          children: const [DashboardScreen(), TodoScreen(), MoneyScreen(), MoreScreen()],
        ),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(color: me.bg, border: Border(top: BorderSide(color: me.line))),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                children: [
                  _NavItem(
                    icon: Icons.calendar_today_outlined,
                    activeIcon: Icons.calendar_today_rounded,
                    label: tr('Today'),
                    isActive: current == ShellTab.today,
                    onTap: () => open(ShellTab.today),
                  ),
                  _NavItem(
                    icon: Icons.check_circle_outline_rounded,
                    activeIcon: Icons.check_circle_rounded,
                    label: tr('Tasks'),
                    late: late,
                    isActive: current == ShellTab.tasks,
                    onTap: () => open(ShellTab.tasks),
                  ),
                  Expanded(
                    child: Center(
                      heightFactor: 1,
                      child: IconButton(
                        icon: const Icon(Icons.add_rounded, size: 28),
                        tooltip: tr('Add'),
                        style: IconButton.styleFrom(
                          backgroundColor: me.ink,
                          foregroundColor: me.bg,
                          fixedSize: const Size.square(52),
                        ),
                        onPressed: () => showAddSheet(
                          context,
                          kind: current == ShellTab.money ? AddKind.expense : AddKind.task,
                        ),
                      ),
                    ),
                  ),
                  _NavItem(
                    icon: Icons.account_balance_wallet_outlined,
                    activeIcon: Icons.account_balance_wallet_rounded,
                    label: tr('Money'),
                    isActive: current == ShellTab.money,
                    onTap: () => open(ShellTab.money),
                  ),
                  _NavItem(
                    icon: Icons.menu_rounded,
                    activeIcon: Icons.menu_rounded,
                    label: tr('More'),
                    isActive: current == ShellTab.more,
                    onTap: () => open(ShellTab.more),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.isActive,
    required this.onTap,
    this.late = 0,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  /// Shown as a red dot.
  final int late;

  @override
  Widget build(BuildContext context) {
    final color = isActive ? context.me.accent : context.me.mute;
    return Expanded(
      child: Semantics(
        button: true,
        selected: isActive,
        label: late > 0 ? tr('{0}, {1} late', [label, late]) : label,
        excludeSemantics: true,
        onTap: onTap,
        child: InkResponse(
          onTap: onTap,
          radius: 40,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Badge(
                  isLabelVisible: late > 0,
                  smallSize: 8,
                  backgroundColor: context.me.bad,
                  child: Icon(isActive ? activeIcon : icon, size: 24, color: color),
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.labelSmall.copyWith(
                    color: color,
                    fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
