import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'features/auth/data/google_identity.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // The dashboard is a portrait phone layout (it mirrors the web UI's mobile
  // breakpoint), so lock to portrait rather than ship a landscape layout that
  // has not been designed.
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Loaded before the first frame so a user who chose dark last launch never
  // sees a flash of light while the preference is read off disk.
  final themeController = ThemeController();
  await themeController.load();

  SystemChrome.setSystemUIOverlayStyle(
    appSystemOverlayStyle(
      themeController.isDark ? Brightness.dark : Brightness.light,
    ),
  );

  // Firebase (Google sign-in). Never throws: without google-services.json
  // the Google button is just hidden.
  final googleIdentity = await FirebaseGoogleIdentity.start();

  // No permission requests here on purpose - see AppPermissions for why they
  // belong to the feature that needs them, not to app start.
  runApp(
    InsureFlowApp(
      themeController: themeController,
      googleIdentity: googleIdentity,
    ),
  );
}
