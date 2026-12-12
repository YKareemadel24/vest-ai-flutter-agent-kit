import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local_wardrobe.dart';
import '../data/wardrobe_providers.dart';

import '../features/wardrobe/domain/wardrobe.dart';
import 'theme.dart';

class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.iconColor,
    this.backgroundColor,
    this.size = 44,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? iconColor;
  final Color? backgroundColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.vestColors;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: InkResponse(
          onTap: onPressed,
          radius: 24,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: backgroundColor ?? colors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.borderSoft),
                  boxShadow: [
                    BoxShadow(
                      color: colors.inkWarm.withValues(alpha: 0.05),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(
                  icon,
                  size: 20,
                  color: onPressed == null
                      ? colors.textSecondary.withValues(alpha: 0.4)
                      : (iconColor ?? colors.inkWarm),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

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
              color: Colors.white,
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
    final colors = context.vestColors;
    final foreground = selected ? Colors.white : colors.inkWarm;
    final dayLabelColor = selected
        ? Colors.white.withValues(alpha: 0.9)
        : colors.textSecondary;
    final label = MaterialLocalizations.of(context).formatFullDate(date);
    return Semantics(
      button: true,
      selected: selected,
      label: '$label, ${planned ? 'outfit planned' : 'no outfit planned'}',
      child: Material(
        color: selected ? colors.primary : colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: selected ? colors.primary : colors.borderSoft,
          ),
        ),
        elevation: selected ? 2 : 0,
        shadowColor: colors.primary.withValues(alpha: 0.25),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: ExcludeSemantics(
            child: Container(
              alignment: Alignment.center,
              constraints: const BoxConstraints(minWidth: 56, minHeight: 74),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    weekdays[date.weekday - 1],
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: dayLabelColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${date.day}',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: foreground,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: planned
                          ? (selected ? Colors.white : colors.primary)
                          : Colors.transparent,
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
  const ClothingTile({
    super.key,
    required this.item,
    required this.onTap,
    this.monthlyWears,
  });
  final ClothingItem item;
  final VoidCallback onTap;
  final int? monthlyWears;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = context.vestColors;
    final countLabel = monthlyWears != null
        ? '$monthlyWears this month'
        : '${item.wearCount} ${item.wearCount == 1 ? 'wear' : 'wears'}';
    return Semantics(
      button: true,
      label: '${item.name}. ${item.description} $countLabel.',
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: colors.borderSoft),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          countLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(fontSize: 11),
                        ),
                      ),
                      const SizedBox(width: 6),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(
                            int.parse(
                              item.primaryColorHex.replaceFirst('#', 'ff'),
                              radix: 16,
                            ),
                          ),
                          border: Border.all(color: colors.borderSoft),
                        ),
                        child: const SizedBox.square(dimension: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Expanded(child: GarmentImage(item: item, thumbnail: true)),
                  const SizedBox(height: 8),
                  Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: colors.inkWarm,
                    ),
                  ),
                  if (item.description.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      item.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: text.bodySmall?.copyWith(fontSize: 11),
                    ),
                  ],
                ],
              ),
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
