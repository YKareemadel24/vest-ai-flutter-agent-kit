import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
    final item = ref
        .watch(wardrobeProvider)
        .where((item) => item.id == widget.id)
        .firstOrNull;
    final dates =
        ref.watch(wardrobeSnapshotProvider).value?.wornDates(widget.id) ?? [];
    final today = ref.watch(wardrobeTodayProvider);
    final wornToday = dates.contains(localDay(today));
    return Scaffold(
      appBar: AppBar(title: const Text('Clothing Details'), centerTitle: true),
      body: SafeArea(
        child: item == null
            ? EmptyState(
                title: 'Item unavailable',
                message: 'This item is no longer in your wardrobe.',
                actionLabel: 'View wardrobe',
                onAction: () => context.go('/wardrobe'),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 540),
                  child: ListView(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      24,
                      16,
                      24,
                      24,
                    ),
                    children: [
                      SizedBox(height: 260, child: GarmentImage(item: item)),
                      const SizedBox(height: 24),
                      Text(
                        item.name,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(item.description),
                      const SizedBox(height: 16),
                      PrimaryButton(
                        label: 'Edit item',
                        onPressed: _busy
                            ? null
                            : () => context.push('/wardrobe/${item.id}/edit'),
                      ),
                      const Divider(height: 32),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Category'),
                        subtitle: Text(item.category),
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Primary color'),
                        subtitle: Text(item.primaryColorHex),
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Times worn'),
                        subtitle: Text('${item.wearCount}'),
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Cost per wear'),
                        subtitle: Text(
                          item.purchasePrice == null
                              ? 'Add a purchase price in Edit item.'
                              : item.purchasePrice!.perWear(item.wearCount) ??
                                    'Available after the first recorded wear.',
                        ),
                      ),
                      if (item.tags.isNotEmpty)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Tags'),
                          subtitle: Text(item.tags.join(' · ')),
                        ),
                      const Divider(height: 24),
                      Text(
                        'Wear history',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      TextButton(
                        onPressed: _busy || wornToday
                            ? null
                            : () => _change(
                                (repository) => repository.wear(
                                  item.id,
                                  ref.read(wardrobeTodayProvider),
                                ),
                              ),
                        child: Text(
                          wornToday ? 'Worn today' : 'Mark worn today',
                        ),
                      ),
                      if (dates.isEmpty) const Text('No wears recorded yet.'),
                      for (final day in dates)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            MaterialLocalizations.of(context)
                                .formatFullDate(DateTime.parse(day)),
                          ),
                        ),
                      const Divider(height: 32),
                      TextButton(
                        onPressed: _busy ? null : () => _delete(item.name),
                        child: const Text('Delete item'),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
