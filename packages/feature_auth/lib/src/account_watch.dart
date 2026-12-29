import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Keeps roles and bans current while the app is open (B365-077). The access
/// token lives 1 hour, so without this a banned person would keep an app that
/// the server already refuses. Put it above the router in every app.
class AccountWatch extends ConsumerStatefulWidget {
  const AccountWatch({required this.child, super.key});

  final Widget child;

  /// While the app is on screen. Coming back to it checks too, at most once
  /// per [atMost].
  static const every = Duration(minutes: 10);
  static const atMost = Duration(minutes: 1);

  @override
  ConsumerState<AccountWatch> createState() => _AccountWatchState();
}

class _AccountWatchState extends ConsumerState<AccountWatch> {
  Timer? _timer;
  DateTime _last = DateTime.now();
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    _start();
    _life = AppLifecycleListener(
      onHide: () => _timer?.cancel(),
      onShow: () {
        _start();
        if (DateTime.now().difference(_last) >= AccountWatch.atMost) _check();
      },
    );
  }

  void _start() {
    _timer?.cancel();
    _timer = Timer.periodic(AccountWatch.every, (_) => _check());
  }

  void _check() {
    if (ref.read(backendStatusProvider) != BackendStatus.ready) return;
    final auth = ref.read(authRepositoryProvider);
    if (auth.current == null) return;
    _last = DateTime.now();
    // Offline: the next check tries again.
    unawaited(auth.refreshSession().catchError((_) {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
