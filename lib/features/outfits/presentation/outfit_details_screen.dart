import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/demo.dart';
import '../../../data/wardrobe_providers.dart';
import '../../weather/style_preferences.dart';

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
  Widget build(BuildContext context) {
    final accessories = items
        .where((i) => i.category == 'Accessories')
        .toList();
    final mainItems = items.where((i) => i.category != 'Accessories').toList();
    final stackItems = mainItems.isEmpty ? items : mainItems;

    return LayoutBuilder(
      builder: (context, constraints) {
        final showSideAccessory =
            accessories.isNotEmpty && constraints.maxWidth >= 96;
        final stack = Column(
          children: [
            for (final item in stackItems)
              Expanded(
                flex: item.category == 'Footwear'
                    ? 2
                    : item.category == 'Headwear'
                    ? 2
                    : 4,
                child: GarmentImage(item: item),
              ),
          ],
        );
        if (!showSideAccessory) {
          return Column(
            children: [
              for (final item in items)
                Expanded(
                  flex: item.category == 'Footwear' ? 2 : 4,
                  child: GarmentImage(item: item),
                ),
            ],
          );
        }
        return Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: stack,
            ),
            Positioned.directional(
              textDirection: Directionality.of(context),
              end: 4,
              top: constraints.maxHeight * 0.34,
              bottom: constraints.maxHeight * 0.24,
              width: (constraints.maxWidth * 0.26).clamp(36.0, 74.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final accessory in accessories)
                    Expanded(child: GarmentImage(item: accessory)),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class OutfitDetailsScreen extends ConsumerStatefulWidget {
  const OutfitDetailsScreen({super.key, required this.id, this.date});

  final String id;
  final DateTime? date;

  @override
  ConsumerState<OutfitDetailsScreen> createState() =>
      _OutfitDetailsScreenState();
}

class _OutfitDetailsScreenState extends ConsumerState<OutfitDetailsScreen> {
  bool _busy = false;

  Future<void> _delete(String name) async {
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
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(localRepositoryProvider)
          .requireValue
          .deleteOutfit(widget.id);
      if (mounted) {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/calendar');
        }
      }
    } catch (error) {
      if (mounted) showSaveError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleFavorite() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(localRepositoryProvider)
          .requireValue
          .toggleFavoriteOutfit(widget.id);
    } catch (error) {
      if (mounted) showSaveError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _wearToday(DateTime today) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(localRepositoryProvider)
          .requireValue
          .wearOutfit(widget.id, today);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Outfit scheduled and pieces marked worn today.'),
          ),
        );
      }
    } catch (error) {
      if (mounted) showSaveError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _formatDateHeader(DateTime date) {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${weekdays[date.weekday - 1]}, ${months[date.month - 1]} ${date.day}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vestColors;
    final text = Theme.of(context).textTheme;
    final snapshot = ref.watch(wardrobeSnapshotProvider).value;
    final outfit =
        snapshot?.byId(widget.id) ??
        ref.watch(outfitRepositoryProvider).byId(widget.id);
    final items =
        outfit?.availablePieces(ref.watch(wardrobeProvider)) ??
        <ClothingItem>[];
    final today = ref.watch(wardrobeTodayProvider);
    final targetDate = widget.date ?? today;
    final isPlanned =
        outfit != null &&
        (snapshot?.isScheduledOn(targetDate, outfit.id) ?? false);
    final headerTitle = widget.date != null
        ? _formatDateHeader(widget.date!)
        : 'Outfit Details';
    final headerSubtitle = outfit == null
        ? ''
        : outfit.source == 'ai'
        ? 'AI suggested'
        : widget.date != null
        ? 'Created manually'
        : outfit.style;

    return Scaffold(
      backgroundColor: colors.background,
      bottomNavigationBar: outfit == null || items.isEmpty
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 12),
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 540),
                    child: Row(
                      children: [
                        Expanded(
                          child: Material(
                            color: colors.surface,
                            shape: StadiumBorder(
                              side: BorderSide(color: colors.borderSoft),
                            ),
                            elevation: 2,
                            shadowColor: colors.inkWarm.withValues(alpha: 0.08),
                            child: InkWell(
                              customBorder: const StadiumBorder(),
                              onTap: _busy ? null : () => _wearToday(today),
                              child: SizedBox(
                                height: 52,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.event_available_outlined,
                                      size: 20,
                                      color: colors.inkWarm,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Wear Today',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: colors.inkWarm,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        CircleIconButton(
                          icon: Icons.edit_outlined,
                          tooltip: 'Edit outfit',
                          size: 48,
                          onPressed: _busy
                              ? null
                              : () =>
                                    context.push('/outfits/${widget.id}/edit'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
      body: SafeArea(
        child: outfit == null || items.isEmpty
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
                              : context.go('/home'),
                        ),
                        Expanded(
                          child: Text(
                            'Outfit Details',
                            textAlign: TextAlign.center,
                            style: text.titleLarge,
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                  ),
                  const Expanded(
                    child: EmptyState(
                      title: 'Outfit unavailable',
                      message: 'This outfit needs pieces that are missing from the wardrobe.',
                    ),
                  ),
                ],
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 580),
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
                                  : context.go('/home'),
                            ),
                            Expanded(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    headerTitle,
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    headerSubtitle,
                                    textAlign: TextAlign.center,
                                    style: text.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            CircleIconButton(
                              icon: outfit.isFavorite
                                  ? Icons.favorite
                                  : Icons.favorite_border,
                              iconColor: outfit.isFavorite
                                  ? colors.favoriteRed
                                  : colors.inkWarm,
                              tooltip: outfit.isFavorite
                                  ? 'Remove from favorites'
                                  : 'Favorite outfit',
                              onPressed: _busy ? null : _toggleFavorite,
                            ),
                            CircleIconButton(
                              icon: Icons.delete_outline,
                              iconColor: colors.favoriteRed,
                              tooltip: 'Delete outfit',
                              onPressed: _busy
                                  ? null
                                  : () => _delete(outfit.name),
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
                            24,
                          ),
                          children: [
                            Container(
                              height: 270,
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: colors.stageYellow,
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(color: colors.borderSoft),
                              ),
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: OutfitPreview(items: items),
                                  ),
                                  if (isPlanned)
                                    Positioned.directional(
                                      textDirection: Directionality.of(context),
                                      top: 0,
                                      start: 0,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: colors.surface,
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                          border: Border.all(
                                            color: colors.borderSoft,
                                          ),
                                        ),
                                        child: Text(
                                          'Planned',
                                          style: text.labelMedium?.copyWith(
                                            color: colors.inkWarm,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(outfit.name, style: text.headlineSmall),
                            const SizedBox(height: 12),
                            Text('All Pieces', style: text.titleMedium),
                            const SizedBox(height: 10),
                            for (final item in items) ...[
                              Card(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(20),
                                  onTap: () =>
                                      context.push('/wardrobe/${item.id}'),
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 56,
                                          height: 56,
                                          padding: const EdgeInsets.all(6),
                                          decoration: BoxDecoration(
                                            color: colors.surfaceSoft,
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                            border: Border.all(
                                              color: colors.borderSoft,
                                            ),
                                          ),
                                          child: GarmentImage(
                                            item: item,
                                            thumbnail: true,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                item.name,
                                                style: text.titleMedium
                                                    ?.copyWith(fontSize: 15),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                item.description.isNotEmpty
                                                    ? item.description
                                                    : item.garmentType ??
                                                          item.category,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: text.bodySmall,
                                              ),
                                            ],
                                          ),
                                        ),
                                        Icon(
                                          Icons.chevron_right,
                                          color: colors.textSecondary,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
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
