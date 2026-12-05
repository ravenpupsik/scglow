import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:path_provider/path_provider.dart';

import 'diag_log.dart';
import 'sc_api.dart';
import 'window_close.dart';

class WebToken {
  const WebToken(this.value, {this.expires});

  final String value;
  final DateTime? expires;
}

class WebSession implements WebWriter {
  WebViewEnvironment? environment;

  String? _dataDir;
  bool _released = false;

  HeadlessInAppWebView? _headless;
  InAppWebViewController? _page;
  WebUri? _pageUrl;
  Timer? _idle;
  Future<void> _queue = Future.value();

  static final _lightUrl = WebUri('https://soundcloud.com/robots.txt');

  static final soundCloudUrl = WebUri('https://soundcloud.com');
  static final signInUrl = WebUri('https://soundcloud.com/signin');

  Future<void> init() async {
    if (!Platform.isWindows) return;
    final dir = await getApplicationSupportDirectory();
    _dataDir = '${dir.path}${Platform.pathSeparator}webview';
    environment = await WebViewEnvironment.create(
      settings: WebViewEnvironmentSettings(userDataFolder: _dataDir),
    );
    _released = false;
  }

  CookieManager get _cookies =>
      CookieManager.instance(webViewEnvironment: environment);

  // True while the WebView2 profile is handed to a real Edge window.
  bool get released => _released;

  // WebView2 keeps its Chromium profile in EBWebView inside the user data
  // folder; this is the --user-data-dir that Edge has to use to share it.
  String? get browserProfileDir => _dataDir == null
      ? null
      : '$_dataDir${Platform.pathSeparator}EBWebView';

  File? get _lockFile {
    final dir = browserProfileDir;
    return dir == null ? null : File('$dir${Platform.pathSeparator}lockfile');
  }

  // True when a command line starts msedge.exe on exactly this profile folder.
  static bool commandLineUsesDir(String commandLine, String dir) {
    final text = commandLine.replaceAll('"', '').toLowerCase();
    var folder = dir.toLowerCase();
    while (folder.endsWith('\\')) {
      folder = folder.substring(0, folder.length - 1);
    }
    final needle = '--user-data-dir=$folder';
    var at = text.indexOf(needle);
    while (at >= 0) {
      final end = at + needle.length;
      if (end == text.length) return true;
      var next = text[end];
      var rest = end + 1;
      if (next == '\\') {
        if (rest == text.length) return true;
        next = text[rest];
        rest++;
      }
      if (next == ' ' && (rest == text.length || '-/h'.contains(text[rest]))) {
        return true;
      }
      at = text.indexOf(needle, end);
    }
    return false;
  }

  // Process ids of msedge.exe started with this profile folder, nothing else.
  // Null when the process list could not be read. Used only when closing the
  // window; waiting never spawns a process.
  Future<List<int>?> profileEdgePids() async {
    final dir = browserProfileDir;
    if (dir == null || !Platform.isWindows) return const [];
    const script = '[Console]::OutputEncoding=[Text.Encoding]::UTF8; '
        'Get-CimInstance Win32_Process | Where-Object { \$_.Name -eq \'msedge.exe\' } '
        '| ForEach-Object { \'\' + \$_.ProcessId + [char]9 + \$_.CommandLine }';
    try {
      final r = await Process.run(
        'powershell.exe',
        const [
          '-NoProfile',
          '-NonInteractive',
          '-WindowStyle',
          'Hidden',
          '-Command',
          script,
        ],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(const Duration(seconds: 20));
      if (r.exitCode != 0) {
        DiagLog.write('auth: process list failed, code ${r.exitCode}');
        return null;
      }
      final pids = <int>[];
      for (final line in '${r.stdout}'.split('\n')) {
        final tab = line.indexOf('\t');
        if (tab <= 0) continue;
        final pid = int.tryParse(line.substring(0, tab).trim());
        if (pid != null && commandLineUsesDir(line.substring(tab + 1), dir)) {
          pids.add(pid);
        }
      }
      return pids;
    } catch (e) {
      DiagLog.write('auth: process list failed: ${e.runtimeType}');
      return null;
    }
  }

  // The profile is in use while its lockfile exists. The lockfile is only ever
  // read, never deleted.
  Future<bool> profileInUse() async {
    final lock = _lockFile;
    return lock == null || await lock.exists();
  }

  Future<bool> waitProfileFree([Duration limit = const Duration(seconds: 15)]) async {
    final until = DateTime.now().add(limit);
    while (await profileInUse()) {
      if (DateTime.now().isAfter(until)) return false;
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    return true;
  }

  // After launching Edge: true once the lockfile shows that a browser owns the profile.
  Future<bool> waitProfileOwned(Duration grace) async {
    final until = DateTime.now().add(grace);
    while (!await profileInUse()) {
      if (DateTime.now().isAfter(until)) return false;
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    return true;
  }

  // Returns once the lockfile is gone, or when stop() says so.
  Future<void> waitProfileClosed(bool Function() stop) async {
    while (!stop() && await profileInUse()) {
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }

  Future<bool> _lockGoneWithin(Duration limit) async {
    final until = DateTime.now().add(limit);
    while (await profileInUse()) {
      if (DateTime.now().isAfter(until)) return false;
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    return true;
  }

  // Closes the Edge window of this profile: WM_CLOSE to the top-level windows
  // of its processes first, then Process.killPid for what is left. Only PIDs
  // whose command line has our --user-data-dir are touched.
  Future<void> closeProfileEdge() async {
    if (!Platform.isWindows) return;
    final pids = await profileEdgePids();
    if (pids == null || pids.isEmpty) {
      DiagLog.write('auth: no Edge process of the sign-in profile found');
      return;
    }
    final windows = postWindowClose(pids.toSet());
    DiagLog.write('auth: asked ${pids.length} Edge process(es) to close '
        '($windows window(s))');
    if (await _lockGoneWithin(const Duration(seconds: 5))) return;
    final left = await profileEdgePids() ?? pids;
    if (left.isEmpty) {
      await _lockGoneWithin(const Duration(seconds: 10));
      return;
    }
    DiagLog.write('auth: ending ${left.length} Edge process(es) of the sign-in profile');
    for (final pid in left) {
      Process.killPid(pid);
    }
    await _lockGoneWithin(const Duration(seconds: 10));
  }

  // Closes the headless page and disposes the environment so that a real
  // Edge can open the same profile. Returns false if the profile stays busy.
  Future<bool> releaseForBrowser() async {
    if (!Platform.isWindows) return false;
    _released = true;
    _idle?.cancel();
    await _queue;
    await _close();
    final env = environment;
    environment = null;
    try {
      await env?.dispose();
    } catch (_) {}
    final free = await waitProfileFree();
    DiagLog.write('auth: WebView2 environment disposed, profile '
        '${free ? 'free' : 'still in use'}');
    return free;
  }

  Future<bool>? _reattaching;

  // Raises the environment only when the profile is free; false means it is
  // still in use and no environment was created.
  Future<bool> reattach() => _reattaching ??= _reattachNow().whenComplete(() {
        _reattaching = null;
      });

  Future<bool> _reattachNow() async {
    if (!_released) return true;
    if (!await waitProfileFree()) {
      DiagLog.write('auth: profile still in use, not attaching');
      return false;
    }
    await init();
    DiagLog.write('auth: WebView2 environment raised again');
    return true;
  }

  static Future<String?> findEdge() async {
    final env = Platform.environment;
    for (final key in const ['ProgramFiles(x86)', 'ProgramFiles', 'LOCALAPPDATA']) {
      final root = env[key];
      if (root == null || root.isEmpty) continue;
      final path = '$root\\Microsoft\\Edge\\Application\\msedge.exe';
      if (await File(path).exists()) return path;
    }
    for (final hive in const ['HKCU', 'HKLM']) {
      try {
        final r = await Process.run('reg', [
          'query',
          '$hive\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\App Paths\\msedge.exe',
          '/ve',
        ]);
        final m = RegExp(r'REG_SZ\s+(.*msedge\.exe)', caseSensitive: false)
            .firstMatch('${r.stdout}');
        final path = m?.group(1)?.trim();
        if (path != null && await File(path).exists()) return path;
      } catch (_) {}
    }
    return null;
  }

  // Starts a separate Edge on the WebView2 profile. Call releaseForBrowser
  // first. The returned process may only be a launcher stub that exits at once.
  Future<Process?> openInEdge(String url) async {
    final dir = browserProfileDir;
    final exe = await findEdge();
    if (dir == null || exe == null) {
      DiagLog.write('auth: Edge ${exe == null ? 'not found' : 'has no profile dir'}');
      return null;
    }
    try {
      final p = await Process.start(exe, [
        '--user-data-dir=$dir',
        '--new-window',
        '--no-first-run',
        '--no-default-browser-check',
        url,
      ]);
      p.stdout.drain<void>();
      p.stderr.drain<void>();
      DiagLog.write('auth: Edge started, pid ${p.pid}');
      return p;
    } catch (e) {
      DiagLog.write('auth: Edge failed to start: $e');
      return null;
    }
  }

  // Host and path only: query strings on the way back can carry auth codes.
  static String logUrl(String? url) {
    final u = url == null ? null : Uri.tryParse(url);
    if (u == null || !u.hasScheme) return url ?? 'null';
    final keys = u.queryParameters.keys.join(',');
    return '${u.scheme}://${u.host}${u.path}${keys.isEmpty ? '' : ' ?$keys'}';
  }

  static bool isGoogleSignIn(String? url) {
    final u = url == null ? null : Uri.tryParse(url);
    return u != null && u.host.toLowerCase() == 'accounts.google.com';
  }

  Future<String?> readOAuthToken() async {
    if (_released) return null;
    final cookie =
        await _cookies.getCookie(url: soundCloudUrl, name: 'oauth_token');
    final value = cookie?.value?.toString();
    return (value == null || value.isEmpty) ? null : value;
  }

  // Opens the full site so its scripts can refresh the session, then reads the oauth_token cookie.
  Future<WebToken?> loadSiteToken() {
    final run = _queue.then((_) => _loadSiteTokenNow());
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<WebToken?> _loadSiteTokenNow() async {
    _idle?.cancel();
    try {
      await _close();
      await _open(soundCloudUrl);
      await Future<void>.delayed(const Duration(seconds: 3));
      final cookie =
          await _cookies.getCookie(url: soundCloudUrl, name: 'oauth_token');
      final value = cookie?.value?.toString();
      if (value == null || value.isEmpty) return null;
      return WebToken(value, expires: cookieExpiry(cookie?.expiresDate));
    } catch (_) {
      return null;
    } finally {
      _idle = Timer(const Duration(minutes: 3), () => unawaited(_close()));
    }
  }

  // WebView2 reports cookie expiry in seconds, other platforms in milliseconds.
  static DateTime? cookieExpiry(int? raw) {
    if (raw == null || raw <= 0) return null;
    final ms = raw < 100000000000 ? raw * 1000 : raw;
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  static String? tokenFromDocumentCookie(String? documentCookie) {
    if (documentCookie == null) return null;
    for (final part in documentCookie.split(';')) {
      final kv = part.trim().split('=');
      if (kv.length >= 2 && kv.first == 'oauth_token' && kv[1].isNotEmpty) {
        return kv.sublist(1).join('=');
      }
    }
    return null;
  }

  static const _googleBlockSigns = [
    'disallowed_useragent',
    '/signin/rejected',
    'this browser or app may not be secure',
    'браузер или приложение могут быть небезопасными',
  ];

  // Google refuses sign-in inside embedded browsers; detect its block page by URL or page text.
  static bool isGoogleEmbedBlock(String? url, [String? pageText]) {
    final u = url == null ? null : Uri.tryParse(url);
    if (u == null || u.host.toLowerCase() != 'accounts.google.com') return false;
    final hay = '${url!.toLowerCase()}\n${(pageText ?? '').toLowerCase()}';
    return _googleBlockSigns.any(hay.contains);
  }

  Future<String?> readBotCookie() async {
    if (_released) return null;
    final cookie =
        await _cookies.getCookie(url: soundCloudUrl, name: 'datadome');
    final value = cookie?.value?.toString();
    return (value == null || value.isEmpty) ? null : value;
  }

  @override
  Future<WebWriteResult> write(String method, Uri url, String token) {
    final run = _queue.then((_) => _writeNow(method, url, token));
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<WebWriteResult> _writeNow(
      String method, Uri url, String token) async {
    _idle?.cancel();
    try {
      var r = await _fetchFrom(_lightUrl, method, url, token);
      if (r.status == 403) {
        DiagLog.write('$method ${url.path} webview 403 on light page, '
            'retrying from the full site');
        r = await _fetchFrom(soundCloudUrl, method, url, token);
      }
      return r;
    } finally {
      _idle = Timer(const Duration(minutes: 3), () => unawaited(_close()));
    }
  }

  // Loads the light page once so DataDome can set a fresh cookie; returns whether one is present.
  Future<bool> warmUp() {
    final run = _queue.then((_) => _warmUpNow());
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<bool> _warmUpNow() async {
    _idle?.cancel();
    try {
      await _close();
      await _open(_lightUrl);
      return await readBotCookie() != null;
    } catch (_) {
      return false;
    } finally {
      _idle = Timer(const Duration(minutes: 3), () => unawaited(_close()));
    }
  }

  static const _fetchJs = '''
const headers = {'Accept': 'application/json', 'Authorization': 'OAuth ' + token};
const m = document.cookie.match(/(?:^|;\\s*)datadome=([^;]+)/);
if (m) headers['X-Datadome-ClientId'] = m[1];
try {
  const r = await fetch(url, {method: method, headers: headers, credentials: 'include', mode: 'cors'});
  const body = await r.text();
  return {status: r.status, body: body.slice(0, 300)};
} catch (e) {
  return {status: 0, body: String(e)};
}
''';

  Future<WebWriteResult> _fetchFrom(
      WebUri page, String method, Uri url, String token) async {
    final c = await _open(page);
    final res = await c.callAsyncJavaScript(
      functionBody: _fetchJs,
      arguments: {'method': method, 'url': url.toString(), 'token': token},
    ).timeout(const Duration(seconds: 25));
    final value = res?.value;
    if (value is Map) {
      final status = value['status'];
      return WebWriteResult(
        status is num ? status.toInt() : 0,
        (value['body'] ?? '').toString(),
      );
    }
    return WebWriteResult(0, res?.error ?? 'no result');
  }

  Future<InAppWebViewController> _open(WebUri url) async {
    if (_released) throw StateError('profile is open in Edge');
    final current = _page;
    if (current != null && _pageUrl == url) return current;
    await _close();
    final loaded = Completer<InAppWebViewController>();
    final view = HeadlessInAppWebView(
      webViewEnvironment: environment,
      initialSize: const Size(1024, 768),
      initialUrlRequest: URLRequest(url: url),
      initialSettings: InAppWebViewSettings(
        mediaPlaybackRequiresUserGesture: true,
        isInspectable: false,
      ),
      onLoadStop: (c, _) {
        if (!loaded.isCompleted) loaded.complete(c);
      },
      onReceivedError: (c, request, error) {
        if ((request.isForMainFrame ?? true) && !loaded.isCompleted) {
          loaded.completeError(StateError('page load failed'));
        }
      },
    );
    _headless = view;
    await view.run();
    try {
      final c = await loaded.future.timeout(const Duration(seconds: 30));
      _page = c;
      _pageUrl = url;
      return c;
    } catch (_) {
      await _close();
      rethrow;
    }
  }

  Future<void> _close() async {
    final view = _headless;
    _headless = null;
    _page = null;
    _pageUrl = null;
    try {
      await view?.dispose();
    } catch (_) {}
  }

  Future<void> clearCookies() async {
    if (_released) return;
    await _close();
    try {
      await _cookies.deleteAllCookies();
    } catch (_) {}
  }
}
