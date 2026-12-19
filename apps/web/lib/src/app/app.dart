import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:byahe_web/src/app/router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Root widget of the Byahe365 Partners.
class PartnersWebApp extends ConsumerWidget {
  const PartnersWebApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final env = ref.watch(appEnvProvider);
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'Byahe365 Partners',
      debugShowCheckedModeBanner: false,
      theme: buildByaheTheme(),
      routerConfig: router,
      builder: (context, child) => StageBanner(
        label: env.isProd ? null : env.stage.name,
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}
