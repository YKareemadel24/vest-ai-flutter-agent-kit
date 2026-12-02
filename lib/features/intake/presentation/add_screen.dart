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
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/home'),
        ),
        title: const Text('Add Clothing Item'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsetsDirectional.fromSTEB(24, 16, 24, 16),
                  sliver: SliverFillRemaining(
                    hasScrollBody: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                maxWidth: 264,
                                minHeight: 264,
                              ),
                              child: CustomPaint(
                                painter: const _DashedFrame(),
                                child: const Padding(
                                  padding: EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.camera_alt_outlined,
                                        color: AppColors.primary,
                                        size: 44,
                                      ),
                                      SizedBox(height: 16),
                                      Text(
                                        'Frame the clothing piece clearly with good lighting.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: AppColors.textSecondary,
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
                        const SizedBox(height: 8),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                          ),
                          icon: const Icon(Icons.photo_outlined),
                          label: const Text('Choose from Photos'),
                          onPressed: _picking
                              ? null
                              : () => _pick(camera: false),
                        ),
                        TextButton(
                          onPressed: _picking
                              ? null
                              : () => context.push('/add/review?source=sample'),
                          child: const Text('Use sample photo'),
                        ),
                      ],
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

class _DashedFrame extends CustomPainter {
  const _DashedFrame();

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
      ..color = AppColors.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final metric = border.computeMetrics().first;
    for (double offset = 0; offset < metric.length; offset += 12) {
      canvas.drawPath(metric.extractPath(offset, offset + 5), paint);
    }
  }

  @override
  bool shouldRepaint(_DashedFrame oldDelegate) => false;
}
