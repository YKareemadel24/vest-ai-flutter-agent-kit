import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'preference_store.dart';
import 'style_preferences.dart';

class StyleSettings extends ConsumerWidget {
  const StyleSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(stylePreferencesProvider);
    return ListTile(
      leading: const Icon(Icons.tune),
      title: const Text('Styling preferences'),
      subtitle: Text(
        prefs.when(
          data: (p) =>
              '${p.coverage} coverage · ${p.timezone == 'auto' ? 'City or device time zone' : p.timezone}',
          loading: () => 'Loading preferences…',
          error: (_, _) => 'Could not load preferences. Tap to retry.',
        ),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: prefs.hasError
          ? () => ref.invalidate(preferenceStoreProvider)
          : prefs.hasValue
          ? () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => _EditPreferences(
                  initial: prefs.requireValue,
                  store: ref.read(preferenceStoreProvider).requireValue,
                ),
              ),
            )
          : null,
    );
  }
}

class _EditPreferences extends StatefulWidget {
  const _EditPreferences({required this.initial, required this.store});
  final StylePreferences initial;
  final PreferenceStore store;
  @override
  State<_EditPreferences> createState() => _EditPreferencesState();
}

class _EditPreferencesState extends State<_EditPreferences> {
  final _form = GlobalKey<FormState>();
  late String coverage = widget.initial.coverage;
  late String presentation = widget.initial.presentation;
  late int bias = widget.initial.comfortBias;
  late final zone = TextEditingController(
    text: widget.initial.timezone == 'auto' ? '' : widget.initial.timezone,
  );
  late final styles = {...widget.initial.styles};
  late final preferred = {...widget.initial.preferredColors};
  late final avoided = {...widget.initial.avoidedColors};
  bool saving = false;
  String? error;

  @override
  void dispose() {
    zone.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final p = StylePreferences(
        coverage: coverage,
        presentation: presentation,
        timezone: zone.text.trim().isEmpty ? 'auto' : zone.text.trim(),
        styles: styles,
        preferredColors: preferred,
        avoidedColors: avoided,
        comfortBias: bias,
      );
      await widget.store.write('style', p.toJson());
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          error = 'Could not save preferences. Try again.';
          saving = false;
        });
      }
    }
  }

  Widget options(
    String label,
    Iterable<String> choices,
    bool Function(String) selected,
    void Function(String, bool) change,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.titleMedium),
        Wrap(
          spacing: 8,
          children: [
            for (final choice in choices)
              FilterChip(
                label: Text(choice),
                selected: selected(choice),
                onSelected: saving
                    ? null
                    : (value) => setState(() => change(choice, value)),
              ),
          ],
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Styling preferences')),
    body: SafeArea(
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            options(
              'Coverage',
              ['Standard', 'Modest', 'Hijab-friendly'],
              (s) => coverage == s,
              (s, _) => coverage = s,
            ),
            if (coverage != 'Standard')
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  'Add the “modest” tag to your eligible tops, bottoms and dresses in Wardrobe.'
                  '${coverage == 'Hijab-friendly' ? ' Hijab-friendly outfits also require an item in Headwear.' : ''}',
                ),
              ),
            options(
              'Presentation',
              ['Flexible', 'Menswear', 'Womenswear'],
              (s) => presentation == s,
              (s, _) => presentation = s,
            ),
            options(
              'Temperature comfort',
              ['Runs cold', 'Neutral', 'Runs warm'],
              (s) => ['Runs cold', 'Neutral', 'Runs warm'][bias + 1] == s,
              (s, _) =>
                  bias = ['Runs cold', 'Neutral', 'Runs warm'].indexOf(s) - 1,
            ),
            options(
              'Preferred styles',
              ['casual', 'formal', 'smart casual', 'streetwear', 'sporty'],
              styles.contains,
              (s, added) {
                if (added) {
                  styles.add(s);
                } else {
                  styles.remove(s);
                }
              },
            ),
            options(
              'Preferred colors',
              wardrobePalette.keys,
              (s) => preferred.contains(wardrobePalette[s]),
              (s, added) {
                final hex = wardrobePalette[s]!;
                if (added) {
                  preferred.add(hex);
                  avoided.remove(hex);
                } else {
                  preferred.remove(hex);
                }
              },
            ),
            options(
              'Avoided colors',
              wardrobePalette.keys,
              (s) => avoided.contains(wardrobePalette[s]),
              (s, added) {
                final hex = wardrobePalette[s]!;
                if (added) {
                  avoided.add(hex);
                  preferred.remove(hex);
                } else {
                  avoided.remove(hex);
                }
              },
            ),
            TextFormField(
              controller: zone,
              enabled: !saving,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Planning time zone',
                hintText: 'Africa/Cairo',
                helperText:
                    'Leave blank to use the weather city or device time zone.',
                helperMaxLines: 2,
              ),
              validator: (value) =>
                  value == null ||
                      value.trim().isEmpty ||
                      supportsZone(value.trim())
                  ? null
                  : 'Enter an IANA time zone, such as Africa/Cairo.',
            ),
            const SizedBox(height: 16),
            if (error != null) Semantics(liveRegion: true, child: Text(error!)),
            FilledButton(
              onPressed: saving ? null : save,
              child: Text(saving ? 'Saving…' : 'Save preferences'),
            ),
          ],
        ),
      ),
    ),
  );
}
