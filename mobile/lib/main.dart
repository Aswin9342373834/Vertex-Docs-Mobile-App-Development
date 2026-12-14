import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'core/constants/app_colors.dart';
import 'core/services/download_service.dart';
import 'core/services/external_pdf_intent_service.dart';
import 'core/storage/preference_storage.dart';
import 'features/notifications/services/notification_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize external PDF intent bridge (Open With / Share Sheet)
  try {
    await ExternalPdfIntentService.instance.initialize();
  } catch (_) {}

  // Initialize background notification handling. Tapping a download
  // notification opens the saved document.
  try {
    await NotificationService.initialize(
      onNotificationTapped: (payload) async {
        if (payload == null || payload.isEmpty) return;
        try {
          await DownloadService.openFromNotificationPayload(payload);
        } catch (_) {}
      },
    );
    final launchPayload = await NotificationService.getLaunchPayload();
    if (launchPayload != null && launchPayload.isNotEmpty) {
      Future.microtask(
        () => DownloadService.openFromNotificationPayload(launchPayload),
      );
    }
  } catch (_) {}

  // Load persisted theme mode and language to avoid startup flicker
  ThemeMode initialThemeMode = ThemeMode.system;
  Locale initialLocale = const Locale('en');
  try {
    initialThemeMode = await PreferenceStorage.getThemeMode();
    final langCode = await PreferenceStorage.getLanguageCode();
    initialLocale = Locale(langCode);
  } catch (_) {}

  // Set system UI styling matching initial theme mode
  final isDarkInitial = initialThemeMode == ThemeMode.dark;
  SystemChrome.setSystemUIOverlayStyle(
    SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDarkInitial ? Brightness.light : Brightness.dark,
      systemNavigationBarColor: isDarkInitial ? AppColors.darkSurface : AppColors.surfaceWhite,
      systemNavigationBarIconBrightness: isDarkInitial ? Brightness.light : Brightness.dark,
    ),
  );

  runApp(
    VertexDocsApp(
      initialThemeMode: initialThemeMode,
      initialLocale: initialLocale,
    ),
  );
}
