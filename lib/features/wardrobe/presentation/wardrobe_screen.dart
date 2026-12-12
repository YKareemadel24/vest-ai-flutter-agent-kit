import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/demo.dart';
import '../../../data/wardrobe_providers.dart';
import '../../weather/style_preferences.dart';

class WardrobeScreen extends ConsumerStatefulWidget {
  const WardrobeScreen({super.key});

  @override
  ConsumerState<WardrobeScreen> createState() => _WardrobeScreenState();
}

class _WardrobeScreenState extends ConsumerState<WardrobeScreen> {
  final _search = TextEditingController();
  String? _category;
  String? _season;
  String? _style;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reset() {
    setState(() {
      _category = null;
      _season = null;
      _style = null;
      _search.clear();
    });
  }

  Future<void> _filter(List<ClothingItem> items) async {
    FocusScope.of(context).unfocus();
    final categories = items.map((item) => item.category).toSet().toList()
      ..sort();
    var nextCategory = _category;
    var nextSeason = _season;
    var nextStyle = _style;
    final applied = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SingleChildScrollView(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Filter wardrobe',
                      style: Theme.of(sheetContext).textTheme.titleLarge,
                    ),
                  ),
                  TextButton(
                    onPressed: () => setSheetState(() {
                      nextCategory = null;
                      nextSeason = null;
                      nextStyle = null;
                    }),
                    child: const Text('Clear all'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Category',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('All categories'),
                    selected: nextCategory == null,
                    onSelected: (_) => setSheetState(() => nextCategory = null),
                  ),
                  for (final option in categories)
                    ChoiceChip(
                      label: Text(option),
                      selected: nextCategory == option,
                      onSelected: (_) => setSheetState(
                        () => nextCategory = nextCategory == option
                            ? null
                            : option,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Season',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final season in garmentSeasons)
                    ChoiceChip(
                      label: Text(season),
                      selected: nextSeason == season,
                      onSelected: (_) => setSheetState(
                        () => nextSeason = nextSeason == season ? null : season,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Style',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final style in garmentStyles)
                    ChoiceChip(
                      label: Text(style),
                      selected: nextStyle == style,
                      onSelected: (_) => setSheetState(
                        () => nextStyle = nextStyle == style ? null : style,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              PrimaryButton(
                label: 'Apply filters',
                onPressed: () => Navigator.pop(sheetContext, true),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted && applied == true) {
      setState(() {
        _category = nextCategory;
        _season = nextSeason;
        _style = nextStyle;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vestColors;
    final text = Theme.of(context).textTheme;
    final items = ref.watch(wardrobeProvider);
    final snapshot = ref.watch(wardrobeSnapshotProvider).value;
    final today = ref.watch(wardrobeTodayProvider);
    final query = _search.text.trim().toLowerCase();
    final matches = items.where((item) {
      if (_category != null && item.category != _category) return false;
      if (_season != null &&
          item.seasons.isNotEmpty &&
          !item.seasons.contains(_season)) {
        return false;
      }
      if (_style != null && item.style != _style) return false;
      if (query.isEmpty) return true;
      return [
        item.name,
        item.description,
        item.garmentType ?? '',
        ...item.tags,
      ].any((t) => t.toLowerCase().contains(query));
    }).toList();
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final hasActiveFilters =
        _category != null || _season != null || _style != null;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 12, 8),
                  child: Row(
                    children: [
                      const SizedBox(width: 48),
                      Expanded(
                        child: Text(
                          'Wardrobe',
                          textAlign: TextAlign.center,
                          style: text.titleLarge,
                        ),
                      ),
                      CircleIconButton(
                        icon: Icons.style_outlined,
                        tooltip: 'Build outfit',
                        onPressed: () async {
                          final id = await context.push<String>(
                            '/outfits/build',
                          );
                          if (context.mounted && id != null) {
                            context.push('/outfits/$id');
                          }
                        },
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: items.isEmpty
                      ? EmptyState(
                          title: 'Your wardrobe is empty',
                          message: 'Start with a piece you own.',
                          actionLabel: 'Add your first item',
                          onAction: () => context.push('/add'),
                        )
                      : CustomScrollView(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          slivers: [
                            SliverPadding(
                              padding: const EdgeInsetsDirectional.fromSTEB(
                                16,
                                4,
                                16,
                                12,
                              ),
                              sliver: SliverToBoxAdapter(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: _search,
                                            onChanged: (_) => setState(() {}),
                                            textInputAction:
                                                TextInputAction.search,
                                            decoration: InputDecoration(
                                              prefixIcon: const Icon(
                                                Icons.search,
                                              ),
                                              hintText: 'Search clothes...',
                                              suffixIcon:
                                                  _search.text.isNotEmpty
                                                  ? IconButton(
                                                      tooltip: 'Clear search',
                                                      icon: const Icon(
                                                        Icons.close,
                                                        size: 18,
                                                      ),
                                                      onPressed: () =>
                                                          setState(() {
                                                            _search.clear();
                                                          }),
                                                    )
                                                  : null,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Semantics(
                                          button: true,
                                          label: 'Filter by category',
                                          child: Tooltip(
                                            message: 'Filter by category',
                                            child: Material(
                                              color: hasActiveFilters
                                                  ? colors.primarySoft
                                                  : colors.surface,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(18),
                                                side: BorderSide(
                                                  color: hasActiveFilters
                                                      ? colors.primary
                                                      : colors.borderSoft,
                                                ),
                                              ),
                                              child: InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(18),
                                                onTap: () => _filter(items),
                                                child: SizedBox(
                                                  width: 50,
                                                  height: 50,
                                                  child: Icon(
                                                    Icons.tune,
                                                    color: hasActiveFilters
                                                        ? colors.primary
                                                        : colors.inkWarm,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (hasActiveFilters) ...[
                                      const SizedBox(height: 10),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        children: [
                                          if (_category != null)
                                            InputChip(
                                              label: Text(_category!),
                                              deleteButtonTooltipMessage:
                                                  'Remove category filter',
                                              onDeleted: () => setState(
                                                () => _category = null,
                                              ),
                                            ),
                                          if (_season != null)
                                            InputChip(
                                              label: Text(_season!),
                                              deleteButtonTooltipMessage:
                                                  'Remove season filter',
                                              onDeleted: () => setState(
                                                () => _season = null,
                                              ),
                                            ),
                                          if (_style != null)
                                            InputChip(
                                              label: Text(_style!),
                                              deleteButtonTooltipMessage:
                                                  'Remove style filter',
                                              onDeleted: () =>
                                                  setState(() => _style = null),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            if (matches.isEmpty)
                              SliverFillRemaining(
                                hasScrollBody: false,
                                child: EmptyState(
                                  title: 'No matching items',
                                  message: 'Try another search or adjust your filters.',
                                  actionLabel: 'Reset filters',
                                  onAction: _reset,
                                ),
                              )
                            else
                              SliverPadding(
                                padding: const EdgeInsetsDirectional.fromSTEB(
                                  16,
                                  0,
                                  16,
                                  20,
                                ),
                                sliver: SliverLayoutBuilder(
                                  builder: (context, constraints) {
                                    final columns =
                                        (constraints.crossAxisExtent ~/
                                                (165 * scale))
                                            .clamp(scale > 1.4 ? 1 : 2, 4);
                                    return SliverGrid.builder(
                                      gridDelegate:
                                          SliverGridDelegateWithFixedCrossAxisCount(
                                            crossAxisCount: columns,
                                            mainAxisExtent: 144 + 104 * scale,
                                            mainAxisSpacing: 12,
                                            crossAxisSpacing: 12,
                                          ),
                                      itemCount: matches.length,
                                      itemBuilder: (context, index) {
                                        final item = matches[index];
                                        return ClothingTile(
                                          item: item,
                                          monthlyWears: snapshot
                                              ?.monthlyWearCount(
                                                item.id,
                                                today,
                                              ),
                                          onTap: () => context.push(
                                            '/wardrobe/${item.id}',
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
