import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/local_wardrobe.dart';
import '../../../data/wardrobe_providers.dart';
import '../../weather/style_preferences.dart';

class ClothingDetailsScreen extends ConsumerStatefulWidget {
  const ClothingDetailsScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<ClothingDetailsScreen> createState() => _ClothingDetailsState();
}

class _ClothingDetailsState extends ConsumerState<ClothingDetailsScreen> {
  bool _busy = false;

  Future<void> _change(
    Future<WardrobeSnapshot> Function(WardrobeStorage) action, {
    bool leave = false,
  }) async {
    setState(() => _busy = true);
    try {
      await action(ref.read(localRepositoryProvider).requireValue);
      if (mounted && leave) context.go('/wardrobe');
    } catch (error) {
      if (mounted) showSaveError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(String name) async {
    setState(() => _busy = true);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Delete $name?'),
        content: const Text(
          'This removes the garment, its wear history, and any outfits and plans that use it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (confirmed == true) {
      await _change(
        (repository) => repository.deleteGarment(widget.id),
        leave: true,
      );
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vestColors;
    final text = Theme.of(context).textTheme;
    final item = ref
        .watch(wardrobeProvider)
        .where((item) => item.id == widget.id)
        .firstOrNull;
    final snapshot = ref.watch(wardrobeSnapshotProvider).value;
    final dates = snapshot?.wornDates(widget.id) ?? [];
    final today = ref.watch(wardrobeTodayProvider);
    final wornToday = dates.contains(localDay(today));
    final monthlyWears = snapshot?.monthlyWearCount(widget.id, today) ?? 0;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: item == null
            ? Column(
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
                    child: Row(
                      children: [
                        CircleIconButton(
                          icon: Icons.close,
                          tooltip: 'Close',
                          onPressed: () => context.canPop()
                              ? context.pop()
                              : context.go('/wardrobe'),
                        ),
                        Expanded(
                          child: Text(
                            'Item Details',
                            textAlign: TextAlign.center,
                            style: text.titleLarge,
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                  ),
                  Expanded(
                    child: EmptyState(
                      title: 'Item unavailable',
                      message: 'This item is no longer in your wardrobe.',
                      actionLabel: 'View wardrobe',
                      onAction: () => context.go('/wardrobe'),
                    ),
                  ),
                ],
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          12,
                          8,
                          12,
                          8,
                        ),
                        child: Row(
                          children: [
                            CircleIconButton(
                              icon: Icons.close,
                              tooltip: 'Back',
                              onPressed: () => context.canPop()
                                  ? context.pop()
                                  : context.go('/wardrobe'),
                            ),
                            Expanded(
                              child: Text(
                                'Item Details',
                                textAlign: TextAlign.center,
                                style: text.titleLarge,
                              ),
                            ),
                            CircleIconButton(
                              icon: Icons.edit_outlined,
                              tooltip: 'Edit item',
                              onPressed: _busy
                                  ? null
                                  : () => context.push(
                                      '/wardrobe/${item.id}/edit',
                                    ),
                            ),
                            CircleIconButton(
                              icon: Icons.delete_outline,
                              iconColor: colors.favoriteRed,
                              tooltip: 'Delete item',
                              onPressed: _busy
                                  ? null
                                  : () => _delete(item.name),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            18,
                            8,
                            18,
                            28,
                          ),
                          children: [
                            Container(
                              height: 240,
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: colors.surface,
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(color: colors.borderSoft),
                              ),
                              child: GarmentImage(item: item),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              item.name,
                              textAlign: TextAlign.center,
                              style: text.headlineSmall,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              item.wearCount == 0
                                  ? 'Never worn yet · $monthlyWears this month'
                                  : 'Worn ${item.wearCount} ${item.wearCount == 1 ? 'time' : 'times'} · $monthlyWears this month',
                              textAlign: TextAlign.center,
                              style: text.bodySmall,
                            ),
                            const SizedBox(height: 12),
                            Center(
                              child: OutlinedButton.icon(
                                onPressed: _busy || wornToday
                                    ? null
                                    : () => _change(
                                        (repository) => repository.wear(
                                          item.id,
                                          ref.read(wardrobeTodayProvider),
                                        ),
                                      ),
                                icon: Icon(
                                  wornToday
                                      ? Icons.check_circle_outline
                                      : Icons.event_available_outlined,
                                  size: 18,
                                ),
                                label: Text(
                                  wornToday ? 'Worn today' : 'Mark worn today',
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: _MetaCard(
                                    label: 'Category',
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.garmentType ?? item.category,
                                          style: text.titleMedium?.copyWith(
                                            fontSize: 15,
                                          ),
                                        ),
                                        if (item.garmentType != null &&
                                            item.garmentType != item.category)
                                          Text(
                                            item.category,
                                            style: text.bodySmall,
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _MetaCard(
                                    label: 'Color',
                                    child: Row(
                                      children: [
                                        DecoratedBox(
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: Color(
                                              int.parse(
                                                item.primaryColorHex
                                                    .replaceFirst('#', 'ff'),
                                                radix: 16,
                                              ),
                                            ),
                                            border: Border.all(
                                              color: colors.borderSoft,
                                            ),
                                          ),
                                          child: const SizedBox.square(
                                            dimension: 16,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            item.primaryColorHex,
                                            overflow: TextOverflow.ellipsis,
                                            style: text.titleMedium?.copyWith(
                                              fontSize: 15,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: _MetaCard(
                                    label: 'Seasons',
                                    child: Text(
                                      item.seasons.isEmpty
                                          ? 'All seasons'
                                          : item.seasons.join(', '),
                                      style: text.titleMedium?.copyWith(
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _MetaCard(
                                    label: 'Style',
                                    child: Text(
                                      item.style,
                                      style: text.titleMedium?.copyWith(
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: _MetaCard(
                                    label: 'Pattern',
                                    child: Text(
                                      item.pattern,
                                      style: text.titleMedium?.copyWith(
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _MetaCard(
                                    label: 'Warmth Level',
                                    child: Semantics(
                                      label:
                                          'Warmth level ${item.warmthLevel} out of 5',
                                      child: Row(
                                        children: [
                                          for (
                                            var level = 1;
                                            level <= 5;
                                            level++
                                          )
                                            Padding(
                                              padding:
                                                  const EdgeInsetsDirectional.only(
                                                    end: 6,
                                                  ),
                                              child: Container(
                                                width: 10,
                                                height: 10,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color:
                                                      level <= item.warmthLevel
                                                      ? colors.primary
                                                      : colors.borderSoft,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.auto_awesome,
                                          size: 16,
                                          color: colors.primary,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Pairing Note',
                                          style: text.titleMedium?.copyWith(
                                            fontSize: 14,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      item.description.isNotEmpty
                                          ? item.description
                                          : 'Add a pairing note in Edit item.',
                                      style: text.bodyMedium,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Cost per wear',
                                      style: text.bodySmall,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      item.purchasePrice == null
                                          ? 'Add a purchase price in Edit item.'
                                          : item.purchasePrice!.perWear(
                                                  item.wearCount,
                                                ) ??
                                                'Available after the first recorded wear.',
                                      style: text.bodyMedium,
                                    ),
                                    if (item.tags.isNotEmpty) ...[
                                      const SizedBox(height: 12),
                                      Text('Tags', style: text.bodySmall),
                                      const SizedBox(height: 4),
                                      Text(
                                        item.tags.join(' · '),
                                        style: text.bodyMedium,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Wear history',
                                      style: text.titleMedium?.copyWith(
                                        fontSize: 15,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    if (dates.isEmpty)
                                      const Text('No wears recorded yet.')
                                    else
                                      for (final day in dates)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 3,
                                          ),
                                          child: Text(
                                            MaterialLocalizations.of(context)
                                                .formatFullDate(
                                                  DateTime.parse(day),
                                                ),
                                          ),
                                        ),
                                  ],
                                ),
                              ),
                            ),
                          ],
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

class _MetaCard extends StatelessWidget {
  const _MetaCard({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          child,
        ],
      ),
    ),
  );
}
