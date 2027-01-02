import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_notify/byahe_notify.dart';
import 'package:byahe_web/src/app/app.dart';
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
        pushAppProvider.overrideWithValue(PushApp.web),
        currentAppProvider.overrideWithValue(ByaheApp.web),
        authConfigProvider.overrideWithValue(
          const AuthConfig(
            app: ByaheApp.web,
            tagline: 'Merchant, admin and support portal.',
            signUpAs: AppRole.merchant,
            signUpTitle: 'Apply as a merchant',
          ),
        ),
      ],
      child: const PartnersWebApp(),
    ),
  );
}
