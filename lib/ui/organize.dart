import 'package:flutter/material.dart';

import '../app/app_services.dart';
import '../app/collection.dart';
import '../app/ui_state.dart';
import '../core/models.dart';
import 'theme/tokens.dart';
import 'strings.dart';
import 'motion.dart';
import 'widgets/art_image.dart';

String ruleName(Rule rule) => switch (rule) {
  Rule.manual => 'Manual playlist',
  Rule.recent => 'Latest 50 likes',
  Rule.repeat => 'On repeat',
  Rule.forgotten => 'Not played for 30 days',
  Rule.long => '10 minutes or longer',
  Rule.artist => 'Artist contains',
  Rule.unheard => 'Unplayed likes',
};

Widget actionIcon(
  BuildContext context,
  IconData icon,
  String title,
  VoidCallback? tap, {
  bool active = false,
}) {
  final c = AgColors.of(context);
  return IconButton(
    constraints: const BoxConstraints.tightFor(width: 34, height: 34),
    padding: EdgeInsets.zero,
    visualDensity: VisualDensity.compact,
    icon: Icon(
      icon,
      semanticLabel: context.tr(title),
      size: 19,
      color: tap == null
          ? c.disabled
          : active
          ? c.accent
          : c.ink2,
    ),
    onPressed: tap,
  );
}

Future<T?> glassDialog<T>(
  BuildContext context,
  String title,
  Widget Function(BuildContext ctx) content,
) {
  final c = AgColors.of(context);
  return showDialog<T>(
    context: context,
    animationStyle: MotionScope.menu(context),
    builder: (ctx) => AlertDialog(
      backgroundColor: c.menuFill,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: c.rim),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              ctx.tr(title),
              style: AgType.ui(19, c.ink, weight: 650),
            ),
          ),
          const CloseButton(),
        ],
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(child: content(ctx)),
      ),
    ),
  );
}

Future<bool> confirmAction(
  BuildContext context,
  String title,
  String body,
) async =>
    await glassDialog<bool>(
      context,
      title,
      (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(ctx.tr(body)),
          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(ctx.tr('Cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(ctx.tr(title)),
              ),
            ],
          ),
        ],
      ),
    ) ??
    false;

Future<Shelf?> editShelf(
  BuildContext context, {
  Shelf? shelf,
  List<Track> tracks = const [],
  String initial = '',
  String folder = '',
  Rule rule = Rule.manual,
}) async {
  final app = AppScope.of(context);
  final col = app.library.collection;
  final uid = app.library.userId;
  if (!col.ready) {
    app.messages.show('Library is loading');
    return null;
  }
  var name = shelf?.name ?? initial;
  var group = shelf?.folder ?? folder;
  var description = shelf?.description ?? '';
  var artist = shelf?.artist ?? '';
  var selected = shelf?.rule ?? rule;
  final form = GlobalKey<FormState>();
  final folders = col.folders;
  var revision = 0;
  final ok = await glassDialog<bool>(
    context,
    shelf == null ? 'New playlist' : 'Edit playlist',
    (ctx) => StatefulBuilder(
      builder: (ctx, update) {
        Widget field(
          String label,
          String initial,
          ValueChanged<String> onChanged, {
          bool required = false,
          int max = 72,
        }) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: TextFormField(
            key: ValueKey((label, label == 'Folder' ? revision : 0)),
            initialValue: initial,
            autofocus: label == 'Name',
            onChanged: onChanged,
            maxLength: max,
            validator: (v) => required && (v ?? '').trim().isEmpty
                ? ctx.tr('Required')
                : null,
            decoration: InputDecoration(
              labelText: ctx.tr(label),
              counterText: '',
              filled: true,
              fillColor: AgColors.of(ctx).glassHover,
              border: OutlineInputBorder(
                borderSide: BorderSide.none,
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        );
        return Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              field('Name', name, (v) => name = v, required: true, max: 180),
              if (tracks.isEmpty && (shelf == null || !shelf.manual))
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: DropdownButtonFormField<Rule>(
                    initialValue: selected,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: ctx.tr('Rule')),
                    items: [
                      for (final r in Rule.values)
                        if (shelf == null || r != Rule.manual)
                          DropdownMenuItem(
                            value: r,
                            child: Text(ctx.tr(ruleName(r))),
                          ),
                    ],
                    onChanged: (v) => update(() => selected = v!),
                  ),
                ),
              if (selected == Rule.artist)
                field('Artist', artist, (v) => artist = v, required: true),
              field('Folder', group, (v) => group = v),
              if (folders.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Wrap(
                    children: [
                      for (final s in folders)
                        TextButton(
                          onPressed: () => update(() {
                            group = s;
                            revision++;
                          }),
                          child: Text(s),
                        ),
                    ],
                  ),
                ),
              field(
                'Description',
                description,
                (v) => description = v,
                max: 300,
              ),
              Text(
                ctx.tr('Saved on this computer'),
                style: AgType.ui(12, AgColors.of(ctx).muted),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  if (form.currentState!.validate()) Navigator.pop(ctx, true);
                },
                child: Text(ctx.tr('Save')),
              ),
            ],
          ),
        );
      },
    ),
  );
  if (ok != true || !col.ready || uid != app.library.userId) return null;
  if (shelf == null) {
    return col.create(
      name.trim(),
      rule: selected,
      folder: group.trim(),
      artist: artist.trim(),
      description: description.trim(),
      tracks: tracks,
    );
  }
  shelf
    ..name = name.trim()
    ..folder = group.trim()
    ..description = description.trim()
    ..artist = artist.trim()
    ..rule = selected;
  col.save();
  return shelf;
}

Future<void> addToShelf(
  BuildContext context,
  List<Track> tracks, {
  String initial = '',
}) async {
  final app = AppScope.of(context);
  final col = app.library.collection;
  if (!col.ready) {
    app.messages.show('Library is loading');
    return;
  }
  final shelves = col.shelves.where((s) => s.manual).toList();
  final id = shelves.isEmpty
      ? 0
      : await glassDialog<int>(
          context,
          'Add to playlist',
          (ctx) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.add_circle_outline),
                title: Text(ctx.tr('New playlist')),
                onTap: () => Navigator.pop(ctx, 0),
              ),
              for (final s in shelves)
                ListTile(
                  leading: const Icon(Icons.queue_music),
                  title: Text(s.name),
                  subtitle: s.folder.isEmpty ? null : Text(s.folder),
                  trailing: Text('${s.ids.length}'),
                  onTap: () => Navigator.pop(ctx, s.id),
                ),
            ],
          ),
        );
  if (id == null || !context.mounted) return;
  final s = id == 0
      ? await editShelf(context, tracks: tracks, initial: initial)
      : col.byId(id);
  if (s == null) return;
  final count = id == 0 ? s.ids.length : col.add(s, tracks);
  app.messages.show(
    count == 0 ? 'Already in playlist' : 'Added to playlist',
    action: 'Open',
    onAction: () => app.nav.go(BrowseRoute(Destination.shelf, id: s.id)),
  );
}

Future<void> reorderShelf(BuildContext context, Shelf shelf) async {
  final col = AppScope.of(context).library.collection;
  final ids = [...shelf.ids];
  int? cover = ids.contains(shelf.coverId) ? shelf.coverId : null;
  final ok = await glassDialog<bool>(
    context,
    'Reorder tracks',
    (ctx) => StatefulBuilder(
      builder: (ctx, update) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(ctx.tr('Drag to reorder or select a playlist cover')),
          SizedBox(
            height: 300,
            child: ReorderableListView.builder(
              itemCount: ids.length,
              onReorderItem: (old, next) => update(() {
                final v = ids.removeAt(old);
                ids.insert(next, v);
              }),
              itemBuilder: (ctx, i) {
                final t = col.lookup(ids[i])!;
                return ListTile(
                  key: ValueKey(ids[i]),
                  leading: ArtImage(url: t.artworkUrl, size: 36),
                  title: Text(
                    t.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    t.artistName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  contentPadding: const EdgeInsets.only(right: 42),
                  trailing: t.artworkUrl == null
                      ? null
                      : actionIcon(
                          ctx,
                          cover == t.id ? Icons.image : Icons.image_outlined,
                          'Playlist cover',
                          () =>
                              update(() => cover = cover == t.id ? null : t.id),
                          active: cover == t.id,
                        ),
                );
              },
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('Save')),
          ),
        ],
      ),
    ),
  );
  if (ok == true && col.shelves.contains(shelf)) {
    shelf.coverId = cover;
    shelf.ids
      ..clear()
      ..addAll(ids);
    col.save();
  }
}

Future<void> createLocal(
  BuildContext context, {
  String folder = '',
  Rule rule = Rule.manual,
}) async {
  final app = AppScope.of(context);
  final s = await editShelf(context, folder: folder, rule: rule);
  if (s != null) app.nav.go(BrowseRoute(Destination.shelf, id: s.id));
}
