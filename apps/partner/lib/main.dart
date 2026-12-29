import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_notify/byahe_notify.dart';
import 'package:byahe_partner/src/app/app.dart';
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
        pushAppProvider.overrideWithValue(PushApp.partner),
        currentAppProvider.overrideWithValue(ByaheApp.partner),
        authConfigProvider.overrideWithValue(
          const AuthConfig(
            app: ByaheApp.partner,
            tagline: 'Deliver with Byahe365.',
            signUpAs: AppRole.deliveryRider,
            signUpTitle: 'Apply as a rider',
          ),
        ),
      ],
      child: const PartnerApp(),
    ),
  );
}
