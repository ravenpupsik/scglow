import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app_services.dart';
import 'app/legacy_data.dart';
import 'core/diag_log.dart';
import 'selftest.dart';
import 'ui/app_root.dart';

void main(List<String> args) {
  runZonedGuarded(
    () => _run(args),
    (error, stack) => DiagLog.error('zone', error, stack),
  );
}

Future<void> _run(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    DiagLog.error('flutter', details.exception, details.stack);
    FlutterError.presentError(details);
  };
  WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
    DiagLog.error('platform', error, stack);
    return true;
  };
  MediaKit.ensureInitialized();
  if (args.contains('--selftest')) return runSelfTest();

  if (Platform.isWindows) {
    await LegacyData.migrate(await getApplicationSupportDirectory());
  }
  final prefs = await SharedPreferences.getInstance();
  final services = await AppServices.create(prefs);
  final files = prefs.getBool('local_source') == true;
  final startup = files ? services.switchSource(true, startup: true) : null;
  runApp(ScglowApp(services: services));
  unawaited(services.window.init());
  try {
    await startup;
    await services.player.restore();
  } catch (_) {}
  if (!files) unawaited(services.session.start());
}
