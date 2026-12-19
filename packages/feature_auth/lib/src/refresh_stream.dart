import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Lets go_router re-run its redirect when a stream (auth state) changes.
class RefreshStream extends ChangeNotifier {
  RefreshStream(Stream<Object?> stream) {
    _sub = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<Object?> _sub;

  @override
  void dispose() {
    unawaited(_sub.cancel());
    super.dispose();
  }
}
