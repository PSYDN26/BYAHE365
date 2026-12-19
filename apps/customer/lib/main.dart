import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_customer/src/app/app.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final env = AppEnv.fromDefines();
  final status = await initBackend(env);
  runApp(
    ProviderScope(
      overrides: [
        appEnvProvider.overrideWithValue(env),
        backendStatusProvider.overrideWithValue(status),
      ],
      child: const CustomerApp(),
    ),
  );
}
