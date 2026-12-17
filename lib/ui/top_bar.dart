import 'strings.dart';
import 'settings.dart';
import '../app/profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/app_services.dart';
import '../app/ui_state.dart';
import 'shell.dart' show confirmLogout, showUpdateDialog;
import 'focus_view.dart';
import 'motion.dart';
import 'theme/tokens.dart';
import 'widgets/art_image.dart';
import 'widgets/buttons.dart';
import 'widgets/glass.dart';
import 'widgets/icons.dart';
import 'widgets/interactive.dart';

class DragZone extends StatelessWidget {
  const DragZone({super.key, this.child, this.doubleTap = true});

  final Widget? child;
  final bool doubleTap;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) => app.window.startDrag(),
      onDoubleTap: doubleTap ? app.window.toggleMaximize : null,
      child: child ?? const SizedBox.expand(),
    );
  }
}

class TopBar extends StatelessWidget {
  const TopBar({super.key});

  static const _winW = Dp.winBtn * 3;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: Dp.topBar,
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          const avR = _winW + 10;
          const searchRight = avR + Dp.avatar + 46;
          final centeredTabs = (w - Dp.tabsW) / 2;
          final searchWidth = (centeredTabs - searchRight - 12)
              .clamp(w < 620 ? 96.0 : 120.0, Dp.searchW);
          final tabsLeft = centeredTabs
              .clamp(0.0, (w - searchRight - searchWidth - Dp.tabsW - 12).clamp(0.0, w));
          return Stack(
            children: [
              const Positioned.fill(child: DragZone()),
              if (w >= 790) const Positioned(
                left: 20,
                top: 0,
                bottom: 0,
                child: FocusChrome(
                  layer: FocusChromeLayer.brand,
                  child: IgnorePointer(child: Center(child: Wordmark())),
                ),
              ),
              Positioned(
                left: tabsLeft,
                top: (Dp.topBar - Dp.tabsH) / 2,
                child: const FocusChrome(layer: FocusChromeLayer.tabs, child: NavTabs()),
              ),
              Positioned(
                right: searchRight,
                top: (Dp.topBar - Dp.searchH) / 2,
                width: searchWidth,
                child: const FocusChrome(layer: FocusChromeLayer.brand, child: SearchField()),
              ),
              Positioned(
                right: avR + Dp.avatar + 4, top: (Dp.topBar-36)/2,
                child: FocusChrome(layer: FocusChromeLayer.brand, child: SettingsButton()),
              ),
              const Positioned(
                right: avR,
                top: (Dp.topBar - Dp.avatar) / 2,
                child: FocusChrome(layer: FocusChromeLayer.brand, child: AvatarButton()),
              ),
            ],
          );
        },
      ),
    );
  }
}

class Wordmark extends StatelessWidget {
  const Wordmark({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          size: const Size.square(20),
          painter: MarkPainter(c.wordmark),
        ),
        const SizedBox(width: 8),
        Text('scglow', style: AgType.doto(20, c.wordmark)),
      ],
    );
  }
}

class MarkPainter extends CustomPainter {
  MarkPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const n = 7;
    final s = size.shortestSide;
    final cell = s / (n + 0.4);
    final dot = cell * 0.62;
    final off = (s - cell * n) / 2;
    final paint = Paint()..color = color;
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        if ((i == 0 || i == n - 1) && (j == 0 || j == n - 1)) continue;
        final cx = off + (j + 0.5) * cell;
        final cy = off + (i + 0.5) * cell;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(cx, cy), width: dot, height: dot),
            Radius.circular(dot * 0.2),
          ),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(MarkPainter old) => old.color != color;
}

class NavTabs extends StatelessWidget {
  const NavTabs({super.key});

  static const _labels = ['Likes', 'Playlists', 'Queue'];
  static const _inset = 3.0;
  static const _selW = 86.0;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AgColors.of(context);
    return ListenableBuilder(
      listenable: app.nav,
      builder: (context, _) {
        final sel = switch (app.nav.section) {
          Section.likes => 0,
          Section.playlists => 1,
          Section.queue => 2,
          Section.home => 3,
        };
        const restW = (Dp.tabsW - 38 - 2 * _inset - _selW) / 2;
        final widths = [for (var i = 0; i < 3; i++) sel==3 ? (Dp.tabsW-38-2*_inset)/3 : i == sel ? _selW : restW,38.0];
        double leftOf(int i) =>
            i==3 ? _inset : _inset + 38 + widths.take(i).fold<double>(0, (a, b) => a + b);
        final routes = [
          () => app.nav.go(const LikesRoute()),
          () => app.nav.go(const PlaylistsRoute()),
          () => app.nav.go(const QueueRoute()),
          () => app.nav.go(const BrowseRoute(Destination.home)),
        ];
        return Container(
          width: Dp.tabsW,
          height: Dp.tabsH,
          decoration: c.card(fill: c.pillFill, radius: Dp.tabsH / 2),
          child: Stack(
            children: [
              AnimatedPositioned(
                duration: MotionScope.duration(context, 215),
                curve: Curves.easeOutCubic,
                left: leftOf(sel) - 1,
                top: _inset - 1,
                width: widths[sel],
                height: Dp.tabsH - 2 * _inset,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color.alphaBlend(
                          Colors.white.withValues(alpha: c.isNight ? 0.16 : 0.55),
                          c.tabThumb,
                        ),
                        c.tabThumb,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(Dp.tabsH / 2),
                    border: Border.all(color: c.tabThumbRim),
                  ),
                ),
              ),
              for (var i = 0; i < 4; i++)
                AnimatedPositioned(
                  duration: MotionScope.duration(context, 215),
                  curve: Curves.easeOutCubic,
                  left: leftOf(i) - 1,
                  top: _inset - 1,
                  width: widths[i],
                  height: Dp.tabsH - 2 * _inset,
                  child: Interactive(
                    onTap: routes[i],
                    builder: (context, s) => FocusRing(
                      show: s.focused,
                      radius: Dp.tabsH / 2,
                      child: Center(
                        child: i==3 ? Icon(Icons.home_rounded,size:19,color:sel==3?c.ink:c.ink2,semanticLabel:context.tr('Home')) : Text(
                          context.tr(_labels[i]),
                          style: i == sel
                              ? AgType.ui(13, c.ink, weight: 600)
                              : AgType.ui(
                                  13,
                                  s.hovered ? c.ink : c.ink2,
                                  weight: 450,
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class SearchField extends StatefulWidget {
  const SearchField({super.key});

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  final _controller = TextEditingController();
  late final FocusNode _focus = FocusNode(
    onKeyEvent: (node, e) {
      if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.escape) {
        _controller.clear();
        AppScope.of(context).nav.query.value = '';
        node.unfocus();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
  );
  AppNav? _nav;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nav = AppScope.of(context).nav;
    if (nav != _nav) {
      _nav?.query.removeListener(_sync);
      _nav = nav..query.addListener(_sync);
      SearchFocus.node = _focus;
      _sync();
    }
  }

  void _sync() {
    final q = _nav!.query.value;
    if (_controller.text != q) _controller.text = q;
  }

  @override
  void dispose() {
    _nav?.query.removeListener(_sync);
    if (identical(SearchFocus.node, _focus)) SearchFocus.node = null;
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return LayoutBuilder(builder: (context, constraints) => ListenableBuilder(
      listenable: Listenable.merge([_controller, _focus]),
      builder: (context, _) {
        final hasQuery = _controller.text.isNotEmpty;
        return Container(
          height: Dp.searchH,
          padding: const EdgeInsets.only(left: 9, right: 7),
          decoration: BoxDecoration(
            color: c.pillFill,
            borderRadius: BorderRadius.circular(Dp.searchH / 2),
            border: Border.all(color: _focus.hasFocus ? c.focus : c.rim),
          ),
          child: Row(
            children: [
              AgIcon(AgGlyph.search, color: _focus.hasFocus ? c.ink2 : c.muted, size: 20),
              const SizedBox(width: 5),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _focus.requestFocus,
                  child: Center(
                    child: TextField(
                      controller: _controller,
                      focusNode: _focus,
                      onChanged: (v) => _nav?.query.value = v,
                      onSubmitted: (v) {
                        if(v.trim().isEmpty)return;
                        _focus.unfocus();
                        _nav?.go(BrowseRoute(Destination.discover,name:v.trim()));
                      },
                      cursorHeight: 14,
                      cursorWidth: 1.2,
                      style: AgType.ui(13, c.ink, weight: 500),
                      decoration: InputDecoration(
                        isCollapsed: true,
                        border: InputBorder.none,
                        hintText: context.tr('Search library'),
                        hintStyle: AgType.ui(12, c.muted),
                      ),
                    ),
                  ),
                ),
              ),
              if (hasQuery)
                IconBtn(
                  glyph: AgGlyph.close,
                  color: c.ink2,
                  size: 24,
                  iconSize: 18,
                  semanticLabel: 'Clear search',
                  onTap: () {
                    _nav?.query.value = '';
                    _focus.requestFocus();
                  },
                )
              else if (constraints.maxWidth >= 202 && !_focus.hasFocus)
                Padding(
                  padding: const EdgeInsets.only(left: 6, right: 2),
                  child: Text(context.tr('Ctrl+F'), style: AgType.ui(10, c.muted)),
                ),
            ],
          ),
        );
      },
    ));
  }
}

abstract final class SearchFocus {
  static FocusNode? node;
}

class AvatarButton extends StatelessWidget {
  const AvatarButton({super.key});

  Future<void> _open(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox;
    final overlay = Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final at = box.localToGlobal(
      Offset(box.size.width, box.size.height + 6),
      ancestor: overlay,
    );
    final choice = await showMenu<String>(
      context: context,
      popUpAnimationStyle: MotionScope.menu(context),
      position: RelativeRect.fromLTRB(
        at.dx - AvatarMenu.width,
        at.dy,
        overlay.size.width - at.dx,
        overlay.size.height - at.dy,
      ),
      color: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      constraints: const BoxConstraints.tightFor(width: AvatarMenu.width),
      menuPadding: EdgeInsets.zero,
      shape: const RoundedRectangleBorder(),
      items: const [AvatarMenu()],
    );
    if (!context.mounted) return;
    if (choice == 'logout') await confirmLogout(context);
    if (choice == 'update' && context.mounted) await showUpdateDialog(context);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AgColors.of(context);
    return Interactive(
      onTap: () => _open(context),
      semanticLabel: 'Account',
      builder: (context, s) => FocusRing(
        show: s.focused,
        radius: Dp.avatar / 2,
        child: Container(
          width: Dp.avatar,
          height: Dp.avatar,
          foregroundDecoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: s.hovered ? c.ink2 : c.rim),
          ),
          child: ListenableBuilder(
            listenable: app.session,
            builder: (context, _) {
              final user = app.session.user;
              final url = user?.avatarUrl;
              if (!isDefaultArt(url)) {
                return ArtImage(
                  url: url,
                  size: Dp.avatar,
                  radius: Dp.avatar / 2,
                );
              }
              final name = user?.username ?? '';
              return DecoratedBox(
                decoration: BoxDecoration(
                  color: c.glassTile,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    name.isEmpty ? '' : name[0].toUpperCase(),
                    style: AgType.ui(12, c.ink2, weight: 600),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class AvatarMenu extends PopupMenuEntry<String> {
  const AvatarMenu({super.key});

  static const width = 214.0;
  static const _pad = 6.0;

  @override
  double get height => _pad * 2 + 28 + 3 * 30 + 9 + 28 + 30 + 9 +
      36 * 4 + _hintH + 9 + 22 + 32 + 9 + 32;

  static const _hintH = 30.0;

  @override
  bool represents(String? value) => value == 'logout' || value == 'update';

  @override
  State<AvatarMenu> createState() => _AvatarMenuState();
}

class _AvatarMenuState extends State<AvatarMenu> {
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AgColors.of(context);
    Widget row(double h, Widget child, VoidCallback onTap) => Interactive(
      onTap: onTap,
      builder: (context, s) => AnimatedContainer(
        duration: MotionScope.duration(context, 125),
        curve: Curves.easeOutCubic,
        height: h,
        padding: const EdgeInsets.only(left: 10, right: 8),
        decoration: BoxDecoration(
          color: s.pressed ? c.pressed : s.hovered || s.focused ? c.hover : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: child,
      ),
    );
    Widget line() => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      child: SizedBox(height: 1, child: ColoredBox(color: c.hairline)),
    );
    return FrostedGlass(
      radius: Dp.rMenu,
      padding: const EdgeInsets.symmetric(
        vertical: AvatarMenu._pad,
        horizontal: AvatarMenu._pad,
      ),
      child: ListenableBuilder(
        listenable: Listenable.merge([
          app.theme, app.uiScale, app.translucentWindow, app.tint, app.pulse,
          app.reduceMotion, app.updates,
        ]),
        builder: (context, _) {
          final mode = app.theme.value;
          Widget themeRow(ThemeMode m, String label) => row(
            30,
            Row(
              children: [
                const SizedBox(width: 12),
                Expanded(
                  child: Text(context.tr(label), style: AgType.ui(13, c.ink, weight: 500)),
                ),
                if (mode == m) AgIcon(AgGlyph.check, color: c.ink, size: 16),
              ],
            ),
            () => Profile.theme(app, m),
          );
          Widget toggle(String label, BoolPref pref) => row(
            36,
            Row(
              children: [
                Expanded(
                  child: Text(context.tr(label), style: AgType.ui(13, c.ink, weight: 500)),
                ),
                GlassSwitch(value: pref.value),
              ],
            ),
            () => pref.set(!pref.value),
          );
          Widget heading(String text) => SizedBox(
                height: 28,
                child: Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      context.tr(text),
                      style: AgType.ui(12, c.artist, weight: 600),
                    ),
                  ),
                ),
              );
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heading('Theme'),
              themeRow(ThemeMode.system, 'System'),
              themeRow(ThemeMode.light, 'Light'),
              themeRow(ThemeMode.dark, 'Night'),
              line(),
              heading('UI scale'),
              Container(
                height: 30,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: c.hover,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Row(
                  children: [
                    for (final scale in UiScale.values)
                      Expanded(
                        child: Semantics(
                          selected: app.uiScale.value == scale,
                          child: Interactive(
                            onTap: () => app.uiScale.set(scale),
                            builder: (context, s) {
                              final selected = app.uiScale.value == scale;
                              return AnimatedContainer(
                                duration: MotionScope.duration(context, 125),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: selected || s.pressed ? c.pressed
                                      : s.hovered ? c.hover : Colors.transparent,
                                  borderRadius: BorderRadius.circular(13),
                                  border: Border.all(
                                    color: s.focused ? c.ink : selected ? c.rim : Colors.transparent,
                                  ),
                                ),
                                child: Text(context.tr(scale.label), style: AgType.ui(
                                  12, selected ? c.ink : c.ink2, weight: selected ? 600 : 400,
                                )),
                              );
                            },
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              line(),
              toggle('Transparent background', app.translucentWindow),
              toggle('Tint from cover', app.tint),
              toggle('Pulse to beat', app.pulse),
              row(
                36,
                Row(
                  children: [
                    Expanded(
                      child: Text(context.tr('Less motion'), style: AgType.ui(13, c.ink, weight: 500)),
                    ),
                    GlassSwitch(value: app.reduceMotion.value),
                  ],
                ),
                () => app.reduceMotion.set(!app.reduceMotion.value),
              ),
              SizedBox(
                height: AvatarMenu._hintH,
                child: Padding(
                  padding: const EdgeInsets.only(left: 10, top: 2),
                  child: Text(
                    context.tr('Off automatically if Windows\nreduce animations is on.'),
                    style: AgType.ui(10, c.artist).copyWith(height: 1.3),
                  ),
                ),
              ),
              line(),
              SizedBox(
                height: 22,
                child: Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      context.tr('Version ${app.updates.current.label}'),
                      style: AgType.ui(12, c.artist, weight: 500),
                    ),
                  ),
                ),
              ),
              row(
                32,
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    context.tr(app.updates.offer == null
                        ? 'Check for updates'
                        : 'Version ${app.updates.offer!.version.label} available…'),
                    style: AgType.ui(13, c.ink, weight: 500),
                  ),
                ),
                () => Navigator.of(context).pop('update'),
              ),
              line(),
              row(
                32,
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    context.tr('Log out…'),
                    style: AgType.ui(13, c.ink, weight: 500),
                  ),
                ),
                () => Navigator.of(context).pop('logout'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class GlassSwitch extends StatelessWidget {
  const GlassSwitch({super.key, required this.value});

  final bool value;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return AnimatedContainer(
      duration: MotionScope.duration(context, 175),
      curve: Curves.easeOutCubic,
      width: Dp.switchW,
      height: Dp.switchH,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: value ? c.switchOn : c.switchTrack,
        borderRadius: BorderRadius.circular(Dp.switchH / 2),
        border: Border.all(color: c.switchRim),
      ),
      child: AnimatedAlign(
        duration: MotionScope.duration(context, 175),
        curve: Curves.easeOutCubic,
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: Dp.switchH - 6,
          height: Dp.switchH - 6,
          decoration: BoxDecoration(
            color: value ? c.bg : c.switchKnob,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

class WindowButtons extends StatelessWidget {
  const WindowButtons({super.key, required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AgColors.of(context);
    Widget btn(
      AgGlyph g,
      VoidCallback onTap,
      String tip, {
      bool close = false,
    }) => Interactive(
      onTap: onTap,
      semanticLabel: tip,
      builder: (context, s) {
        final red = close && (s.hovered || s.pressed);
        return Container(
          width: Dp.winBtn,
          height: height,
          color: red
              ? c.closeHover.withValues(alpha: s.pressed ? 0.85 : 1)
              : s.pressed
              ? c.pressed
              : s.hovered
              ? c.hover
              : null,
          alignment: Alignment.center,
          child: AgIcon(g, color: red ? c.closeGlyph : c.ink2, size: 12),
        );
      },
    );
    return ValueListenableBuilder<bool>(
      valueListenable: app.window.maximized,
      builder: (context, max, _) => Row(
        children: [
          btn(AgGlyph.minimize, app.window.minimize, 'Minimize'),
          btn(
            max ? AgGlyph.restore : AgGlyph.maximize,
            app.window.toggleMaximize,
            max ? 'Restore' : 'Maximize',
          ),
          btn(
            AgGlyph.close,
            app.window.hideToTray,
            'Close to tray',
            close: true,
          ),
        ],
      ),
    );
  }
}
