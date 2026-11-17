import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'core/constants/app_colors.dart';
import 'features/notifications/services/notification_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Set system UI styling safely
  try {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        systemNavigationBarColor: AppColors.surfaceWhite,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
    );
  } catch (_) {}

  // Run app immediately so first frame draws without delay
  runApp(const VertexDocsApp());

  // Non-blocking background notification initialization
  unawaited(NotificationService.initialize().catchError((_) {}));
}
