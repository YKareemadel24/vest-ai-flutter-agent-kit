import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/demo.dart'
    show ClothingItem, Outfit, OutfitPiece, categoryBySlot;
import '../../../data/wardrobe_providers.dart';

class OutfitBuilderScreen extends ConsumerWidget {
  const OutfitBuilderScreen({super.key, this.id});
  final String? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vestColors;
    final text = Theme.of(context).textTheme;
    final outfit = id == null
        ? null
        : ref.watch(outfitRepositoryProvider).byId(id!);
    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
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
                          id == null ? 'Build Outfit' : 'Edit Outfit',
                          textAlign: TextAlign.center,
                          style: text.titleLarge,
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                ),
                Expanded(
                  child: id != null && outfit == null
                      ? const EmptyState(
                          title: 'Outfit unavailable',
                          message: 'This outfit was removed.',
                        )
                      : _Builder(outfit: outfit),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Builder extends ConsumerStatefulWidget {
  const _Builder({this.outfit});
  final Outfit? outfit;

  @override
  ConsumerState<_Builder> createState() => _BuilderState();
}

class _BuilderState extends ConsumerState<_Builder> {
  final _form = GlobalKey<FormState>();
  late final _id = widget.outfit?.id ?? const Uuid().v4();
  late final _name = TextEditingController(text: widget.outfit?.name);
  late final _pieces = {
    for (final piece in widget.outfit?.pieces ?? <OutfitPiece>[])
      piece.slot: piece.itemId,
  };
  late bool _dress = _pieces.containsKey('Dress');
  late String _style = widget.outfit?.style ?? 'casual';
  bool _busy = false;

  static const _styles = [
    'casual',
    'formal',
    'smart casual',
    'streetwear',
    'sporty',
  ];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save(List<String> slots) async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(localRepositoryProvider)
          .requireValue
          .saveOutfit(
            Outfit(
              _id,
              _name.text.trim(),
              List.unmodifiable([
                for (final slot in slots)
                  if (_pieces[slot] case final id?) OutfitPiece(slot, id),
              ]),
              isFavorite: widget.outfit?.isFavorite ?? false,
              style: _style,
              source: widget.outfit?.source ?? 'manual',
            ),
            edit: widget.outfit != null,
          );
      if (!mounted) return;
      if (context.canPop()) {
        context.pop(_id);
      } else {
        context.go('/outfits/$_id');
      }
    } catch (error) {
      if (mounted) showSaveError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _slot(
    String slot,
    List<ClothingItem> garments, {
    required bool required,
  }) {
    final eligible = garments
        .where((item) => item.category == categoryBySlot[slot])
        .toList();
    final selected = eligible
        .where((item) => item.id == _pieces[slot])
        .firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<String>(
        key: ValueKey((slot, selected?.id)),
        initialValue: selected?.id,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: required ? slot : '$slot (optional)',
          helperText: eligible.isEmpty ? 'No garments in this category' : null,
        ),
        items: [
          if (!required) const DropdownMenuItem(value: '', child: Text('None')),
          for (final item in eligible)
            DropdownMenuItem(
              value: item.id,
              child: Text(item.name, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: _busy || eligible.isEmpty
            ? null
            : (value) => setState(() {
                if (value == null || value.isEmpty) {
                  _pieces.remove(slot);
                } else {
                  _pieces[slot] = value;
                }
              }),
        validator: (value) => required && value == null
            ? 'Select a garment for this slot.'
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final garments = ref.watch(wardrobeProvider);
    final required = [
      if (_dress) 'Dress' else ...['Top', 'Bottom'],
      'Footwear',
    ];
    final optional = ['Outerwear', 'Headwear', 'Accessory'];
    return Form(
      key: _form,
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(18, 8, 18, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _name,
                      maxLength: 80,
                      decoration: const InputDecoration(
                        labelText: 'Outfit name',
                      ),
                      validator: (value) => (value ?? '').trim().isEmpty
                          ? 'Enter an outfit name.'
                          : null,
                    ),
                    const SizedBox(height: 8),
                    Text('Style', style: text.titleMedium),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final style in _styles)
                          ChoiceChip(
                            label: Text(style),
                            selected: _style == style,
                            onSelected: _busy
                                ? null
                                : (_) => setState(() => _style = style),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Use a dress'),
                      value: _dress,
                      onChanged: _busy
                          ? null
                          : (value) => setState(() => _dress = value),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Pieces', style: text.titleMedium),
                    const SizedBox(height: 12),
                    for (final slot in required)
                      _slot(slot, garments, required: true),
                    for (final slot in optional)
                      _slot(slot, garments, required: false),
                    if (garments.isEmpty)
                      TextButton(
                        onPressed: () => context.push('/add'),
                        child: const Text('Add clothing'),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            PrimaryButton(
              label: 'Save outfit',
              onPressed: _busy ? null : () => _save([...required, ...optional]),
            ),
          ],
        ),
      ),
    );
  }
}
