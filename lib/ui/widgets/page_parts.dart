import '../strings.dart';
import 'package:flutter/services.dart';
import '../organize.dart';
import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../core/errors.dart';
import '../../core/models.dart';
import '../focus_view.dart';
import '../motion.dart';
import '../theme/tokens.dart';
import '../track_panel.dart';
import 'buttons.dart';
import 'glass.dart';
import 'icons.dart';
import 'interactive.dart';
import 'track_menu.dart';
import 'track_row.dart';

class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key, required this.title, this.count, this.trailing,
    this.libraryStyle = false, this.literalTitle = false,
  });

  final String title;
  final String? count;
  final Widget? trailing;
  final bool libraryStyle;
  final bool literalTitle;

  static const contentTop = Dp.titleRow;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    final heading = Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Flexible(
          child: Text(literalTitle ? title : context.tr(title),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AgType.ui(22, c.ink, weight: libraryStyle ? 650 : 600)),
        ),
        if (count != null) ...[
          const SizedBox(width: 10),
          Text(count!, style: AgType.tnum(libraryStyle ? 15 : 20, c.ink2, weight: 500)),
        ],
      ],
    );
    if (libraryStyle) {
      return FocusChrome(
        layer: FocusChromeLayer.actions,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Dp.hPad, 8, Dp.hPad, 10),
          child: LayoutBuilder(builder: (context, box) {
            if (trailing != null && box.maxWidth < 450) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [heading, const SizedBox(height: 9), trailing!],
              );
            }
            return Row(children: [
              Expanded(child: heading),
              if (trailing != null) ...[const SizedBox(width: 12), trailing!],
            ]);
          }),
        ),
      );
    }
    return FocusChrome(
      layer: FocusChromeLayer.actions,
      child: SizedBox(
      height: contentTop,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Dp.hPad, 10, Dp.hPad, 6),
        child: Row(
          children: [
            Expanded(child: heading),
            if (trailing != null) ...[const SizedBox(width: 12), trailing!],
          ],
        ),
      ),
    ),
    );
  }
}

class EmptyMessage extends StatelessWidget {
  const EmptyMessage({
    super.key,
    required this.title,
    required this.body,
    this.onRetry,
  });

  final String title;
  final String body;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return Center(
      child: Padding(
        padding: EdgeInsets.only(bottom: onRetry != null ? 40 : 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(context.tr(title), style: AgType.ui(26, c.ink, weight: 600)),
            const SizedBox(height: 10),
            Text(context.tr(body),
                textAlign: TextAlign.center, style: AgType.ui(13, c.ink2)),
            if (onRetry != null) ...[
              const SizedBox(height: 22),
              PrimaryButton(label: 'Retry', onTap: onRetry, width: 120),
            ],
          ],
        ),
      ),
    );
  }
}

class GlassMenuItem<T> {
  const GlassMenuItem(this.value, this.label,
      {this.enabled = true, this.checked = false});

  final T value;
  final String label;
  final bool enabled;
  final bool checked;
}

Future<T?> showGlassMenu<T>(
  BuildContext context, {
  required RelativeRect position,
  required List<GlassMenuItem<T>> items,
  double width = 168,
}) {
  return showMenu<T>(
    context: context,
    popUpAnimationStyle: MotionScope.menu(context),
    position: position,
    color: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    shadowColor: Colors.transparent,
    elevation: 0,
    constraints: BoxConstraints.tightFor(width: width),
    menuPadding: EdgeInsets.zero,
    shape: const RoundedRectangleBorder(),
    items: [_GlassMenuPanel<T>(items)],
  );
}

class _GlassMenuPanel<T> extends PopupMenuEntry<T> {
  const _GlassMenuPanel(this.items);

  final List<GlassMenuItem<T>> items;

  @override
  double get height => items.length * rowH + 16;

  static const rowH = 30.0;

  @override
  bool represents(T? value) => items.any((i) => i.value == value);

  @override
  State<_GlassMenuPanel<T>> createState() => _GlassMenuPanelState<T>();
}

class _GlassMenuPanelState<T> extends State<_GlassMenuPanel<T>> {
  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return FrostedGlass(
      radius: Dp.rSortMenu,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final it in widget.items)
            Interactive(
              enabled: it.enabled,
              onTap: () => Navigator.of(context).pop<T>(it.value),
              builder: (context, s) => AnimatedContainer(
                duration: MotionScope.duration(context, 125),
                curve: Curves.easeOutCubic,
                height: _GlassMenuPanel.rowH,
                padding: const EdgeInsets.only(left: 6, right: 4),
                decoration: BoxDecoration(
                  color: it.checked || (it.enabled && (s.hovered || s.focused))
                      ? (s.pressed ? c.pressed : c.hover)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(context.tr(it.label),
                          style: AgType.ui(12, it.enabled ? c.ink : c.disabled,
                              weight: 500)),
                    ),
                    if (it.checked) AgIcon(AgGlyph.check, color: c.ink, size: 16),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class TrackListView extends StatefulWidget {
  const TrackListView({
    super.key,
    required this.tracks,
    this.skeletons = 0,
    this.controller,
    this.skeletonOpacity,
    this.libraryStyle = false,
    this.onRemove,
    this.selection,
  });

  final List<Track> tracks;
  final void Function(Set<int>)? onRemove;
  final ValueNotifier<bool>? selection;
  final int skeletons;
  final ScrollController? controller;
  final double? skeletonOpacity;
  final bool libraryStyle;

  @override
  State<TrackListView> createState() => _TrackListViewState();
}

class _TrackListViewState extends State<TrackListView> {
  final selected=<int>{};
  int? anchor;
  bool get selecting=>selected.isNotEmpty||widget.selection?.value==true;
  void finish(){
    if(!mounted)return;
    setState((){selected.clear();anchor=null;});
    widget.selection?.value=false;
  }
  void choose(int i){
    final tracks=widget.tracks;
    setState((){
      final from=tracks.indexWhere((t)=>t.id==anchor);
      if(HardwareKeyboard.instance.isShiftPressed && from>=0){
        for(var j=from<i?from:i;j<=(from>i?from:i);j++){selected.add(tracks[j].id);}
      }else{
        anchor=tracks[i].id;
        if(!selected.add(anchor!))selected.remove(anchor);
      }
    });
  }
  @override
  void didUpdateWidget(TrackListView old){
    super.didUpdateWidget(old);
    if(selected.isNotEmpty && widget.tracks!=old.tracks){
      selected.retainAll(widget.tracks.map((t)=>t.id).toSet());
    }
  }
  ScrollController? _own;

  ScrollController get _scroll =>
      widget.controller ?? (_own ??= ScrollController());
  double get _rowHeight => widget.libraryStyle ? Dp.libraryRow : Dp.row;

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  void _jump(int i) {
    final s = _scroll;
    if (!s.hasClients) return;
    final view = s.position.viewportDimension;
    final target = (Dp.cardPadY + i * _rowHeight - (view - _rowHeight) / 2)
        .clamp(0.0, s.position.maxScrollExtent);
    if (MotionScope.reduced(context)) {
      s.jumpTo(target);
    } else {
      s.animateTo(target, duration: Dp.panelAnim, curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    if(widget.selection==null)return withSelection(context);
    return ListenableBuilder(listenable:widget.selection!,builder:(context,_)=>withSelection(context));
  }
  Widget withSelection(BuildContext context){
    final app=AppScope.of(context);
    final list=_list(context);
    if(widget.selection == null && !selecting)return list;
    final chosen=selecting ? widget.tracks.where((t)=>selected.contains(t.id)).toList() : <Track>[];
    return Column(children:[
      if(selecting) Padding(padding:const EdgeInsets.symmetric(horizontal:Dp.hPad,vertical:4),child:Row(children:[
        actionIcon(context,Icons.close,'Cancel',finish),
        Text('${chosen.length} / ${widget.tracks.length}',style:AgType.ui(13,AgColors.of(context).ink)),
        const Spacer(),
        actionIcon(context,Icons.select_all,'Select all',()=>setState(()=>selected.addAll(widget.tracks.map((t)=>t.id)))),
        actionIcon(context,Icons.playlist_add,'Add to queue',chosen.isEmpty?null:(){
          if (!app.player.addManyToQueue(chosen)) {
            app.messages.show('Nothing playable here');
          }
          finish();
        }),
        actionIcon(context,Icons.library_add_outlined,'Add to playlist',chosen.isEmpty?null:()async{await addToShelf(context,chosen);finish();}),
        if(widget.onRemove!=null)actionIcon(context,Icons.remove_circle_outline,'Remove from playlist',chosen.isEmpty?null:(){
          widget.onRemove!({...selected});finish();
        }),
      ])),
      Expanded(child:list),
    ]);
  }
  Widget _list(BuildContext context) {
    final app = AppScope.of(context);
    final tracks = widget.tracks;
    final skeletons = widget.skeletons;
    final n = tracks.length;
    final rows = n + skeletons;
    final rowHeight = _rowHeight;
    final contentH = rows * rowHeight + Dp.cardPadY * 2 + 2;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Dp.hPad, 0, Dp.hPad, 20),
      child: ListenableBuilder(
        listenable: Listenable.merge([app.player, app.library]),
        builder: (context, _) {
          final playingId = app.player.current?.id;
          final playingAt =
              playingId == null ? -1 : tracks.indexWhere((t) => t.id == playingId);
          final listBody = TrackMenuGroup(
              child: ListView.builder(
                controller: _scroll,
                itemExtent: rowHeight,
                itemCount: n + skeletons,
                padding: EdgeInsets.only(
                    top: Dp.cardPadY, bottom: GroupCard.bottomPad(context)),
                itemBuilder: (context, i) {
                  if (i >= n) {
                    return SkeletonRows(
                      count: 1,
                      opacity: widget.skeletonOpacity,
                      libraryStyle: widget.libraryStyle,
                    );
                  }
                  final t = tracks[i];
                  final un = app.library.unavailableOf(t);
                  return TrackRow(
                    key: ValueKey(t.id),
                    selected:selected.contains(t.id),
                    selecting:selecting,
                    track: t,
                    playing: t.id == playingId,
                    liked: app.library.isLiked(t),
                    unavailable: un,
                    preview: un == null && t.isPreviewOnly,
                    libraryStyle: widget.libraryStyle,
                    showLine: i < n - 1 || skeletons > 0,
                    edge: i == 0 || (i == n - 1 && skeletons == 0),
                    onTap: () {
                      if(selecting||HardwareKeyboard.instance.isControlPressed||HardwareKeyboard.instance.isShiftPressed){choose(i);return;}
                      if (un == null) playRow(app, tracks, i);
                    },
                    onLike: () => app.library.toggleLike(t),
                  );
                },
              ),
          );
          final list = GroupCard(contentHeight: contentH, child: listBody);
          if (widget.libraryStyle) {
            return _libraryCard(context, listBody, contentH, playingAt);
          }
          if (playingAt < 0) return list;
          return LayoutBuilder(builder: (context, box) {
            final h = contentH < box.maxHeight ? contentH : box.maxHeight;
            final anim = PanelScope.of(context);
            Widget jump(double t) {
              var shift = 0.0;
              final size = MediaQuery.sizeOf(context);
              final g = PanelGeo(size, t);
              if (g.overlay && t > 0) {
                final cardRight = (size.width + box.maxWidth) / 2;
                shift = (cardRight - (g.panelLeft - 12)).clamp(0.0, box.maxWidth);
              }
              return Positioned(
                right: 6 + shift,
                top: h - 10 - 30,
                child: JumpToCurrent(onTap: () => _jump(playingAt)),
              );
            }

            return Stack(
              children: [
                Positioned.fill(child: list),
                if (anim == null)
                  jump(0)
                else
                  AnimatedBuilder(
                    animation: anim,
                    builder: (context, _) => Stack(
                      clipBehavior: Clip.none,
                      children: [jump(anim.value)],
                    ),
                  ),
              ],
            );
          });
        },
      ),
    );
  }

  Widget _libraryCard(BuildContext context, Widget list, double contentH, int playingAt) {
    final c = AgColors.of(context);
    final panel = PanelScope.of(context);
    final scroll = _scroll;
    return LayoutBuilder(builder: (context, box) => ListenableBuilder(
      listenable: Listenable.merge([scroll, panel]),
      child: list,
      builder: (context, list) {
        const footerH = 40.0;
        final top = Dp.cardPadY + playingAt * _rowHeight;
        final offset = scroll.hasClients ? scroll.offset : 0.0;
        final canScroll = contentH > box.maxHeight + 0.5;
        final visibleEnd = offset + box.maxHeight - Dp.fadeH;
        final showJump = canScroll && playingAt >= 0 &&
            (top + _rowHeight <= offset || top >= visibleEnd);
        final screen = MediaQuery.sizeOf(context);
        final geo = PanelGeo(screen, panel?.value ?? 0);
        final cardRight = (screen.width + box.maxWidth) / 2;
        final shift = geo.overlay && (panel?.value ?? 0) > 0
            ? (cardRight - geo.panelLeft + 8).clamp(0.0, (box.maxWidth - 165).clamp(0.0, box.maxWidth))
            : 0.0;
        return GroupCard(
          contentHeight: contentH + (showJump ? footerH : 0),
          radius: 19,
          footer: showJump
              ? Container(
                  height: footerH,
                  alignment: Alignment.centerRight,
                  padding: EdgeInsets.only(right: 9 + shift),
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: c.hairline))),
                  child: JumpToCurrent(onTap: () => _jump(playingAt)),
                )
              : const SizedBox.shrink(),
          child: list!,
        );
      },
    ));
  }
}

Future<void> refreshWithFeedback(AppServices app) async {
  await app.library.refresh();
  final e = app.library.error;
  if (e != null) {
    app.messages.show(friendlyError(e),
        action: 'Retry', onAction: () => refreshWithFeedback(app));
  }
}
