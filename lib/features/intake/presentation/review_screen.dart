import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/demo.dart';
import '../../../data/local_wardrobe.dart';
import '../../../data/wardrobe_providers.dart';
import '../../auth/cloud_account.dart';
import '../../weather/style_preferences_model.dart';
import '../data/clothing_photos.dart';
import '../data/clothing_processing.dart';
import '../data/garment_cutout.dart';

class ReviewScreen extends ConsumerWidget {
  const ReviewScreen({super.key, this.sample = false, this.photo, this.editId});
  final bool sample;
  final Uint8List? photo;
  final String? editId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vestColors;
    final text = Theme.of(context).textTheme;
    final item = editId == null
        ? null
        : ref
              .watch(wardrobeProvider)
              .where((item) => item.id == editId)
              .firstOrNull;
    final title = editId == null ? 'Review Piece' : 'Edit Details';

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
                        icon: Icons.arrow_back,
                        tooltip: 'Back',
                        onPressed: () => context.canPop()
                            ? context.pop()
                            : context.go(editId == null ? '/add' : '/wardrobe'),
                      ),
                      Expanded(
                        child: Text(
                          title,
                          textAlign: TextAlign.center,
                          style: text.titleLarge,
                        ),
                      ),
                      CircleIconButton(
                        icon: Icons.close,
                        tooltip: 'Close',
                        onPressed: () => context.go(
                          editId == null ? '/home' : '/wardrobe/$editId',
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: item == null && photo == null && !sample
                      ? EmptyState(
                          title: editId == null
                              ? 'Choose a photo first'
                              : 'Item unavailable',
                          message: editId == null
                              ? 'Choose an image to start.'
                              : 'This garment is no longer in your wardrobe.',
                          actionLabel: editId == null
                              ? 'Choose photo'
                              : 'View wardrobe',
                          onAction: () =>
                              context.go(editId == null ? '/add' : '/wardrobe'),
                        )
                      : _ClothingForm(item: item, photo: photo, sample: sample),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ClothingForm extends ConsumerStatefulWidget {
  const _ClothingForm({
    required this.item,
    required this.photo,
    required this.sample,
  });
  final ClothingItem? item;
  final Uint8List? photo;
  final bool sample;

  @override
  ConsumerState<_ClothingForm> createState() => _ClothingFormState();
}

class _ClothingFormState extends ConsumerState<_ClothingForm> {
  final _form = GlobalKey<FormState>();
  final _editSectionKey = GlobalKey();
  late final _id = widget.item?.id ?? const Uuid().v4();
  ClothingItem? get _defaults =>
      widget.item ?? (widget.sample ? demoPhotoItem : null);
  late final _name = TextEditingController(text: _defaults?.name);
  late final _description = TextEditingController(text: _defaults?.description);
  late final _color = TextEditingController(
    text: _defaults?.primaryColorHex ?? '#242124',
  );
  late final _tags = TextEditingController(text: _defaults?.tags.join(', '));
  late final _price = TextEditingController(
    text: _defaults?.purchasePrice?.amount,
  );
  late final _currency = TextEditingController(
    text: _defaults?.purchasePrice?.currency,
  );
  late String _category = _defaults?.category ?? 'Tops';
  late String? _garmentType = _defaults?.garmentType;
  late final Set<String> _seasons = {...?_defaults?.seasons};
  late String _style = _defaults?.style ?? 'Casual';
  late String _pattern = _defaults?.pattern ?? 'Solid';
  late int _warmthLevel = _defaults?.warmthLevel ?? 2;

  late Uint8List? _photo = widget.photo;
  Uint8List? _cutout;
  String? _cutoutColor;
  bool _processing = false;
  bool _showCutout = true;
  bool _cutoutProcessed = false;
  bool _busy = false;
  String _photoKey = const Uuid().v4();
  ReviewedPhoto? _reviewed;
  String? _remoteStatus;
  bool _attempted = false;
  bool _waiting = false;
  int _generation = 0;

  Uint8List? get _selectedPhoto => _showCutout ? _cutout ?? _photo : _photo;

  @override
  void initState() {
    super.initState();
    if (widget.photo case final photo?) unawaited(_prepareCutout(photo));
  }

  Future<void> _prepareCutout(Uint8List photo) async {
    setState(() {
      _generation++;
      _photoKey = const Uuid().v4();
      _reviewed = null;
      _attempted = _waiting = false;
      _remoteStatus = null;
      _photo = photo;
      _cutout = null;
      _cutoutColor = null;
      _processing = true;
      _showCutout = true;
    });
    final result = await ref.read(garmentCutoutProvider)(photo);
    if (!mounted || !identical(_photo, photo)) return;
    setState(() {
      if (_reviewed == null) {
        _cutout = result?.bytes;
        _cutoutColor = result?.colorHex;
        _cutoutProcessed = false;
      }
      _processing = false;
    });
  }

  Future<void> _process(ClothingProcessing service) async {
    if (_waiting || _busy || _photo == null) return;
    final generation = ++_generation;
    bool active() => mounted && generation == _generation;
    final retry = _attempted;
    setState(() {
      _waiting = _attempted = true;
      _remoteStatus = 'Preparing upload…';
    });
    try {
      final reviewed = await service.process(
        photo: _photo!,
        itemId: _id,
        key: _photoKey,
        retry: retry,
        active: active,
        onStatus: (value) {
          if (active()) setState(() => _remoteStatus = value);
        },
      );
      if (!active()) return;
      setState(() {
        _reviewed = reviewed;
        _cutout = reviewed.bytes;
        _cutoutProcessed = true;
        _showCutout = true;
        _remoteStatus = reviewed.attributes.isEmpty
            ? 'Cutout ready. Enter the labels manually.'
            : 'Review the cutout and choose any suggested labels to use.';
      });
    } catch (error) {
      if (active()) {
        setState(
          () => _remoteStatus = error is WardrobeProblem
              ? error.message
              : 'Processing is unavailable. Retry or save manually.',
        );
      }
    } finally {
      if (active()) setState(() => _waiting = false);
    }
  }

  List<Widget> _suggestions(Map<String, dynamic> attributes) {
    final name = attributes['name'];
    final category = attributes['category'];
    final color = attributes['primary_color_hex'];
    final tags = <String>{
      if (attributes['subcategory'] case final String subtype) subtype,
      for (final field in ['style_tags', 'season_tags', 'coverage_tags'])
        if (attributes[field] case final List labels)
          ...labels.whereType<String>(),
    };
    Widget suggestion(String label, VoidCallback use) => ActionChip(
      label: Text(label),
      onPressed: _busy ? null : () => setState(use),
    );
    return [
      if (name is String &&
          name.isNotEmpty &&
          name.length <= 80 &&
          name != _name.text)
        suggestion('Use name: $name', () => _name.text = name),
      if (category is String &&
          categoryBySlot.containsValue(category) &&
          category != _category)
        suggestion('Use category: $category', () {
          _category = category;
          if (_garmentType != null &&
              garmentTypeToCategory[_garmentType] != category) {
            _garmentType = null;
          }
        }),
      if (color is String &&
          clothingColorPattern.hasMatch(color) &&
          color != _color.text)
        suggestion('Use color: $color', () => _color.text = color),
      for (final tag in tags)
        if (tag.isNotEmpty &&
            !_tags.text.split(',').map((t) => t.trim()).contains(tag) &&
            '${_tags.text}, $tag'.length <= 120)
          suggestion(
            'Add tag: $tag',
            () => _tags.text = [
              _tags.text.trim(),
              tag,
            ].where((t) => t.isNotEmpty).join(', '),
          ),
    ];
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _color.dispose();
    _tags.dispose();
    _price.dispose();
    _currency.dispose();
    super.dispose();
  }

  Future<void> _replacePhoto() async {
    setState(() => _busy = true);
    try {
      final next = await ref.read(clothingPhotosProvider).pick(camera: false);
      if (mounted && next != null) unawaited(_prepareCutout(next));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'This photo could not be opened. Try a different image.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_busy || _waiting) return;
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await ref
          .read(localRepositoryProvider)
          .requireValue
          .saveGarment(
            ClothingItem(
              _id,
              _name.text.trim(),
              _description.text.trim(),
              _category,
              _color.text.trim().toUpperCase(),
              _tags.text
                  .split(',')
                  .map((tag) => tag.trim())
                  .where((tag) => tag.isNotEmpty)
                  .toSet()
                  .toList(),
              0,
              hasPhoto: _photo != null || widget.item?.hasPhoto == true,
              assetPath: _defaults?.imagePath,
              purchasePrice: PurchasePrice.parse(_price.text, _currency.text),
              garmentType: _garmentType,
              seasons: List.unmodifiable(_seasons.toList()),
              style: _style,
              pattern: _pattern,
              warmthLevel: _warmthLevel,
            ),
            edit: widget.item != null,
            photo: _selectedPhoto,
            reviewedMedia: _showCutout ? _reviewed?.media : null,
          );
      if (!mounted) return;
      if (widget.item == null) {
        context.go('/wardrobe');
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Item saved')));
      } else {
        context.pop();
      }
    } catch (error) {
      if (mounted) showSaveError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _scrollToEditSection() {
    final target = _editSectionKey.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vestColors;
    final text = Theme.of(context).textTheme;
    return Form(
      key: _form,
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(18, 6, 18, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_photo != null) ...[
                      Text(
                        'Background Cutout',
                        textAlign: TextAlign.center,
                        style: text.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _processing
                              ? 'Preparing cutout. You can save the original now.'
                              : _cutout == null
                              ? 'Original photo. A cutout works best on a plain or evenly lit background.'
                              : _showCutout
                              ? _cutoutProcessed
                                    ? 'Cutout preview'
                                    : 'On-device cutout preview'
                              : 'Original photo',
                          textAlign: TextAlign.center,
                          style: text.bodySmall,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    SizedBox(
                      height: 180,
                      child: _photo != null
                          ? Image.memory(
                              _selectedPhoto!,
                              fit: BoxFit.contain,
                              semanticLabel: 'Selected garment photo',
                            )
                          : GarmentImage(item: _defaults!),
                    ),
                    if (_cutout != null)
                      Center(
                        child: TextButton(
                          onPressed: _busy
                              ? null
                              : () =>
                                    setState(() => _showCutout = !_showCutout),
                          child: Text(
                            _showCutout ? 'Use original photo' : 'Use cutout',
                          ),
                        ),
                      ),
                    if (_cutout != null &&
                        _reviewed == null &&
                        _cutoutColor != null &&
                        _cutoutColor != _color.text)
                      Center(
                        child: ActionChip(
                          label: Text('Use color: $_cutoutColor'),
                          onPressed: _busy
                              ? null
                              : () =>
                                    setState(() => _color.text = _cutoutColor!),
                        ),
                      ),
                    if (widget.sample)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text('Sample photo', style: text.bodySmall),
                        ),
                      ),
                    if (widget.item == null && _photo != null)
                      if (ref.watch(clothingProcessingProvider)
                          case final service?) ...[
                        const SizedBox(height: 8),
                        if (_reviewed == null && !_waiting) ...[
                          Text(
                            const String.fromEnvironment(
                              'CLOTHING_PROCESSOR_DISCLOSURE',
                              defaultValue:
                                  'Upload a garment-only photo to your private wardrobe storage. '
                                  'remove.bg receives the photo for background removal. When labeling is enabled, '
                                  'OpenAI receives a thumbnail to suggest labels. You can also enter details manually.',
                            ),
                            style: text.bodySmall,
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton(
                            onPressed: _busy ? null : () => _process(service),
                            child: Text(
                              _attempted
                                  ? 'Retry photo processing'
                                  : 'Upload and process photo',
                            ),
                          ),
                        ],
                        if (_remoteStatus != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Semantics(
                              liveRegion: true,
                              child: Text(
                                _remoteStatus!,
                                textAlign: TextAlign.center,
                                style: text.bodySmall,
                              ),
                            ),
                          ),
                        if (_waiting)
                          TextButton(
                            onPressed: () => setState(() {
                              _generation++;
                              _waiting = false;
                              _remoteStatus = 'Manual entry selected. An uploaded job may finish in the background.';
                            }),
                            child: const Text('Continue manually'),
                          ),
                        if (_reviewed != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: _suggestions(_reviewed!.attributes),
                            ),
                          ),
                      ],
                    Center(
                      child: TextButton(
                        onPressed: _busy ? null : _replacePhoto,
                        child: const Text('Choose a different photo'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (widget.item == null) ...[
              const SizedBox(height: 12),
              Material(
                color: colors.primarySoft,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(color: colors.borderSoft),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: _scrollToEditSection,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.edit_outlined,
                          size: 18,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Tap here to edit piece details manually',
                            style: text.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: colors.inkWarm,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _SummaryPill(label: 'Style', value: _style),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _SummaryPill(label: 'Pattern', value: _pattern),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _SummaryPill(
                      label: 'Warmth Level',
                      value: '$_warmthLevel/5',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _SummaryPill(
                      label: 'Seasons',
                      value: _seasons.isEmpty
                          ? 'All seasons'
                          : _seasons.join(', '),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            Card(
              key: _editSectionKey,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Piece Name & Group', style: text.titleMedium),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _name,
                      maxLength: 80,
                      decoration: const InputDecoration(labelText: 'Item name'),
                      validator: (value) => (value ?? '').trim().isEmpty
                          ? 'Enter an item name.'
                          : null,
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      key: ValueKey(_category),
                      initialValue: _category,
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: [
                        for (final category in categoryBySlot.values)
                          DropdownMenuItem(
                            value: category,
                            child: Text(category),
                          ),
                      ],
                      onChanged: _busy
                          ? null
                          : (value) => setState(() {
                              _category = value!;
                              if (_garmentType != null &&
                                  garmentTypeToCategory[_garmentType] !=
                                      _category) {
                                _garmentType = null;
                              }
                            }),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              icon: Icons.checkroom_outlined,
              title: 'Category',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in garmentTypeToCategory.entries)
                    ChoiceChip(
                      label: Text(entry.key),
                      selected: _garmentType == entry.key,
                      onSelected: _busy
                          ? null
                          : (selected) => setState(() {
                              if (selected) {
                                _garmentType = entry.key;
                                _category = entry.value;
                              } else {
                                _garmentType = null;
                              }
                            }),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              icon: Icons.calendar_today_outlined,
              title: 'Seasons',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final season in garmentSeasons)
                    FilterChip(
                      label: Text(season),
                      selected: _seasons.contains(season),
                      onSelected: _busy
                          ? null
                          : (selected) => setState(() {
                              if (selected) {
                                _seasons.add(season);
                              } else {
                                _seasons.remove(season);
                              }
                            }),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              icon: Icons.auto_awesome_outlined,
              title: 'Style',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final style in garmentStyles)
                    ChoiceChip(
                      label: Text(style),
                      selected: _style == style,
                      onSelected: _busy
                          ? null
                          : (_) => setState(() => _style = style),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              icon: Icons.layers_outlined,
              title: 'Pattern',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final pattern in garmentPatterns)
                    ChoiceChip(
                      label: Text(pattern),
                      selected: _pattern == pattern,
                      onSelected: _busy
                          ? null
                          : (_) => setState(() => _pattern = pattern),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              icon: Icons.local_fire_department_outlined,
              title: 'Warmth Level ($_warmthLevel/5)',
              child: Row(
                children: [
                  for (var level = 1; level <= 5; level++)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsetsDirectional.only(
                          end: level < 5 ? 8 : 0,
                        ),
                        child: Semantics(
                          button: true,
                          selected: _warmthLevel == level,
                          label: 'Warmth level $level',
                          child: Material(
                            color: _warmthLevel == level
                                ? colors.primary
                                : colors.surfaceSoft,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(
                                color: _warmthLevel == level
                                    ? colors.primary
                                    : colors.borderSoft,
                              ),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: _busy
                                  ? null
                                  : () => setState(() => _warmthLevel = level),
                              child: SizedBox(
                                height: 48,
                                child: Center(
                                  child: Text(
                                    '$level',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: _warmthLevel == level
                                          ? Colors.white
                                          : colors.inkWarm,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              icon: Icons.palette_outlined,
              title: 'Color',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final entry in wardrobePalette.entries)
                        Semantics(
                          button: true,
                          label: 'Select ${entry.key} color',
                          child: Tooltip(
                            message: entry.key,
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: _busy
                                  ? null
                                  : () => setState(
                                      () => _color.text = entry.value,
                                    ),
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(
                                    int.parse(
                                      entry.value.replaceFirst('#', 'ff'),
                                      radix: 16,
                                    ),
                                  ),
                                  border: Border.all(
                                    color:
                                        _color.text.trim().toUpperCase() ==
                                            entry.value
                                        ? colors.primary
                                        : colors.borderSoft,
                                    width:
                                        _color.text.trim().toUpperCase() ==
                                            entry.value
                                        ? 2.5
                                        : 1,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _color,
                    maxLength: 7,
                    decoration: const InputDecoration(
                      labelText: 'Color hex code',
                      hintText: '#242124',
                    ),
                    validator: (value) =>
                        clothingColorPattern.hasMatch(value?.trim() ?? '')
                        ? null
                        : 'Use a six-digit hex color.',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              icon: Icons.description_outlined,
              title: 'Pairing Note & Details',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _description,
                    maxLines: 2,
                    maxLength: 240,
                    decoration: const InputDecoration(
                      labelText: 'Pairing note',
                      hintText: 'How you like to style this piece',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _tags,
                    maxLength: 120,
                    decoration: const InputDecoration(
                      labelText: 'Tags (comma separated)',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _price,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Purchase price (optional)',
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) return null;
                      return PurchasePrice.parse(value, 'USD') == null
                          ? 'Enter a price with up to two decimal places.'
                          : null;
                    },
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _currency,
                    textCapitalization: TextCapitalization.characters,
                    maxLength: 3,
                    decoration: const InputDecoration(
                      labelText: 'Currency code',
                      hintText: 'EGP',
                    ),
                    validator: (value) {
                      if (_price.text.trim().isEmpty) return null;
                      return PurchasePrice.parse('0', value ?? '') == null
                          ? 'Enter a three-letter currency code.'
                          : null;
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_photo != null && ref.watch(cloudAccountProvider) != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  'Saving uploads the selected photo to your private account wardrobe.',
                  style: text.bodySmall,
                ),
              ),
            PrimaryButton(
              label: 'Save item',
              onPressed: _busy || _waiting ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryPill extends StatelessWidget {
  const _SummaryPill({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.vestColors;
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.bodySmall),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.vestColors;
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: text.titleMedium)),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}
