import 'strings.dart';
import 'settings.dart';
import 'experience.dart';
import 'sleep_dialog.dart';
import 'music_services.dart';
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
          final searchWidth = (centeredTabs - searchRight - 12).clamp(
            w < 620 ? 96.0 : 120.0,
            Dp.searchW,
          );
          final tabsLeft = centeredTabs.clamp(
            0.0,
            (w - searchRight - searchWidth - Dp.tabsW - 12).clamp(0.0, w),
          );
          return Stack(
            children: [
              const Positioned.fill(child: DragZone()),
              if (w >= 790)
                const Positioned(
                  left: 20,
                  top: 0,
                  bottom: 0,
                  child: FocusChrome(
                    layer: FocusChromeLayer.brand,
                    child: Center(child: _SourceSwitch()),
                  ),
                ),
              Positioned(
                left: tabsLeft,
                top: (Dp.topBar - Dp.tabsH) / 2,
                child: const FocusChrome(
                  layer: FocusChromeLayer.tabs,
                  child: NavTabs(),
                ),
              ),
              Positioned(
                right: searchRight,
                top: (Dp.topBar - Dp.searchH) / 2,
                width: searchWidth,
                child: const FocusChrome(
                  layer: FocusChromeLayer.brand,
                  child: SearchField(),
                ),
              ),
              Positioned(
                right: avR + Dp.avatar + 4,
                top: (Dp.topBar - 36) / 2,
                child: FocusChrome(
                  layer: FocusChromeLayer.brand,
                  child: SettingsButton(),
                ),
              ),
              const Positioned(
                right: avR,
                top: (Dp.topBar - Dp.avatar) / 2,
                child: FocusChrome(
                  layer: FocusChromeLayer.brand,
                  child: AvatarButton(),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SourceSwitch extends StatelessWidget{
 const _SourceSwitch();
 @override
 Widget build(BuildContext context){
 final local=AppScope.of(context).library.local;
 final c=AgColors.of(context);
 return Interactive(semanticLabel:'Music services',onTap:()=>manageMusic(context),builder:(ctx,s)=>FocusRing(show:s.focused,child:Row(mainAxisSize:MainAxisSize.min,children:[
 const Wordmark(),const SizedBox(width:8),
 Icon(local?Icons.folder_open_rounded:Icons.cloud_outlined,size:16,color:s.hovered?c.ink:c.ink2),
 Icon(Icons.expand_more_rounded,size:14,color:c.ink2)])));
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

  static const _tabs = [
    (Section.home, 'Home', Icons.home_rounded, BrowseRoute(Destination.home)),
    (Section.likes, 'Likes', Icons.favorite_rounded, LikesRoute()),
    (
      Section.playlists,
      'Playlists',
      Icons.library_music_rounded,
      PlaylistsRoute(),
    ),
    (Section.queue, 'Queue', Icons.queue_music_rounded, QueueRoute()),
  ];

  @override
  Widget build(BuildContext context) {
    final nav = AppScope.of(context).nav;
    final c = AgColors.of(context);
    final duration = MotionScope.duration(context, 215);
    return Container(
      width: Dp.tabsW,
      height: Dp.tabsH,
      padding: const EdgeInsets.all(2),
      decoration: c.card(fill: c.pillFill, radius: Dp.tabsH / 2),
      child: ListenableBuilder(
        listenable: nav,
        builder: (context, _) {
          final selected = _tabs.indexWhere((tab) => tab.$1 == nav.section);
          const weights = [66, 58, 90, 68];
          final offset = weights.take(selected).fold(0, (a, b) => a + b);
          final center = offset + weights[selected] / 2;
          const indicator = 42.0;
          return Stack(
            fit: StackFit.expand,
            children: [
              AnimatedAlign(
                duration: duration,
                curve: Curves.easeOutCubic,
                alignment: Alignment(
                  2 * (center - indicator / 2) / (Dp.tabsW - 6 - indicator) - 1,
                  0,
                ),
                child: Container(
                  width: indicator,
                  height: Dp.tabsH - 6,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color.alphaBlend(
                          Colors.white.withValues(alpha: c.isNight ? .16 : .55),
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
              Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, tab) in _tabs.indexed)
                    Expanded(
                      flex: weights[i],
                      child: Semantics(
                        selected: i == selected,
                        child: Interactive(
                          semanticLabel: i == selected ? tab.$2 : null,
                          onTap: () => nav.go(tab.$4),
                          builder: (context, s) => FocusRing(
                            show: s.focused,
                            radius: Dp.tabsH / 2,
                            child: Center(
                              child: AnimatedSwitcher(
                                duration: duration,
                                switchInCurve: Curves.easeOutCubic,
                                child: i == selected
                                    ? Icon(tab.$3, size: 19, color: c.ink)
                                    : FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          context.tr(tab.$2),
                                          maxLines: 1,
                                          style: AgType.ui(
                                            13,
                                            s.hovered ? c.ink : c.ink2,
                                            weight: 450,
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
            ],
          );
        },
      ),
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
    return LayoutBuilder(
      builder: (context, constraints) => ListenableBuilder(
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
                AgIcon(
                  AgGlyph.search,
                  color: _focus.hasFocus ? c.ink2 : c.muted,
                  size: 20,
                ),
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
                          if (v.trim().isEmpty) return;
                          _focus.unfocus();
                          _nav?.go(
                            BrowseRoute(Destination.discover, name: v.trim()),
                          );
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
                    child: Text(
                      context.tr('Ctrl+F'),
                      style: AgType.ui(10, c.muted),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

abstract final class SearchFocus {
  static FocusNode? node;
}

class AvatarButton extends StatelessWidget {
  const AvatarButton({super.key});

  Future<void> _open(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox;
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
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
    if(choice=='services')return manageMusic(context);
    if(choice=='commands')return showCommands(context);
    if(choice=='moments')return showMoments(context);
    if(choice=='sleep')return showSleepTimer(context);
    if (choice == 'settings') showSettings(context);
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
              if(app.library.local)return Icon(Icons.library_music_rounded,size:17,color:c.ink);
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

  static const width = 238.0;
  @override
  double get height => 2 * 8 + 42 + 32 + 2 * 9 + 7 * 36;
  @override
  bool represents(String? value) =>
      const {'settings', 'update', 'logout'}.contains(value);
  @override
  State<AvatarMenu> createState() => _AvatarMenuState();
}

class _AvatarMenuState extends State<AvatarMenu> {
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AgColors.of(context);
    final duration = MotionScope.duration(context, 130);
    Widget action(String id, IconData icon, String label) => Interactive(
      onTap: () => Navigator.of(context).pop(id),
      builder: (context, s) => AnimatedContainer(
        height: 36,
        duration: duration,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: s.pressed
              ? c.pressed
              : s.hovered || s.focused
              ? c.hover
              : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          children: [
            Icon(icon, color: c.ink2, size: 17),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                context.tr(label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AgType.ui(13, c.ink, weight: 500),
              ),
            ),
          ],
        ),
      ),
    );
    final divider = Divider(height: 9, thickness: 1, color: c.hairline);
    return FrostedGlass(
      radius: Dp.rMenu,
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 42,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      app.library.local?context.tr('Local music'):app.session.user?.username ?? context.tr('Account'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AgType.ui(14, c.ink, weight: 650),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'v${app.updates.current.label}',
                    style: AgType.ui(11, c.artist),
                  ),
                ],
              ),
            ),
          ),
          ListenableBuilder(
            listenable: app.theme,
            builder: (context, _) => Container(
              height: 32,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: c.hover,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final mode in ThemeMode.values)
                    Expanded(
                      child: Semantics(
                        selected: app.theme.value == mode,
                        child: Interactive(
                          onTap: () => Profile.theme(app, mode),
                          builder: (context, s) {
                            final active = app.theme.value == mode;
                            return AnimatedContainer(
                              duration: duration,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: active || s.pressed
                                    ? c.pressed
                                    : s.hovered
                                    ? c.hover
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: s.focused
                                      ? c.ink
                                      : active
                                      ? c.rim
                                      : Colors.transparent,
                                ),
                              ),
                              child: Text(
                                context.tr(themeLabels[mode.index]),
                                style: AgType.ui(
                                  12,
                                  active ? c.ink : c.ink2,
                                  weight: active ? 600 : 450,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          divider,
          action('settings', Icons.settings_outlined, 'Settings'),
          action('commands',Icons.keyboard_command_key_rounded,'Command Palette'),
          action('moments',Icons.bookmarks_outlined,'Favorite moments'),
          action('sleep', Icons.bedtime_outlined, 'Sleep timer'),
          action('services', Icons.library_music_outlined, 'Music services'),
          ListenableBuilder(
            listenable: app.updates,
            builder: (context, _) => action(
              'update',
              Icons.system_update_alt_rounded,
              app.updates.offer == null
                  ? 'Check for updates'
                  : 'Version ${app.updates.offer!.version.label} available…',
            ),
          ),
          divider,
          if(!app.library.local)action('logout', Icons.logout_rounded, 'Log out…'),
        ],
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
