import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_customer/src/app/app.dart';
import 'package:byahe_notify/byahe_notify.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final env = AppEnv.fromDefines();
  final status = await initBackend(env);
  runApp(
    ProviderScope(
      retry: retryUnlessRefused,
      overrides: [
        appEnvProvider.overrideWithValue(env),
        backendStatusProvider.overrideWithValue(status),
        pushAppProvider.overrideWithValue(PushApp.customer),
        currentAppProvider.overrideWithValue(ByaheApp.customer),
        authConfigProvider.overrideWithValue(
          const AuthConfig(
            app: ByaheApp.customer,
            tagline: 'Food, parcels and pasalubong around Oriental Mindoro.',
          ),
        ),
      ],
      child: const CustomerApp(),
    ),
  );
}
