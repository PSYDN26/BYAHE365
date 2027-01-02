/// Reads once, then reads again on every realtime change. When realtime is
/// down (blocked network, socket closed), it keeps the last data and falls
/// back to a read every [every], so screens never spin forever.
Stream<T> liveOrPoll<T>(
  Stream<Object?> changes,
  Future<T> Function() load, {
  Duration every = const Duration(seconds: 15),
}) async* {
  yield await load();
  try {
    await for (final _ in changes) {
      yield await load();
    }
  } on Object catch (_) {
    // Fall through to polling.
  }
  while (true) {
    await Future<void>.delayed(every);
    try {
      yield await load();
    } on Object catch (_) {
      // Offline for now: keep the last data and try again later.
    }
  }
}
