import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../app/app_services.dart';
import '../app/profile.dart';
import '../app/studio.dart';
import '../app/ui_state.dart';
import 'motion.dart';
import 'music_services.dart';
import 'theme/tokens.dart';
import 'strings.dart';

const themeLabels = ['System', 'Light', 'Night'];

class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key});
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 36,
    child: IconButton(
      onPressed: () => showSettings(context),
      icon: Icon(
        Icons.settings_outlined,
        semanticLabel: '${context.tr("Settings")}  ·  Ctrl+,',
        size: 19,
        color: AgColors.of(context).ink2,
      ),
    ),
  );
}

void showSettings(BuildContext context) {
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).closeButtonLabel,
    barrierColor: Colors.black26,
    transitionDuration: MotionScope.duration(context, 210),
    transitionBuilder: (context, a, _, child) {
      final eased = a.drive(CurveTween(curve: Curves.easeOutCubic));
      return FadeTransition(
        opacity: eased,
        child: ScaleTransition(
          scale: Tween(begin: .976, end: 1.0).animate(eased),
          child: child,
        ),
      );
    },
    pageBuilder: (_, _, _) => const SettingsCenter(),
  );
}

class SettingsCenter extends StatefulWidget {
  const SettingsCenter({super.key});
  @override
  State<SettingsCenter> createState() => _SettingsState();
}

class _SettingsState extends State<SettingsCenter> {
  late final AppServices app;
  late final Map<String, dynamic> initial;
  bool ready = false;
  int page = 0;
  final search = TextEditingController();
  String query = '', notice = '';
  static const pages = [
    'Appearance',
    'Glass & background',
    'Motion',
    'Accessibility',
    'Profiles',
  ];
  static const icons = [
    Icons.palette_outlined,
    Icons.layers_outlined,
    Icons.graphic_eq_rounded,
    Icons.accessibility_new_rounded,
    Icons.tune_rounded,
  ];
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!ready) {
      app = AppScope.of(context);
      initial = Profile.capture(app);
      ready = true;
    }
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  String t(String key) => context.tr(key);
  AgColors get c => AgColors.of(context);
  Studio get p => app.studio;
  void feedback(String message) {
    if (mounted) setState(() => notice = message);
  }

  Future<void> transfer(String action) async {
    try {
      final data = Profile.encode(app);
      if (action == 'Export JSON') {
        final folder = await getApplicationDocumentsDirectory();
        final file = File(
          '${folder.path}${Platform.pathSeparator}scglow-${DateTime.now().millisecondsSinceEpoch}.json',
        );
        await file.writeAsString(data, flush: true);
        feedback(file.path);
      } else if (action == 'Copy JSON') {
        await Clipboard.setData(ClipboardData(text: data));
        feedback('Copied');
      } else {
        final input = (await Clipboard.getData('text/plain'))?.text;
        if (!mounted) return;
        if (input == null || input.length > 8192) throw const FormatException();
        Profile.apply(app, jsonDecode(input));
        feedback('Imported');
      }
    } on FormatException {
      feedback('Invalid profile');
    } catch (_) {
      feedback('Transfer failed');
    }
  }

  Future<void> editColor(String key) async {
    final label = key == 'accent' ? 'Accent' : 'Background';
    final current = p[key] < 0
        ? (key == 'accent' ? c.accent : c.bg).toARGB32() & 0xffffff
        : p[key];
    final initialHex = current.toRadixString(16).padLeft(6, '0').toUpperCase();
    var input = initialHex;
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) {
          final hex = input.trim().replaceFirst(RegExp('^#'), '');
          final color = RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex)
              ? int.parse(hex, radix: 16)
              : null;
          return AlertDialog(
            backgroundColor: c.menuFill,
            title: Text(t(label)),
            content: SizedBox(
              width: 260,
              child: TextFormField(
                initialValue: initialHex,
                autofocus: true,
                onChanged: (v) => refresh(() {
                  input = v;
                }),
                onFieldSubmitted: (_) {
                  if (color != null) Navigator.pop(ctx, color);
                },
                decoration: InputDecoration(
                  labelText: 'HEX',
                  prefixText: '#',
                  errorText: color == null ? 'RRGGBB' : null,
                  suffixIcon: Icon(
                    Icons.circle,
                    color: color == null
                        ? c.disabled
                        : Color(0xff000000 | color),
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(t('Cancel')),
              ),
              FilledButton(
                onPressed: color == null
                    ? null
                    : () => Navigator.pop(ctx, color),
                child: Text(t('Apply')),
              ),
            ],
          );
        },
      ),
    );
    if (result != null && mounted) setColor(key, result);
  }

  void setColor(String key, int value) {
    if (key == 'background') {
      Profile.background(app, value);
    } else {
      p.set(key, value);
    }
  }

  Widget choice(
    String label,
    bool selected,
    VoidCallback onTap, {
    Widget? icon,
  }) => Semantics(
    selected: selected,
    child: TextButton(
      style: TextButton.styleFrom(
        foregroundColor: selected ? c.bg : c.ink,
        backgroundColor: selected ? c.ink : c.glassHover,
        minimumSize: const Size(36, 36),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        textStyle: AgType.ui(12, c.ink, weight: 550),
      ),
      onPressed: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[icon, const SizedBox(width: 7)],
          Flexible(child: Text(t(label))),
        ],
      ),
    ),
  );
  Widget choices(List<String> labels, int current, void Function(int) set) =>
      Wrap(
        spacing: 6,
        runSpacing: 5,
        children: [
          for (final (i, label) in labels.indexed)
            choice(label, i == current, () => set(i)),
        ],
      );
  Widget palette(String key) => Wrap(
    spacing: 6,
    runSpacing: 6,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      for (final value
          in key == 'accent'
              ? [
                  0xff475d,
                  0xff975f,
                  0xeaca60,
                  0x55cfae,
                  0x66aaff,
                  0xaa8aff,
                  0xf18ace,
                ]
              : [
                  0x000000,
                  0x121317,
                  0x21213c,
                  0x152d2d,
                  0x331b26,
                  0xe4e4ea,
                  0xfff5eb,
                ])
        Semantics(
          selected: p[key] == value,
          child: IconButton(
            tooltip: '#${value.toRadixString(16).padLeft(6, '0')}',
            onPressed: () => setColor(key, value),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 34, height: 34),
            icon: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xff000000 | value),
                border: Border.all(
                  color: p[key] == value ? c.ink : c.rim,
                  width: 2,
                ),
              ),
              child: p[key] == value
                  ? Icon(
                      Icons.check,
                      size: 16,
                      color: Color(0xff000000 | value).computeLuminance() > .4
                          ? Colors.black
                          : Colors.white,
                    )
                  : null,
            ),
          ),
        ),
      choice(
        p[key] < 0
            ? 'HEX'
            : '#${p[key].toRadixString(16).padLeft(6, '0').toUpperCase()}',
        false,
        () => editColor(key),
      ),
    ],
  );

  Widget slider(
    String name,
    String key, {
    String unit = '%',
    bool enabled = true,
  }) {
    final (lo, hi) = Studio.ranges[key]!;
    var draft = p[key];
    return StatefulBuilder(
      key: ValueKey(key),
      builder: (context, update) => Row(
        children: [
          Expanded(
            child: Semantics(
              label: t(name),
              child: Slider(
                activeColor: c.accent,
                inactiveColor: c.barRest,
                min: lo.toDouble(),
                max: hi.toDouble(),
                divisions: hi - lo,
                value: draft.toDouble(),
                onChanged: enabled
                    ? (v) => update(() => draft = v.round())
                    : null,
                onChangeEnd: enabled ? (v) => p.set(key, v.round()) : null,
              ),
            ),
          ),
          SizedBox(
            width: 64,
            child: Text(
              '$draft$unit',
              textAlign: TextAlign.end,
              style: AgType.tnum(12, c.ink),
            ),
          ),
        ],
      ),
    );
  }

  Widget toggle(String label, bool value, ValueChanged<bool> change) =>
      Semantics(
        label: t(label),
        child: Switch(
          value: value,
          onChanged: change,
          activeThumbColor: c.bg,
          activeTrackColor: c.ink,
        ),
      );
  Widget preview() {
    final base = c.bg;
    return AnimatedContainer(
      duration: MotionScope.duration(context, 180),
      height: 88,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: RadialGradient(
          center: const Alignment(.55, 0),
          radius: 1.65,
          colors: [
            Color.alphaBlend(c.accent.withValues(alpha: .38), base),
            base,
          ],
        ),
        border: Border.all(color: c.rim),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('scglow', style: AgType.doto(24, c.ink)),
                const SizedBox(height: 5),
                Text(t('Live preview'), style: AgType.ui(12, c.ink2)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: c.card(fill: c.cardGlass, radius: 24),
            child: Row(
              children: [
                Icon(Icons.skip_previous_rounded, color: c.ink, size: 18),
                const SizedBox(width: 12),
                CircleAvatar(
                  radius: 16,
                  backgroundColor: c.dropMid,
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: c.dropGlyph,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Icon(Icons.skip_next_rounded, color: c.ink, size: 18),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> entries() {
    final result = <Widget>[];
    void add(
      int group,
      String label,
      Widget control, {
      VoidCallback? reset,
      bool compact = false,
    }) {
      if (query.isEmpty
          ? group != page
          : ![
              label,
              t(label),
              t(pages[group]),
            ].join(' ').toLowerCase().contains(query)) {
        return;
      }
      final title = Row(
        children: [
          Expanded(
            child: Text(t(label), style: AgType.ui(14, c.ink, weight: 600)),
          ),
          if (reset != null)
            IconButton(
              onPressed: reset,
              tooltip: '${t("Reset")} · ${t(label)}',
              icon: Icon(Icons.restart_alt_rounded, size: 17, color: c.muted),
            ),
          if (compact) control,
        ],
      );
      result.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title,
              if (!compact) ...[const SizedBox(height: 6), control],
              const SizedBox(height: 12),
              Divider(height: 1, color: c.hairline),
            ],
          ),
        ),
      );
    }

    void range(
      int i,
      String title,
      String key, {
      String unit = '%',
      bool enabled = true,
    }) => add(
      i,
      title,
      slider(title, key, unit: unit, enabled: enabled),
      reset: () => p.set(key, Studio.defaults[key]!),
    );
    void flag(int i, String label, BoolPref pref) =>
        add(i, label, toggle(label, pref.value, pref.set), compact: true);
    add(
      0,
      'Language',
      choices(
        ['System', 'English', 'Русский'],
        p['language'],
        (v) => p.set('language', v),
      ),
    );
    add(
      0,
      'Theme',
      choices(themeLabels, app.theme.value.index, (i) {
        Profile.theme(app, ThemeMode.values[i]);
      }),
    );
    add(
      0,
      'Presets',
      Wrap(
        spacing: 6,
        runSpacing: 7,
        children: [
          for (final e in Profile.presets.entries)
            choice(
              e.key,
              p['accent'] == e.value.$1 && p['background'] == e.value.$2,
              () => Profile.preset(app, e.key),
              icon: Icon(
                Icons.circle,
                size: 13,
                color: Color(
                  0xff000000 | (e.value.$1 < 0 ? 0xe5232b : e.value.$1),
                ),
              ),
            ),
        ],
      ),
    );
    add(0, 'Accent', palette('accent'), reset: () => setColor('accent', -1));
    flag(0,'Start on Home',app.startHome);
    add(0,'Music services',TextButton.icon(icon:const Icon(Icons.library_music_outlined),label:Text(app.library.local?t('Local music'):'SoundCloud'),onPressed:(){
      final root=Navigator.of(context).context;
      Navigator.of(context).pop();
      manageMusic(root);
    }),compact:true);
    add(
      1,
      'Background',
      palette('background'),
      reset: () => setColor('background', -1),
    );
    flag(1, 'Tint from cover', app.tint);
    flag(1, 'Transparent background', app.translucentWindow);
    range(1, 'Glass opacity offset', 'glass', enabled: p['contrast'] == 0);
    range(1, 'Menu blur', 'blur', unit: ' px');
    range(1, 'Border intensity', 'border', enabled: p['contrast'] == 0);
    add(
      2,
      'Less motion',
      choices(
        ['System', 'On', 'Off'],
        switch (app.reduceMotion.overrideValue) {
          null => 0,
          true => 1,
          false => 2,
        },
        (v) {
          if (v == 0) {
            app.reduceMotion.followSystem();
          } else {
            app.reduceMotion.set(v == 1);
          }
        },
      ),
    );
    range(2, 'Transition speed', 'speed', enabled: !app.reduceMotion.value);
    flag(2, 'Pulse to beat', app.pulse);
    range(
      2,
      'Pulse intensity',
      'intensity',
      enabled: !app.reduceMotion.value && app.pulse.value,
    );
    add(
      3,
      'UI scale',
      choices(
        ['Small', 'Medium', 'Large'],
        app.uiScale.value.index,
        (v) => app.uiScale.set(UiScale.values[v]),
      ),
    );
    add(
      3,
      'High contrast',
      toggle(
        'High contrast',
        p['contrast'] == 1,
        (v) => p.set('contrast', v ? 1 : 0),
      ),
      compact: true,
    );
    add(
      3,
      'Keyboard shortcuts',
      Text(
        t('Shortcut list'),
        style: AgType.ui(13, c.ink2).copyWith(height: 1.8),
      ),
    );
    const savedKey = 'studio_saved_profile';
    final saved = app.prefs?.getString(savedKey);
    if (app.prefs != null) {
      add(
        4,
        'My profile',
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            choice('Save current', false, () async {
              try {
                final ok = await app.prefs!.setString(
                  savedKey,
                  Profile.encode(app),
                );
                feedback(ok ? 'Profile saved' : 'Transfer failed');
              } catch (_) {
                feedback('Transfer failed');
              }
            }),
            if (saved != null)
              choice('Load saved', false, () {
                try {
                  Profile.apply(app, jsonDecode(saved));
                  feedback('Imported');
                } on FormatException {
                  feedback('Invalid profile');
                }
              }),
          ],
        ),
      );
    }
    add(
      4,
      'Transfer settings',
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final label in ['Export JSON', 'Copy JSON', 'Paste JSON'])
            choice(label, false, () => transfer(label)),
        ],
      ),
    );
    add(
      4,
      'Profile help',
      SelectableText(t('Profile description'), style: AgType.ui(13, c.ink2)),
    );
    add(
      4,
      'Defaults',
      choice('Reset all settings', false, () {
        Profile.reset(app);
        feedback('Restored');
      }),
    );
    if (result.isEmpty) {
      result.add(Text(t('No results'), style: AgType.ui(15, c.muted)));
    }
    return result;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      app.theme,
      app.uiScale,
      app.studio,
      app.startHome,
      app.tint,
      app.pulse,
      app.translucentWindow,
      app.reduceMotion,
    ]),
    builder: (context, _) {
      final size = MediaQuery.sizeOf(context);
      final narrow = size.width < 740;
      return Center(
        child: SizedBox(
          width: math.min(840, size.width - 32),
          height: math.min(700, size.height - 32),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: c.blur, sigmaY: c.blur),
              child: Material(
                type: MaterialType.transparency,
                child: Container(
                  decoration: c.card(
                    fill: c.menuFill.withValues(
                      alpha: p['contrast'] == 1 ? 1 : .92,
                    ),
                    radius: 24,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: narrow ? 62 : 214,
                        color: c.glassHover,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 12,
                        ),
                        child: Column(
                          children: [
                            if (!narrow)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  10,
                                  6,
                                  0,
                                  22,
                                ),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    t('Settings'),
                                    style: AgType.ui(21, c.ink, weight: 650),
                                  ),
                                ),
                              ),
                            Expanded(
                              child: ListView(
                                children: [
                                  for (final (i, label) in pages.indexed)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 5),
                                      child: Tooltip(
                                        message: t(label),
                                        child: Semantics(
                                          selected: page == i && query.isEmpty,
                                          child: TextButton(
                                            onPressed: () => setState(() {
                                              search.clear();
                                              page = i;
                                              query = '';
                                              notice = '';
                                            }),
                                            style: TextButton.styleFrom(
                                              alignment: Alignment.centerLeft,
                                              padding: EdgeInsets.symmetric(
                                                horizontal: narrow ? 10 : 12,
                                              ),
                                              minimumSize: const Size(42, 44),
                                              backgroundColor:
                                                  page == i && query.isEmpty
                                                  ? c.glassHover
                                                  : Colors.transparent,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(13),
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  icons[i],
                                                  color:
                                                      page == i && query.isEmpty
                                                      ? c.accent
                                                      : c.ink2,
                                                  size: 20,
                                                ),
                                                if (!narrow) ...[
                                                  const SizedBox(width: 10),
                                                  Expanded(
                                                    child: Text(
                                                      t(label),
                                                      style: AgType.ui(
                                                        13,
                                                        c.ink,
                                                        weight: 550,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (!narrow)
                              Text(
                                'scglow  ·  ${app.updates.current.label}',
                                style: AgType.ui(11, c.muted),
                              ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(18, 12, 8, 12),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: search,
                                      onChanged: (v) => setState(
                                        () => query = v.trim().toLowerCase(),
                                      ),
                                      style: AgType.ui(13, c.ink),
                                      decoration: InputDecoration(
                                        isDense: true,
                                        filled: true,
                                        fillColor: c.glassHover,
                                        hintText: t('Search settings'),
                                        prefixIcon: const Icon(
                                          Icons.search,
                                          size: 19,
                                        ),
                                        suffixIcon: query.isEmpty
                                            ? null
                                            : IconButton(
                                                icon: const Icon(
                                                  Icons.clear,
                                                  size: 16,
                                                ),
                                                onPressed: () => setState(() {
                                                  query = '';
                                                  search.clear();
                                                }),
                                              ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            24,
                                          ),
                                          borderSide: BorderSide.none,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  CloseButton(
                                    onPressed: () => Navigator.pop(context),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: AnimatedSwitcher(
                                duration: MotionScope.duration(context, 150),
                                child: ListView(
                                  key: ValueKey(query.isEmpty ? page : -1),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 22,
                                  ),
                                  children: [
                                    if (query.isEmpty && page < 2) ...[
                                      preview(),
                                      const SizedBox(height: 14),
                                    ],
                                    ...entries(),
                                  ],
                                ),
                              ),
                            ),
                            Divider(height: 1, color: c.hairline),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Semantics(
                                      liveRegion: true,
                                      child: SelectableText(
                                        notice.isEmpty
                                            ? t('Saved automatically')
                                            : t(notice),
                                        maxLines: 2,
                                        style: AgType.ui(11, c.muted),
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      Profile.apply(app, initial);
                                      feedback('Restored');
                                    },
                                    child: Text(t('Undo changes')),
                                  ),
                                  choice(
                                    'Done',
                                    true,
                                    () => Navigator.pop(context),
                                  ),
                                ],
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
          ),
        ),
      );
    },
  );
}
