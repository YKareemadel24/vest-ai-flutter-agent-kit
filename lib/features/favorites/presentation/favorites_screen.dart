import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/wardrobe_providers.dart';
import '../../outfits/presentation/outfit_details_screen.dart';

class FavoritesScreen extends ConsumerWidget {
  const FavoritesScreen({super.key});

  Future<void> _toggleFavorite(
    BuildContext context,
    WidgetRef ref,
    String outfitId,
  ) async {
    try {
      await ref
          .read(localRepositoryProvider)
          .requireValue
          .toggleFavoriteOutfit(outfitId);
    } catch (error) {
      if (context.mounted) showSaveError(context, error);
    }
  }

  Future<void> _buildFavorite(BuildContext context, WidgetRef ref) async {
    final id = await context.push<String>('/outfits/build');
    if (!context.mounted || id == null) return;
    try {
      final snapshot = ref.read(wardrobeSnapshotProvider).value;
      final created = snapshot?.byId(id);
      if (created != null && !created.isFavorite) {
        await ref
            .read(localRepositoryProvider)
            .requireValue
            .toggleFavoriteOutfit(id);
      }
      if (context.mounted) context.push('/outfits/$id');
    } catch (error) {
      if (context.mounted) showSaveError(context, error);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vestColors;
    final text = Theme.of(context).textTheme;
    final wardrobe = ref.watch(wardrobeProvider);
    final snapshot = ref.watch(wardrobeSnapshotProvider).requireValue;
    final favorites = snapshot.favoriteOutfits
        .where((outfit) => outfit.availablePieces(wardrobe).isNotEmpty)
        .toList();
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 12),
                  child: Row(
                    children: [
                      CircleIconButton(
                        icon: Icons.arrow_back,
                        tooltip: 'Back',
                        onPressed: () => context.canPop()
                            ? context.pop()
                            : context.go('/home'),
                      ),
                      Expanded(
                        child: Text(
                          'Favorites',
                          textAlign: TextAlign.center,
                          style: text.titleLarge,
                        ),
                      ),
                      CircleIconButton(
                        icon: Icons.add,
                        tooltip: 'Build outfit',
                        onPressed: () => _buildFavorite(context, ref),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: favorites.isEmpty
                      ? EmptyState(
                          title: 'No favorite outfits yet',
                          message: 'Tap the heart on any outfit to save your favorite combinations here.',
                          actionLabel: 'Build an outfit',
                          onAction: () => _buildFavorite(context, ref),
                        )
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            final columns =
                                (constraints.maxWidth ~/ (170 * scale)).clamp(
                                  scale > 1.4 ? 1 : 2,
                                  4,
                                );
                            return GridView.builder(
                              padding: const EdgeInsetsDirectional.fromSTEB(
                                16,
                                4,
                                16,
                                24,
                              ),
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: columns,
                                    mainAxisExtent: 230 + 36 * scale,
                                    mainAxisSpacing: 14,
                                    crossAxisSpacing: 14,
                                  ),
                              itemCount: favorites.length,
                              itemBuilder: (context, index) {
                                final outfit = favorites[index];
                                final pieces = outfit.availablePieces(wardrobe);
                                return Semantics(
                                  button: true,
                                  label:
                                      '${outfit.name}, ${pieces.length} pieces',
                                  child: Material(
                                    color: colors.surface,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(22),
                                      side: BorderSide(
                                        color: colors.borderSoft,
                                      ),
                                    ),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(22),
                                      onTap: () =>
                                          context.push('/outfits/${outfit.id}'),
                                      child: Padding(
                                        padding: const EdgeInsets.all(12),
                                        child: Column(
                                          children: [
                                            Row(
                                              children: [
                                                IconButton(
                                                  tooltip:
                                                      'Remove from favorites',
                                                  onPressed: () =>
                                                      _toggleFavorite(
                                                        context,
                                                        ref,
                                                        outfit.id,
                                                      ),
                                                  icon: Icon(
                                                    Icons.favorite,
                                                    color: colors.favoriteRed,
                                                    size: 20,
                                                  ),
                                                ),
                                                Expanded(
                                                  child: Text(
                                                    '${pieces.length} ${pieces.length == 1 ? 'piece' : 'pieces'}',
                                                    textAlign: TextAlign.end,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: text.bodySmall,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            Expanded(
                                              child: OutfitPreview(
                                                items: pieces,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            );
                          },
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
