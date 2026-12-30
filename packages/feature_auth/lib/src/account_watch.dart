import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Keeps roles and bans current while the app is open (B365-077). The access
/// token lives 1 hour, so without this a banned person would keep an app that
/// the server already refuses. Put it above the router in every app.
///
/// It also keeps one sign-in per account in each app (B365-095): it claims the
/// app after every sign-in, and logs out with a message when another phone
/// took over.
class AccountWatch extends ConsumerStatefulWidget {
  const AccountWatch({required this.child, super.key});

  final Widget child;

  /// While the app is on screen. Coming back to it checks too, at most once
  /// per [atMost].
  static const every = Duration(minutes: 10);
  static const atMost = Duration(minutes: 1);

  /// How soon to claim again when there was no connection.
  static const claimAgain = Duration(seconds: 20);

  @override
  ConsumerState<AccountWatch> createState() => _AccountWatchState();
}

class _AccountWatchState extends ConsumerState<AccountWatch> {
  Timer? _timer;
  DateTime _last = DateTime.now();
  late final AppLifecycleListener _life;
  StreamSubscription<void>? _refused;
  Timer? _again;

  /// The sign-in on this phone, and the one the server confirmed.
  String? _login;
  String? _claimed;

  /// Shown until the person taps OK.
  DateTime? _replacedAt;

  @override
  void initState() {
    super.initState();
    _start();
    _refused = ref.read(loginRefusedProvider).listen((_) => _leave());
    _life = AppLifecycleListener(
      onHide: () => _timer?.cancel(),
      onShow: () {
        _start();
        unawaited(_claim());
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

  /// Every new session, also after a restart or a new token.
  void _onSession(AuthSession? s) {
    final before = _login;
    _login = s?.loginId;
    if (_login != null) {
      if (_replacedAt != null) setState(() => _replacedAt = null);
      unawaited(_claim());
    } else if (s == null && before != null) {
      unawaited(_explain(before));
    }
  }

  Future<void> _claim() async {
    final login = _login;
    final app = ref.read(currentAppProvider);
    if (login == null || app == null || login == _claimed) return;
    _again?.cancel();
    try {
      final r = await ref.read(authRepositoryProvider).claimLogin(app);
      if (!mounted || login != _login) return;
      _claimed = login;
      if (r == LoginClaim.ended) _leave();
      if (r == LoginClaim.moved) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            key: Key('login-moved'),
            duration: Duration(seconds: 8),
            content: Text(
              'Your account was open on another phone or browser. It is '
              'logged out there now.',
            ),
          ),
        );
      }
    } on Object {
      // No connection: nothing changes until the server answers.
      if (mounted) {
        _again = Timer(AccountWatch.claimAgain, () => unawaited(_claim()));
      }
    }
  }

  /// Another phone took over: log out here. [_onSession] then says why.
  void _leave() {
    final auth = ref.read(authRepositoryProvider);
    if (auth.current == null) return;
    unawaited(auth.signOut().catchError((_) {}));
  }

  Future<void> _explain(String login) async {
    try {
      final at = await ref.read(authRepositoryProvider).loginReplacedAt(login);
      // Logged in again meanwhile: nothing to explain.
      if (at != null && mounted && _login == null) {
        setState(() => _replacedAt = at);
      }
    } on Object {
      // Offline: the log-in page alone is clear enough.
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _again?.cancel();
    unawaited(_refused?.cancel());
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(backendStatusProvider) == BackendStatus.ready) {
      ref.listen(authSessionProvider, (_, next) {
        if (next.hasValue) _onSession(next.value);
      });
    }
    final at = _replacedAt;
    return Stack(
      children: [
        widget.child,
        if (at != null)
          Positioned.fill(
            child: _ReplacedNote(
              at: at,
              onClose: () => setState(() => _replacedAt = null),
            ),
          ),
      ],
    );
  }
}

/// "Logged out on this phone", above every page.
class _ReplacedNote extends StatelessWidget {
  const _ReplacedNote({required this.at, required this.onClose});

  final DateTime at;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Material(
    key: const Key('login-replaced'),
    color: const Color(0x99000000),
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(BSpace.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: BCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'You are logged out here',
                  textAlign: TextAlign.center,
                  style: context.bText(18, weight: FontWeight.w800),
                ),
                const SizedBox(height: BSpace.sm),
                Text(
                  'Your account was opened on another phone or browser on '
                  '${manilaDateTime(at)}. An account can be open on one '
                  'device at a time in this app.',
                  textAlign: TextAlign.center,
                  style: context.bText(
                    14,
                    color: context.colors.s600,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: BSpace.sm),
                Text(
                  'Log in again to use it here. If that was not you, tap '
                  'Forgot password on the log-in page and make a new password.',
                  textAlign: TextAlign.center,
                  style: context.bText(
                    14,
                    color: context.colors.s600,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: BSpace.lg),
                ActionButton(
                  key: const Key('login-replaced-ok'),
                  label: 'OK',
                  onPressed: () async => onClose(),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
