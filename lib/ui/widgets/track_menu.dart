import '../strings.dart';
import '../organize.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_services.dart';
import '../../app/ui_state.dart';
import '../../core/models.dart';
import '../../platform/open_url.dart';
import '../cover_scene.dart';
import '../motion.dart';
import '../theme/tokens.dart';
import 'art_image.dart';
import 'glass.dart';
import 'interactive.dart';

class TrackMenuGroup extends StatefulWidget {
  const TrackMenuGroup({super.key, required this.child});

  final Widget child;

  @override
  State<TrackMenuGroup> createState() => _TrackMenuGroupState();
}

class _TrackMenuGroupState extends State<TrackMenuGroup> {
  final _selected = ValueNotifier<Object?>(null);

  @override
  void dispose() {
    _selected.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _Selection(notifier: _selected, owner: this, child: widget.child);
}

class _Selection extends InheritedNotifier<ValueNotifier<Object?>> {
  const _Selection({
    required super.notifier,
    required this.owner,
    required super.child,
  });

  final _TrackMenuGroupState owner;
}

class TrackMenuRow extends StatefulWidget {
  const TrackMenuRow({
    super.key,
    required this.track,
    required this.builder,
    this.inset = 0,
  });

  final Track track;
  final Widget Function(void Function(Offset) openMenu) builder;
  final double inset;

  @override
  State<TrackMenuRow> createState() => _TrackMenuRowState();
}

class _TrackMenuRowState extends State<TrackMenuRow> {
  Object? _openFor;
  Color? _coverTint;

  Future<void> _open(Offset at, _Selection? group) async {
    if (_openFor != null || group?.notifier?.value != null) return;
    final track = widget.track;
    final art = CoverSceneScope.maybeOf(context)?.art.value;
    final token = (this, track.id);
    setState(() {
      _openFor = token;
      _coverTint = art?.url == track.artworkUrl ? art?.dominant : null;
    });
    final selection = group?.notifier;
    selection?.value = token;
    await _showTrackMenu(
      context,
      at,
      track,
      onClose: () {
        if (group?.owner.mounted ?? false) selection!.value = null;
        if (mounted) setState(() => _openFor = null);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final group = context.dependOnInheritedWidgetOfExactType<_Selection>();
    final selected = _openFor == (this, widget.track.id);
    final dimmed = !selected && group?.notifier?.value != null;
    final c = AgColors.of(context);
    final duration = MotionScope.duration(context, 185);
    final rim = c.ink.withValues(alpha: c.isNight ? 0.27 : 0.18);
    final tint = _coverTint;
    return AnimatedOpacity(
      opacity: dimmed ? 0.88 : 1,
      curve: Curves.easeOutCubic,
      duration: duration,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          widget.builder((at) => _open(at, group)),
          Positioned.fill(
            left: widget.inset,
            right: widget.inset,
            child: IgnorePointer(
              child: AnimatedContainer(
                duration: duration,
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  color: c.ink.withValues(alpha: selected ? 0.055 : 0),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: !selected
                        ? Colors.transparent
                        : tint == null
                        ? rim
                        : Color.lerp(rim, tint.withValues(alpha: rim.a), 0.18)!,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _Action { next, queue, like, details, soundCloud, copy, save, artist }

Future<void> _showTrackMenu(
  BuildContext context,
  Offset at,
  Track track, {
  required VoidCallback onClose,
}) async {
  final app = AppScope.of(context);
  final blocked = app.library.unavailableOf(track) != null;
  final liked = app.library.isLiked(track);
  final uri = Uri.tryParse(track.permalinkUrl?.trim() ?? '');
  final link =
      uri != null &&
          (uri.scheme == 'https' || uri.scheme == 'http') &&
          uri.host.isNotEmpty
      ? uri.toString()
      : null;
  final navigator = Navigator.of(context);
  final overlay = navigator.overlay!.context.findRenderObject()! as RenderBox;
  final local = overlay.globalToLocal(at);
  final menu = _TrackMenu(
    track: track,
    blocked: blocked,
    liked: liked,
    hasLink: link != null,
  );
  const edge = 8.0;
  final left = local.dx + _TrackMenu.width <= overlay.size.width - edge
      ? local.dx
      : local.dx - _TrackMenu.width;
  final top = local.dy + menu.height <= overlay.size.height - edge
      ? local.dy
      : local.dy - menu.height;
  final choice = await showMenu<_Action>(
    context: context,
    position: RelativeRect.fromSize(
      Rect.fromLTWH(left, top, _TrackMenu.width, menu.height),
      overlay.size,
    ),
    constraints: const BoxConstraints.tightFor(width: _TrackMenu.width),
    menuPadding: EdgeInsets.zero,
    color: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    requestFocus: true,
    popUpAnimationStyle: MotionScope.menu(context),
    items: [menu],
  ).whenComplete(onClose);
  switch (choice) {
    case _Action.save:
      if(context.mounted)await addToShelf(context,[track]);
    case _Action.artist:
      app.focus.exit();
      app.panel.close();
      app.nav.go(BrowseRoute(Destination.artist,name:track.artistName,url:track.uploaderUrl));
    case _Action.next:
      app.player.playNext(track);
    case _Action.queue:
      app.player.addToQueue(track);
    case _Action.like:
      await app.library.toggleLike(track);
    case _Action.details:
      app.nav.go(TrackRoute(track));
    case _Action.soundCloud:
      await openExternalUrl(link!);
    case _Action.copy:
      try {
        await Clipboard.setData(ClipboardData(text: link!));
        app.messages.show('Link copied');
      } on PlatformException {
        app.messages.show('Could not copy link');
      }
    case null:
      break;
  }
}

class _TrackMenu extends PopupMenuEntry<_Action> {
  const _TrackMenu({
    required this.track,
    required this.blocked,
    required this.liked,
    required this.hasLink,
  });

  final Track track;
  final bool blocked;
  final bool liked;
  final bool hasLink;

  static const width = 240.0;

  @override
  double get height => 69 + (hasLink ? 8 : 6) * 34;

  @override
  bool represents(_Action? value) => false;

  @override
  State<_TrackMenu> createState() => _TrackMenuState();
}

class _TrackMenuState extends State<_TrackMenu> {
  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    final track = widget.track;
    Widget item(
      _Action action,
      String label,
      IconData icon, {
      bool enabled = true,
    }) {
      return Interactive(
        enabled: enabled,
        onTap: () => Navigator.of(context).pop(action),
        builder: (context, s) {
          final highlighted = enabled && (s.hovered || s.focused);
          return AnimatedContainer(
            duration: MotionScope.duration(context, 125),
            curve: Curves.easeOutCubic,
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(
              color: s.pressed
                  ? c.pressed
                  : highlighted
                  ? c.hover
                  : Colors.transparent,
              border: Border.all(
                color: highlighted ? c.rim : Colors.transparent,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(icon, size: 16, color: enabled ? c.ink2 : c.disabled),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    context.tr(label),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AgType.ui(
                      12,
                      enabled ? c.ink : c.disabled,
                      weight: 500,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    }

    final divider = Divider(
      height: 5,
      thickness: 1,
      indent: 4,
      endIndent: 4,
      color: c.hairline,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        boxShadow: c.menuShadows,
      ),
      child: FrostedGlass(
        radius: 14,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Shortcuts(
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.arrowDown): NextFocusIntent(),
            SingleActivator(LogicalKeyboardKey.arrowUp): PreviousFocusIntent(),
          },
          child: FocusTraversalGroup(
            policy: WidgetOrderTraversalPolicy(),
            child: Focus(
              autofocus: true,
              skipTraversal: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: 42,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      children: [
                        ArtImage(url: track.artworkUrl, size: 28, radius: 6),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AgType.ui(13, c.ink, weight: 650),
                              ),
                              Text(
                                track.artistName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AgType.ui(11, c.ink2),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  divider,
                  item(
                    _Action.next,
                    'Play next',
                    Icons.playlist_play,
                    enabled: !widget.blocked,
                  ),
                  item(
                    _Action.queue,
                    'Add to queue',
                    Icons.playlist_add,
                    enabled: !widget.blocked,
                  ),
                  divider,
                  item(
                    _Action.like,
                    widget.liked ? 'Unlike' : 'Like',
                    widget.liked ? Icons.favorite : Icons.favorite_border,
                  ),
                  divider,
                  item(
                    _Action.details,
                    'Open track page',
                    Icons.article_outlined,
                  ),
                  item(_Action.save,'Add to playlist',Icons.library_add_outlined),
                  item(_Action.artist,'View artist',Icons.person_outline),
                  if (widget.hasLink) ...[
                    item(
                      _Action.soundCloud,
                      'Open in SoundCloud',
                      Icons.open_in_new,
                    ),
                    item(_Action.copy, 'Copy link', Icons.link),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
