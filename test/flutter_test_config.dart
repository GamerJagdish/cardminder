import 'dart:async';

import 'package:cardminder/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// Loads the bundled fonts once per test file, before any test runs.
///
/// google_fonts loads fonts in the background. When a load finishes, the
/// engine tells all text to lay out again. If that lands after a test ends,
/// the test fails with "An animation is still running". Loading the fonts
/// first, like the app does at startup, means no load finishes mid-test.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  // Building both themes requests every font the app uses.
  AppTheme.lightTheme;
  AppTheme.darkTheme;
  await GoogleFonts.pendingFonts();

  await testMain();
}
