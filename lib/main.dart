import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'assistant.dart';
import 'notification_service.dart';
import 'screens/auth_screen.dart';
import 'screens/user/announcements_screen.dart';
import 'screens/user/location_details.dart';
import 'store.dart';
import 'theme.dart';

/// Lets notification taps open a screen from outside the widget tree.
final navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await dotenv.load(fileName: '.env');
  } catch (_) {
    // No .env: run in local demo mode.
  }
  await Backend.init();
  await NotificationService.init();
  await AiRules.load();

  final container = ProviderContainer();
  NotificationService.onTap = (payload) => _openFromNotification(container, payload);
  runApp(UncontrolledProviderScope(container: container, child: const CampusNavigatorApp()));
}

void _openFromNotification(ProviderContainer container, String payload) {
  final nav = navigatorKey.currentState;
  if (nav == null) return;
  if (payload.startsWith('location:')) {
    final loc = container.read(campusDataProvider).locationById(payload.substring('location:'.length));
    if (loc != null) {
      nav.push(MaterialPageRoute(builder: (_) => LocationDetailsScreen(location: loc)));
    }
  } else if (payload == 'announcements') {
    nav.push(MaterialPageRoute(builder: (_) => const AnnouncementsScreen()));
  }
}

class CampusNavigatorApp extends StatelessWidget {
  const CampusNavigatorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Campus Navigator',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      theme: AppTheme.light,
      home: const AuthGate(),
    );
  }
}


