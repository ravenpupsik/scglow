import '../strings.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../app/app_services.dart';
import '../../core/diag_log.dart';
import '../../core/web_session.dart';
import '../shell.dart';
import '../theme/tokens.dart';
import '../widgets/buttons.dart';

enum LoginKind { signIn, changed, expired }

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.kind});

  final LoginKind kind;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _web = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return WindowFrame(
      child: Column(
        children: [
          const LoginBar(),
          Expanded(
            child: _web && app.web != null
                ? SignInWebView(
                    web: app.web!,
                    onCancel: () => setState(() => _web = false),
                    onToken: (t) async {
                      await app.session.onSignedIn(t);
                    },
                  )
                : _Message(
                    kind: widget.kind,
                    status: app.session.changedStatus,
                    onPrimary: widget.kind == LoginKind.changed
                        ? app.session.start
                        : () => setState(() => _web = true),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.kind, required this.onPrimary, this.status});

  final LoginKind kind;
  final VoidCallback onPrimary;
  final int? status;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return LayoutBuilder(builder: (context, box) {
      final top = ((box.maxHeight + Dp.loginBar) * 0.275 - Dp.loginBar)
          .clamp(24.0, 400.0);
      Widget at(double y, Widget child) =>
          Positioned(top: top + y, left: 0, right: 0, child: Center(child: child));
      final children = <Widget>[
        at(-9, Text('scglow', style: AgType.doto(44, c.ink))),
        at(62, Text(context.tr('Your music, in one place.'),
            style: AgType.ui(14, c.ink2))),
      ];
      if (kind == LoginKind.signIn) {
        children.addAll([
          at(130, PrimaryButton(
              label: 'Sign in with SoundCloud',
              height: 44,
              fontSize: 14,
              onTap: onPrimary)),
          at(193, Text(
            context.tr('Opens a SoundCloud window to sign in. The token stays on this computer.'),
            style: AgType.ui(12, c.muted),
          )),
        ]);
      } else {
        final changed = kind == LoginKind.changed;
        children.addAll([
          at(110, Container(width: 80, height: 1, color: c.winLine)),
          at(135, Text(
              context.tr(changed
                  ? 'SoundCloud changed something${status == null ? '' : '  ·  $status'}'
                  : 'Session expired'),
              style: AgType.ui(24, c.ink, weight: 600))),
          at(181, Text(
            context.tr(changed
                ? 'The usual sign-in path is unavailable. Nothing on this computer was lost.'
                : 'Sign in again to keep playing. Your likes on this computer are still here.'),
            style: AgType.ui(13, c.ink2),
          )),
          at(224, changed
              ? PrimaryButton(
                  label: 'Retry', width: 140, height: 40, onTap: onPrimary)
              : PrimaryButton(
                  label: 'Sign in again',
                  height: 44,
                  fontSize: 14,
                  onTap: onPrimary)),
        ]);
      }
      children.add(at(kind==LoginKind.signIn?235:280,TextButton.icon(
        icon:const Icon(Icons.folder_open_rounded),label:Text(context.tr('Local music')),
        onPressed:()=>AppScope.of(context).switchSource(true))));
      return Stack(children: children);
    });
  }
}

class SignInWebView extends StatefulWidget {
  const SignInWebView({
    super.key,
    required this.web,
    required this.onToken,
    required this.onCancel,
  });

  final WebSession web;
  final Future<void> Function(String token) onToken;
  final VoidCallback onCancel;

  @override
  State<SignInWebView> createState() => _SignInWebViewState();
}

enum _Edge { none, starting, waiting, restoring, busy }

class _SignInWebViewState extends State<SignInWebView> {
  InAppWebViewController? _controller;
  Timer? _poll;
  bool _done = false;
  String? _error;
  String? _note;
  _Edge _edge = _Edge.none;
  Process? _edgeProcess;
  int _run = 0;
  int _view = 0;

  @override
  void initState() {
    super.initState();
    _startPoll();
  }

  void _startPoll() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => _checkToken());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _run++;
    final edge = _edgeProcess;
    _edgeProcess = null;
    if (_edge != _Edge.none) {
      final web = widget.web;
      unawaited(() async {
        edge?.kill();
        await web.closeProfileEdge();
        for (var i = 0; i < 4; i++) {
          if (await web.reattach()) return;
        }
      }());
    }
    super.dispose();
  }

  Future<void> _checkToken() async {
    if (_done || _edge != _Edge.none) return;
    String? token;
    try {
      token = await widget.web.readOAuthToken();
    } catch (_) {}
    if (token == null && _controller != null) {
      try {
        final cookie =
            await _controller!.evaluateJavascript(source: 'document.cookie');
        token = WebSession.tokenFromDocumentCookie(cookie?.toString());
      } catch (_) {}
    }
    if (token == null || _done || _edge != _Edge.none || !mounted) return;
    _done = true;
    _poll?.cancel();
    await widget.onToken(token);
  }

  void _log(String event, String? url) =>
      DiagLog.write('auth: $event ${WebSession.logUrl(url)}');

  // Google refuses embedded browsers, so its sign-in runs in a real Edge window
  // on the same profile; the session cookie is read back once that window is gone.
  Future<void> _toEdge(String url) async {
    if (_edge != _Edge.none || _done || !mounted) return;
    final run = ++_run;
    _log('handing to Edge', url);
    _poll?.cancel();
    final ctl = _controller;
    _controller = null;
    try {
      await ctl?.stopLoading();
    } catch (_) {}
    setState(() {
      _edge = _Edge.starting;
      _note = null;
    });
    await WidgetsBinding.instance.endOfFrame;
    final free = await widget.web.releaseForBrowser();
    if (run != _run) return;
    if (!free) {
      setState(() => _edge = _Edge.busy);
      return;
    }
    final p = await widget.web.openInEdge(url);
    if (run != _run) {
      p?.kill();
      return;
    }
    if (p != null) {
      unawaited(p.exitCode.then((code) => DiagLog.write('auth: Edge launcher exited, code $code')));
    }
    final owned =
        p != null && await widget.web.waitProfileOwned(const Duration(seconds: 10));
    if (run != _run) return;
    if (!owned) {
      DiagLog.write('auth: Edge did not take the profile, start failed');
      p?.kill();
      await _restore(run, note: 'Microsoft Edge could not be started for Google sign-in.');
      return;
    }
    _edgeProcess = p;
    setState(() => _edge = _Edge.waiting);
    await widget.web.waitProfileClosed(() => run != _run || !mounted);
    if (run != _run || !mounted) return;
    _edgeProcess = null;
    DiagLog.write('auth: Edge window closed, profile free');
    setState(() => _edge = _Edge.restoring);
    if (!await widget.web.reattach()) {
      if (run != _run || !mounted) return;
      setState(() => _edge = _Edge.busy);
      return;
    }
    if (run != _run || !mounted) return;
    String? token;
    try {
      token = await widget.web.readOAuthToken();
    } catch (_) {}
    DiagLog.write('auth: token after Edge ${token == null ? 'missing' : 'found'}');
    if (token != null) {
      _done = true;
      await widget.onToken(token);
      return;
    }
    await _restore(run,
        note: 'Sign-in in Edge did not finish. Try again or use another option.');
  }

  // Back to the in-app sign-in, but only once the environment is really raised.
  Future<void> _restore(int run, {String? note}) async {
    final ok = await widget.web.reattach();
    if (run != _run || !mounted) return;
    if (!ok) {
      setState(() => _edge = _Edge.busy);
      return;
    }
    setState(() {
      _edge = _Edge.none;
      _note = note;
      _view++;
    });
    _startPoll();
  }

  // Cancel and Retry: end only our Edge when asked, then attach only if free.
  Future<void> _leaveEdge({required bool close}) async {
    final run = ++_run;
    final p = _edgeProcess;
    _edgeProcess = null;
    DiagLog.write('auth: ${close ? 'Cancel' : 'Retry'}, '
        '${close ? 'closing the sign-in Edge' : 'checking the profile'}');
    setState(() => _edge = _Edge.restoring);
    if (close) {
      p?.kill();
      await widget.web.closeProfileEdge();
    }
    await _restore(run);
  }

  void _onCancel() {
    switch (_edge) {
      case _Edge.none:
        widget.onCancel();
      case _Edge.waiting:
      case _Edge.busy:
        unawaited(_leaveEdge(close: true));
      case _Edge.starting:
      case _Edge.restoring:
        break;
    }
  }

  Widget _edgeMessage(AgColors c) {
    if (_edge == _Edge.busy) {
      return Container(
        color: c.bg,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(context.tr('The sign-in profile is still in use'),
                textAlign: TextAlign.center,
                style: AgType.ui(22, c.ink, weight: 600)),
            const SizedBox(height: 10),
            Text(
              context.tr('A Microsoft Edge window opened by scglow has not released the '
              'sign-in data yet. Close it, then press Retry.'),
              textAlign: TextAlign.center,
              style: AgType.ui(13, c.ink2),
            ),
            const SizedBox(height: 22),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PrimaryButton(
                    label: 'Retry',
                    width: 120,
                    onTap: () => unawaited(_leaveEdge(close: false))),
                const SizedBox(width: 12),
                SecondaryButton(label: 'Cancel', height: 36, onTap: _onCancel),
              ],
            ),
          ],
        ),
      );
    }
    final (title, body) = switch (_edge) {
      _Edge.waiting => (
          'Finish signing in in Microsoft Edge',
          'Google sign-in opened in a Microsoft Edge window. Sign in there, '
              'then close that Edge window. scglow continues when it closes.',
        ),
      _Edge.restoring => ('Finishing sign-in…', ''),
      _ => ('Opening Microsoft Edge…', ''),
    };
    return Container(
      color: c.bg,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(context.tr(title),
              textAlign: TextAlign.center,
              style: AgType.ui(22, c.ink, weight: 600)),
          if (body.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(context.tr(body), textAlign: TextAlign.center, style: AgType.ui(13, c.ink2)),
            const SizedBox(height: 6),
            Text(context.tr('Cancel closes that window and returns to the SoundCloud sign-in here.'),
                textAlign: TextAlign.center, style: AgType.ui(12, c.muted)),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return Column(
      children: [
        Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: Dp.hPad),
          decoration: BoxDecoration(
            color: c.glass,
            border: Border(bottom: BorderSide(color: c.hairline)),
          ),
          child: Row(
            children: [
              Text(context.tr('Sign in with SoundCloud'), style: AgType.ui(13, c.ink2, weight: 500)),
              const SizedBox(width: 16),
              if (_note != null && _edge == _Edge.none)
                Expanded(
                  child: Text(context.tr(_note!),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AgType.ui(12, c.muted)),
                )
              else
                const Spacer(),
              const SizedBox(width: 12),
              SecondaryButton(
                  label: 'Cancel', height: 28, fontSize: 12, onTap: _onCancel),
            ],
          ),
        ),
        Expanded(
          child: _edge != _Edge.none
              ? _edgeMessage(c)
              : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(context.tr('No connection'), style: AgType.ui(26, c.ink, weight: 600)),
                      const SizedBox(height: 10),
                      Text(context.tr(_error!), style: AgType.ui(13, c.ink2)),
                      const SizedBox(height: 22),
                      PrimaryButton(
                        label: 'Retry',
                        width: 120,
                        onTap: () => setState(() => _error = null),
                      ),
                    ],
                  ),
                )
              : InAppWebView(
                  key: ValueKey('sign-in-$_view'),
                  webViewEnvironment: widget.web.environment,
                  initialUrlRequest: URLRequest(url: WebSession.signInUrl),
                  onWebViewCreated: (ctl) => _controller = ctl,
                  onLoadStart: (ctl, url) {
                    final u = url?.toString();
                    _log('loadStart', u);
                    if (WebSession.isGoogleSignIn(u)) unawaited(_toEdge(u!));
                  },
                  onLoadStop: (ctl, url) {
                    _log('loadStop', url?.toString());
                    _checkToken();
                  },
                  onUpdateVisitedHistory: (ctl, url, _) {
                    final u = url?.toString();
                    _log('visited', u);
                    if (WebSession.isGoogleSignIn(u)) {
                      unawaited(_toEdge(u!));
                    } else {
                      _checkToken();
                    }
                  },
                  onCreateWindow: (ctl, action) async {
                    final u = action.request.url?.toString();
                    _log('createWindow', u);
                    if (!WebSession.isGoogleSignIn(u)) return false;
                    unawaited(_toEdge(u!));
                    return true;
                  },
                  onReceivedError: (_, request, error) {
                    DiagLog.write('auth: error ${WebSession.logUrl(request.url.toString())} '
                        'main=${request.isForMainFrame} ${error.type} ${error.description}');
                    if (request.isForMainFrame == true &&
                        _edge == _Edge.none &&
                        mounted) {
                      setState(() => _error = 'Could not open SoundCloud.');
                    }
                  },
                ),
        ),
      ],
    );
  }
}
