import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    final colors = context.vestColors;
    return Scaffold(
      backgroundColor: colors.background,
      body: shell,
      bottomNavigationBar: VestBottomBar(
        selectedIndex: shell.currentIndex,
        onSelect: (index) {
          if (index == 3) {
            context.push('/add');
          } else {
            shell.goBranch(index);
          }
        },
      ),
    );
  }
}

class VestBottomBar extends StatelessWidget {
  const VestBottomBar({
    super.key,
    required this.selectedIndex,
    required this.onSelect,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  static const _tabs = [
    (
      index: 0,
      label: 'Home',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    (
      index: 1,
      label: 'Calendar',
      icon: Icons.calendar_today_outlined,
      activeIcon: Icons.calendar_month_rounded,
    ),
    (
      index: 2,
      label: 'Wardrobe',
      icon: Icons.checkroom_outlined,
      activeIcon: Icons.checkroom_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.vestColors;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 12),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 60,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(32),
                      border: Border.all(color: colors.borderSoft),
                      boxShadow: [
                        BoxShadow(
                          color: colors.inkWarm.withValues(alpha: 0.06),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        for (final tab in _tabs)
                          Expanded(
                            child: _NavPillItem(
                              label: tab.label,
                              icon: selectedIndex == tab.index
                                  ? tab.activeIcon
                                  : tab.icon,
                              selected: selectedIndex == tab.index,
                              onTap: () => onSelect(tab.index),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Semantics(
                  button: true,
                  label: 'Add',
                  child: Tooltip(
                    message: 'Add',
                    child: Material(
                      color: colors.surface,
                      shape: CircleBorder(
                        side: BorderSide(color: colors.borderSoft),
                      ),
                      elevation: 2,
                      shadowColor: colors.inkWarm.withValues(alpha: 0.10),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => onSelect(3),
                        child: SizedBox(
                          width: 58,
                          height: 58,
                          child: Icon(
                            Icons.camera_alt_outlined,
                            color: colors.inkWarm,
                            size: 24,
                          ),
                        ),
                      ),
                    ),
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

class _NavPillItem extends StatelessWidget {
  const _NavPillItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.vestColors;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Tooltip(
        message: label,
        child: Material(
          color: selected ? colors.primarySoft : Colors.transparent,
          borderRadius: BorderRadius.circular(24),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: onTap,
            child: SizedBox(
              height: 48,
              child: Center(
                child: Icon(
                  icon,
                  color: selected ? colors.primary : colors.textSecondary,
                  size: 24,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
