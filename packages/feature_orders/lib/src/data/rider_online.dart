import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener, immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where the online rider's location comes from. Tests use a fake.
final riderLocationSourceProvider = Provider<LocationSource>(
  (ref) => const DeviceLocationSource(),
);

@immutable
class RiderOnlineState {
  const RiderOnlineState({
    this.online = false,
    this.checking = false,
    this.busy = false,
    this.problem,
    this.settingsKind,
  });

  final bool online;

  /// Asking the server if the rider left the switch on.
  final bool checking;

  /// The rider just used the switch; wait for the answer.
  final bool busy;
  final String? problem;

  /// Set when only the phone settings can fix [problem].
  final LocationProblemKind? settingsKind;
}

enum _Beat {
  sent,

  /// Weak signal or no GPS fix: try again later, the rider stays online.
  retry,

  /// Location is off or blocked, or the server says no.
  stopped,
}

/// The rider's online status (B365-055). It lives above the tabs, so changing
/// tabs never turns it off, and it asks the server after an app restart. It
/// changes to offline only when the rider switches it off or cannot be online
/// (location off or blocked, not a rider any more).
///
/// Location is read only while the app is on screen (Play's foreground-only
/// location rule). When the app is hidden the timer stops; after a while the
/// server sends no new jobs. Coming back sends the location at once.
class RiderOnline extends Notifier<RiderOnlineState> {
  /// How often the location is sent while online.
  static const every = Duration(seconds: 60);

  /// How soon to ask again when the server cannot be reached at app start.
  static const recheck = Duration(seconds: 10);

  Timer? _timer;

  /// Goes up on every change by the rider or a new sign-in, so a slow older
  /// answer never overwrites a newer choice.
  int _turn = 0;

  @override
  RiderOnlineState build() {
    final user = ref.watch(authSessionProvider.select((s) => s.value?.userId));
    final life = AppLifecycleListener(
      onHide: () => _timer?.cancel(),
      onShow: _resume,
    );
    _turn++;
    ref.onDispose(() {
      _timer?.cancel();
      life.dispose();
    });
    if (user == null) return const RiderOnlineState();
    final turn = _turn;
    unawaited(Future.microtask(() => _restore(turn)));
    return const RiderOnlineState(checking: true);
  }

  bool _current(int turn) => ref.mounted && turn == _turn;

  void _resume() {
    if (state.checking) {
      unawaited(_restore(_turn));
    } else if (state.online && !state.busy) {
      unawaited(_keepOnline(_turn));
    }
  }

  Future<void> _restore(int turn) async {
    if (!_current(turn)) return;
    _timer?.cancel();
    final bool online;
    try {
      online = await ref.read(orderRepositoryProvider).riderIsOnline();
    } on AppFailure catch (_) {
      if (_current(turn)) {
        _timer = Timer(recheck, () => unawaited(_restore(turn)));
      }
      return;
    }
    if (!_current(turn)) return;
    state = RiderOnlineState(online: online);
    if (online) await _keepOnline(turn);
  }

  /// Sends the location now and then every [every].
  Future<void> _keepOnline(int turn) async {
    _timer?.cancel();
    _timer = Timer.periodic(every, (_) => unawaited(_beatOnce(turn)));
    if (await _beatOnce(turn) == _Beat.sent && _current(turn)) {
      ref.invalidate(riderPoolProvider);
    }
  }

  Future<_Beat> _beatOnce(int turn) async {
    final (beat, next) = await _beat();
    if (!_current(turn)) return beat;
    if (beat == _Beat.stopped) _timer?.cancel();
    state = next;
    return beat;
  }

  Future<(_Beat, RiderOnlineState)> _beat() async {
    final source = ref.read(riderLocationSourceProvider);
    final repo = ref.read(orderRepositoryProvider);
    switch (await source.current()) {
      case LocationProblem(:final kind, :final message, :final needsSettings):
        final retry =
            kind == LocationProblemKind.timeout ||
            kind == LocationProblemKind.unavailable;
        return (
          retry ? _Beat.retry : _Beat.stopped,
          RiderOnlineState(
            online: retry,
            problem: message,
            settingsKind: needsSettings ? kind : null,
          ),
        );
      case LocationFix(:final point):
        try {
          await repo.riderHeartbeat(lat: point.latitude, lng: point.longitude);
          return (_Beat.sent, const RiderOnlineState(online: true));
        } on RejectedFailure catch (e) {
          return (_Beat.stopped, RiderOnlineState(problem: e.message));
        } on AppFailure catch (_) {
          return (
            _Beat.retry,
            const RiderOnlineState(
              online: true,
              problem:
                  'No connection. New jobs show when you are connected again.',
            ),
          );
        }
    }
  }

  /// The rider switches on. Unlike a later retry, the first location must
  /// arrive before the app says "online".
  Future<void> goOnline() async {
    final turn = ++_turn;
    _timer?.cancel();
    state = const RiderOnlineState(busy: true);
    final (beat, next) = await _beat();
    if (!_current(turn)) return;
    if (beat != _Beat.sent) {
      state = RiderOnlineState(
        problem: next.problem,
        settingsKind: next.settingsKind,
      );
      return;
    }
    state = next;
    _timer = Timer.periodic(every, (_) => unawaited(_beatOnce(turn)));
    ref.invalidate(riderPoolProvider);
  }

  Future<void> goOffline() async {
    final turn = ++_turn;
    _timer?.cancel();
    state = const RiderOnlineState(busy: true);
    String? problem;
    try {
      await ref.read(orderRepositoryProvider).riderGoOffline();
    } on AppFailure catch (_) {
      problem =
          'No connection. You get no new jobs, but switch off again when you '
          'are connected so you also stay offline after a restart.';
    }
    if (!_current(turn)) return;
    state = RiderOnlineState(problem: problem);
    ref.invalidate(riderPoolProvider);
  }
}

final riderOnlineProvider = NotifierProvider<RiderOnline, RiderOnlineState>(
  RiderOnline.new,
);
