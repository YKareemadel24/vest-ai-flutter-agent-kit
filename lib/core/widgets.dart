import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local_wardrobe.dart';
import '../data/wardrobe_providers.dart';

import '../features/wardrobe/domain/wardrobe.dart';
import 'theme.dart';

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final Widget? leading = loading
        ? const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              semanticsLabel: 'Loading',
            ),
          )
        : icon == null
        ? null
        : Icon(icon);
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: loading ? null : onPressed,
        icon: leading,
        label: Text(label, textAlign: TextAlign.center),
      ),
    );
  }
}

class GarmentImage extends ConsumerWidget {
  const GarmentImage({super.key, required this.item, this.thumbnail = false});
  final ClothingItem item;
  final bool thumbnail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fallback = Icon(
      Icons.broken_image_outlined,
      semanticLabel: '${item.name} image unavailable',
    );
    if (item.hasPhoto) {
      return ref
          .watch(
            thumbnail
                ? garmentThumbnailProvider(item.id)
                : garmentPhotoProvider(item.id),
          )
          .when(
            loading: () => const SizedBox.shrink(),
            error: (_, _) => fallback,
            data: (photo) => photo == null
                ? fallback
                : Image.memory(
                    photo,
                    fit: BoxFit.contain,
                    semanticLabel: item.name,
                    errorBuilder: (_, _, _) => fallback,
                  ),
          );
    }
    return Image.asset(
      item.imagePath,
      fit: BoxFit.contain,
      semanticLabel: item.name,
      errorBuilder: (_, _, _) => Icon(
        Icons.broken_image_outlined,
        semanticLabel: '${item.name} image unavailable',
      ),
    );
  }
}

void showSaveError(BuildContext context, Object error) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        error is WardrobeProblem
            ? error.message
            : 'The change could not be saved. Try again.',
      ),
    ),
  );
}

class DatePill extends StatelessWidget {
  const DatePill({
    super.key,
    required this.date,
    required this.selected,
    required this.planned,
    required this.onTap,
  });
  final DateTime date;
  final bool selected, planned;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final foreground = selected ? AppColors.inkNeutral : AppColors.inkWarm;
    final label = MaterialLocalizations.of(context).formatFullDate(date);
    return Semantics(
      button: true,
      selected: selected,
      label: '$label, ${planned ? 'outfit planned' : 'no outfit planned'}',
      child: Material(
        color: selected ? AppColors.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: ExcludeSemantics(
            child: Container(
              alignment: Alignment.center,
              constraints: const BoxConstraints(minWidth: 52),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    weekdays[date.weekday - 1],
                    style: TextStyle(fontSize: 12, color: foreground),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${date.day}',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: foreground,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: planned ? foreground : Colors.transparent,
                    ),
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

class ClothingTile extends StatelessWidget {
  const ClothingTile({super.key, required this.item, required this.onTap});
  final ClothingItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: '${item.name}. ${item.description} ${item.wearCount} wears.',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: GarmentImage(item: item, thumbnail: true)),
                const SizedBox(height: 8),
                Text(
                  item.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.inkWarm,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  item.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${item.wearCount} ${item.wearCount == 1 ? 'wear' : 'wears'}',
                        style: text.bodySmall,
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(
                          int.parse(
                            item.primaryColorHex.replaceFirst('#', 'ff'),
                            radix: 16,
                          ),
                        ),
                        border: Border.all(color: AppColors.borderSoft),
                      ),
                      child: const SizedBox.square(dimension: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });
  final String title, message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    ),
  );
}
