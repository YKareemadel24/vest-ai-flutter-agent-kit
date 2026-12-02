import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets.dart';
import '../../../data/demo.dart';
import '../../../data/wardrobe_providers.dart';

/// A partial outfit must never appear as an available suggestion.
extension OutfitWardrobe on Outfit {
  List<ClothingItem> availablePieces(List<ClothingItem> wardrobe) {
    final items = <ClothingItem>[];
    for (final piece in pieces) {
      final item = wardrobe
          .where((item) => item.id == piece.itemId)
          .firstOrNull;
      if (item == null) return const [];
      items.add(item);
    }
    return items;
  }
}

class OutfitPreview extends StatelessWidget {
  const OutfitPreview({super.key, required this.items});

  final List<ClothingItem> items;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final item in items)
        Expanded(
          flex: item.category.toLowerCase() == 'footwear' ? 2 : 4,
          child: GarmentImage(item: item),
        ),
    ],
  );
}

class OutfitDetailsScreen extends ConsumerWidget {
  const OutfitDetailsScreen({super.key, required this.id});

  final String id;

  Future<void> _delete(BuildContext context, WidgetRef ref, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Delete $name?'),
        content: const Text(
          'The outfit will also be removed from every scheduled date.',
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
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(localRepositoryProvider).requireValue.deleteOutfit(id);
      if (context.mounted) {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/calendar');
        }
      }
    } catch (error) {
      if (context.mounted) showSaveError(context, error);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outfit = ref.watch(outfitRepositoryProvider).byId(id);
    final items =
        outfit?.availablePieces(ref.watch(wardrobeProvider)) ??
        <ClothingItem>[];
    return Scaffold(
      appBar: AppBar(title: const Text('Outfit Details')),
      body: SafeArea(
        child: outfit == null || items.isEmpty
            ? const EmptyState(
                title: 'Outfit unavailable',
                message: 'This outfit needs pieces that are missing from the wardrobe.',
              )
            : ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Text(
                    outfit.name,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'From your wardrobe',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  for (final item in items)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: SizedBox(
                        width: 48,
                        height: 52,
                        child: GarmentImage(item: item),
                      ),
                      title: Text(item.name),
                      subtitle: Text(item.category),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/wardrobe/${item.id}'),
                    ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () => context.push('/outfits/$id/edit'),
                    child: const Text('Edit outfit'),
                  ),
                  TextButton(
                    onPressed: () => _delete(context, ref, outfit.name),
                    child: const Text('Delete outfit'),
                  ),
                ],
              ),
      ),
    );
  }
}
