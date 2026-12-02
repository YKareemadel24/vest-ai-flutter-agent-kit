import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/demo.dart';
import '../../../data/wardrobe_providers.dart';

class WardrobeScreen extends ConsumerStatefulWidget {
  const WardrobeScreen({super.key});

  @override
  ConsumerState<WardrobeScreen> createState() => _WardrobeScreenState();
}

class _WardrobeScreenState extends ConsumerState<WardrobeScreen> {
  final _search = TextEditingController();
  String? _category;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reset() {
    setState(() {
      _category = null;
      _search.clear();
    });
  }

  Future<void> _filter(List<ClothingItem> items) async {
    FocusScope.of(context).unfocus();
    final categories = items.map((item) => item.category).toSet().toList()
      ..sort();
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
            child: Text(
              'Filter by category',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          for (final option in ['', ...categories])
            ListTile(
              title: Text(option.isEmpty ? 'All categories' : option),
              selected: option == (_category ?? ''),
              trailing: option == (_category ?? '')
                  ? const Icon(Icons.check)
                  : null,
              onTap: () => Navigator.pop(context, option),
            ),
        ],
      ),
    );
    if (mounted && choice != null) {
      setState(() => _category = choice.isEmpty ? null : choice);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(wardrobeProvider);
    final query = _search.text.trim().toLowerCase();
    final matches = items.where((item) {
      return (_category == null || item.category == _category) &&
          [
            item.name,
            item.description,
            ...item.tags,
          ].any((text) => text.toLowerCase().contains(query));
    }).toList();
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Wardrobe'),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Build outfit',
            icon: const Icon(Icons.style_outlined),
            onPressed: () async {
              final id = await context.push<String>('/outfits/build');
              if (context.mounted && id != null) context.push('/outfits/$id');
            },
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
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
                          0,
                          16,
                          8,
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
                                      textInputAction: TextInputAction.search,
                                      decoration: const InputDecoration(
                                        prefixIcon: Icon(Icons.search),
                                        labelText: 'Search wardrobe',
                                        border: InputBorder.none,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Filter by category',
                                    color: AppColors.inkWarm,
                                    icon: const Icon(Icons.tune),
                                    onPressed: () => _filter(items),
                                  ),
                                ],
                              ),
                              if (_category != null)
                                InputChip(
                                  label: Text(_category!),
                                  deleteButtonTooltipMessage:
                                      'Remove category filter',
                                  onDeleted: () =>
                                      setState(() => _category = null),
                                ),
                            ],
                          ),
                        ),
                      ),
                      if (matches.isEmpty)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: EmptyState(
                            title: 'No matching items',
                            message: 'Try another search or category.',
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
                            16,
                          ),
                          sliver: SliverLayoutBuilder(
                            builder: (context, constraints) {
                              final columns =
                                  (constraints.crossAxisExtent ~/ (165 * scale))
                                      .clamp(scale > 1.4 ? 1 : 2, 4);
                              return SliverGrid.builder(
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: columns,
                                      mainAxisExtent: 124 + 110 * scale,
                                      mainAxisSpacing: 12,
                                      crossAxisSpacing: 12,
                                    ),
                                itemCount: matches.length,
                                itemBuilder: (context, index) {
                                  final item = matches[index];
                                  return ClothingTile(
                                    item: item,
                                    onTap: () =>
                                        context.push('/wardrobe/${item.id}'),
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
