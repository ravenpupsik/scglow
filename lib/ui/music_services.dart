import 'dart:io';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;

import '../app/app_services.dart';
import '../app/ui_state.dart';
import '../core/models.dart';
import '../core/playlist_exchange.dart';
import 'organize.dart';
import 'strings.dart';
import 'theme/tokens.dart';

Future<void> manageMusic(BuildContext context) async {
  final a = AppScope.of(context);
  final lib = a.library;
  final files = lib.sources.files;
  var readable = true;
  try {
    await files.load();
  } catch (_) {
    readable = false;
  }
  if (!context.mounted) return;
  final result = await glassDialog<String>(
    context,
    'Music services',
    (ctx) => ListenableBuilder(
      listenable: lib,
      builder: (ctx, _) {
        final c = AgColors.of(ctx);
        final scanning = lib.local && lib.refreshing;
        Widget source(bool local, IconData icon, String label, String sub) =>
            ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              tileColor: local == lib.local ? c.glassHover : null,
              leading: Icon(icon, color: c.ink),
              title: Text(
                ctx.tr(label),
                style: AgType.ui(15, c.ink, weight: 600),
              ),
              subtitle: Text(sub, style: AgType.ui(12, c.ink2)),
              trailing: Icon(
                local == lib.local
                    ? Icons.check_circle_rounded
                    : Icons.chevron_right_rounded,
                color: local == lib.local ? c.accent : c.muted,
              ),
              onTap: local && !readable
                  ? null
                  : () => Navigator.pop(ctx, local ? 'files' : 'cloud'),
            );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            source(
              false,
              Icons.cloud_outlined,
              'SoundCloud',
              a.session.user?.username ?? ctx.tr('Sign in with SoundCloud'),
            ),
            source(
              true,
              Icons.library_music_outlined,
              'Local music',
              ctx.tr(
                !readable
                    ? 'Could not read folders'
                    : scanning
                    ? 'Scanning folders…'
                    : lib.local && files.roots.isNotEmpty
                    ? '${files.files.length} tracks'
                    : 'On this computer',
              ),
            ),
            const SizedBox(height: 14),
            for (final root in files.roots)
              ListTile(
                dense: true,
                leading: Icon(
                  files.incomplete.contains(root)
                      ? Icons.warning_amber_rounded
                      : Icons.folder_outlined,
                  color: files.incomplete.contains(root) ? c.accent : c.ink2,
                ),
                title: Text(
                  p.basename(root),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  [
                    if (files.incomplete.contains(root))
                      ctx.tr('Some files could not be read')
                    else if (files.folderCount(root) != null && !scanning)
                      ctx.tr('${files.folderCount(root)} tracks'),
                    p.dirname(root),
                  ].join('  ·  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: actionIcon(
                  ctx,
                  Icons.remove_circle_outline,
                  'Remove folder',
                  scanning || !readable
                      ? null
                      : () async {
                          if (!await confirmAction(
                                ctx,
                                'Remove folder',
                                'Files will stay on disk.',
                              ) ||
                              !ctx.mounted) {
                            return;
                          }
                          try {
                            await files.configure(
                              [...files.roots]..remove(root),
                            );
                            if (lib.local) await lib.refresh();
                            if (!lib.local && ctx.mounted) Navigator.pop(ctx);
                          } catch (_) {
                            a.messages.show('Could not save collection');
                          }
                        },
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  onPressed: scanning || !readable
                      ? null
                      : () async {
                          try {
                            final dir = await getDirectoryPath();
                            if (dir == null || !ctx.mounted) return;
                            await files.configure([...files.roots, dir]);
                            if (ctx.mounted) Navigator.pop(ctx, 'scan');
                          } catch (_) {
                            a.messages.show('Could not save collection');
                          }
                        },
                  icon: const Icon(Icons.create_new_folder_outlined),
                  label: Text(ctx.tr('Add folder')),
                ),
                if (lib.local && files.roots.isNotEmpty)
                  TextButton.icon(
                    onPressed: scanning || !readable ? null : lib.refresh,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(ctx.tr('Rescan')),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              ctx.tr('The last selected source opens at startup.'),
              style: AgType.ui(12, c.ink2),
            ),
            const Divider(height: 24),
            Text(
              ctx.tr('Playlist transfer'),
              style: AgType.ui(14, c.ink, weight: 600),
            ),
            const SizedBox(height: 6),
            Text(
              ctx.tr(
                'Import M3U, CSV or JSON into the current library. Only matching tracks are added.',
              ),
              style: AgType.ui(12, c.ink2),
            ),
            TextButton.icon(
              onPressed:
                  lib.collection.ready && !scanning && (!lib.local || readable)
                  ? () => Navigator.pop(ctx, 'import')
                  : null,
              icon: const Icon(Icons.file_open_outlined),
              label: Text(ctx.tr('Import playlist')),
            ),
          ],
        );
      },
    ),
  );
  if (!context.mounted || result == null) return;
  if (result == 'import') {
    await importPlaylist(context);
    return;
  }
  if (result == 'cloud') {
    await a.switchSource(false);
    return;
  }
  if (lib.local) {
    if (result == 'scan') await lib.refresh();
    a.nav.go(const BrowseRoute(Destination.files));
  } else {
    await a.switchSource(true);
  }
}

String _location(AppServices app, Track t) => t.isLocal
    ? app.library.sources.files.files[t.id]?.path ?? ''
    : t.permalinkUrl ?? '';

Future<void> importPlaylist(BuildContext context) async {
  final a = AppScope.of(context);
  final lib = a.library;
  final uid = lib.userId;
  try {
    final file = await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(
          label: 'Playlist',
          extensions: ['m3u', 'm3u8', 'csv', 'json'],
        ),
      ],
    );
    if (file == null || !context.mounted) return;
    if (await file.length() > 8 * 1024 * 1024) throw const FormatException();
    final entries = PlaylistExchange.decode(
      await file.readAsString(),
      p.extension(file.path).substring(1).toLowerCase(),
      p.dirname(file.path),
    );
    final result = PlaylistExchange.match(
      entries,
      lib.allTracks,
      (t) => _location(a, t),
    );
    if (!context.mounted || lib.userId != uid) return;
    final ok = await glassDialog<bool>(
      context,
      'Import playlist',
      (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            p.basenameWithoutExtension(file.name),
            style: AgType.ui(16, AgColors.of(ctx).ink, weight: 600),
          ),
          const SizedBox(height: 14),
          for (final item in [
            ('Matched', result.tracks.length),
            ('Not found', result.missing),
            ('Duplicates', result.duplicates),
          ])
            ListTile(
              dense: true,
              title: Text(ctx.tr(item.$1)),
              trailing: Text(item.$2.toString()),
            ),
          if (result.unmatched.isNotEmpty)
            ExpansionTile(
              title: Text(
                ctx.tr('Unmatched tracks'),
                style: AgType.ui(14, AgColors.of(ctx).ink),
              ),
              children: [
                SizedBox(
                  height: result.unmatched.length.clamp(1, 4) * 62.0,
                  child: ListView.builder(
                    primary: false,
                    itemCount: result.unmatched.length,
                    itemBuilder: (context, index) {
                      final e = result.unmatched[index];
                      return ListTile(
                        dense: true,
                        leading: const Icon(Icons.music_note_outlined),
                        title: Text(
                          e.title.isEmpty ? e.location : e.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: e.artist.isEmpty
                            ? null
                            : Text(
                                e.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                      );
                    },
                  ),
                ),
              ],
            ),
          FilledButton(
            onPressed: result.tracks.isEmpty
                ? null
                : () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('New playlist')),
          ),
        ],
      ),
    );
    if (ok == true &&
        context.mounted &&
        lib.userId == uid &&
        lib.collection.ready) {
      final s = await editShelf(
        context,
        tracks: result.tracks,
        initial: p.basenameWithoutExtension(file.name),
      );
      if (s != null) a.nav.go(BrowseRoute(Destination.shelf, id: s.id));
    }
  } catch (_) {
    a.messages.show('Could not import playlist');
  }
}

Future<void> exportPlaylist(
  BuildContext context,
  String name,
  List<Track> tracks,
) async {
  final a = AppScope.of(context);
  final format = await glassDialog<String>(
    context,
    'Export playlist',
    (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          ctx.tr('Includes file paths or public links. Audio is not copied.'),
        ),
        for (final f in PlaylistExchange.formats)
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: Text(f.toUpperCase()),
            onTap: () => Navigator.pop(ctx, f),
          ),
      ],
    ),
  );
  if (format == null || !context.mounted) return;
  try {
    final data = PlaylistExchange.encode(
      tracks,
      format,
      (t) => _location(a, t),
    );
    final file = await getSaveLocation(
      suggestedName: '${name.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')}.$format',
      acceptedTypeGroups: [
        XTypeGroup(label: format, extensions: [format]),
      ],
    );
    if (file == null) return;
    final target = p.extension(file.path).isEmpty
        ? '${file.path}.$format'
        : file.path;
    if (p.extension(target).toLowerCase() != '.$format' ||
        (target != file.path && await File(target).exists())) {
      throw const FormatException();
    }
    await File(target).writeAsBytes(utf8.encode(data), flush: true);
    a.messages.show('Playlist exported');
  } catch (_) {
    a.messages.show('Could not export playlist');
  }
}
