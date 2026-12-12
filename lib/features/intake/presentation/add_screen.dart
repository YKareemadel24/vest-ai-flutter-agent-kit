import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../data/clothing_photos.dart';

class AddScreen extends ConsumerStatefulWidget {
  const AddScreen({super.key, this.recoveryFailed = false});
  final bool recoveryFailed;

  @override
  ConsumerState<AddScreen> createState() => _AddScreenState();
}

class _AddScreenState extends ConsumerState<AddScreen> {
  bool _picking = false;

  Future<void> _pick({required bool camera}) async {
    setState(() => _picking = true);
    try {
      final photo = await ref.read(clothingPhotosProvider).pick(camera: camera);
      if (photo != null && mounted) context.push('/add/review', extra: photo);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              camera
                  ? 'Camera unavailable. Check permission or choose from photos.'
                  : 'This photo could not be opened. Try a different image.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vestColors;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
                  child: Row(
                    children: [
                      const SizedBox(width: 48),
                      Expanded(
                        child: Text(
                          'Add Clothing Item',
                          textAlign: TextAlign.center,
                          style: text.titleLarge,
                        ),
                      ),
                      CircleIconButton(
                        icon: Icons.close,
                        tooltip: 'Back',
                        onPressed: () => context.canPop()
                            ? context.pop()
                            : context.go('/home'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: CustomScrollView(
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          24,
                          12,
                          24,
                          20,
                        ),
                        sliver: SliverFillRemaining(
                          hasScrollBody: false,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: Center(
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 300,
                                      minHeight: 280,
                                    ),
                                    child: CustomPaint(
                                      painter: _DashedFrame(colors.primary),
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: colors.surfaceSoft,
                                          borderRadius: BorderRadius.circular(
                                            24,
                                          ),
                                        ),
                                        padding: const EdgeInsets.all(24),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.camera_alt_outlined,
                                              color: colors.primary,
                                              size: 46,
                                            ),
                                            const SizedBox(height: 16),
                                            Text(
                                              'Frame the clothing piece clearly with good lighting, laid flat on a bed, floor, or plain surface for best quality.',
                                              textAlign: TextAlign.center,
                                              style: text.bodyMedium?.copyWith(
                                                color: colors.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 24),
                              if (widget.recoveryFailed)
                                const Padding(
                                  padding: EdgeInsets.only(bottom: 8),
                                  child: Text(
                                    'The previous photo could not be recovered. Choose it again.',
                                  ),
                                ),
                              PrimaryButton(
                                label: 'Take Photo',
                                icon: Icons.camera_alt_outlined,
                                onPressed: _picking
                                    ? null
                                    : () => _pick(camera: true),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: colors.surface,
                                  minimumSize: const Size(48, 52),
                                ),
                                icon: const Icon(Icons.photo_outlined),
                                label: const Text('Choose from Photos'),
                                onPressed: _picking
                                    ? null
                                    : () => _pick(camera: false),
                              ),
                              const SizedBox(height: 4),
                              TextButton(
                                onPressed: _picking
                                    ? null
                                    : () => context.push(
                                        '/add/review?source=sample',
                                      ),
                                child: const Text('Use sample photo'),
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

class _DashedFrame extends CustomPainter {
  const _DashedFrame(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final border = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          const Radius.circular(24),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final metric = border.computeMetrics().first;
    for (double offset = 0; offset < metric.length; offset += 12) {
      canvas.drawPath(metric.extractPath(offset, offset + 5), paint);
    }
  }

  @override
  bool shouldRepaint(_DashedFrame oldDelegate) => oldDelegate.color != color;
}
