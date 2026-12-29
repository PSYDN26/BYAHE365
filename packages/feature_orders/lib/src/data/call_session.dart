import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:feature_orders/src/data/call_media.dart';
import 'package:feature_orders/src/data/calls.dart';
import 'package:flutter/foundation.dart';

enum CallPhase { dialing, incoming, connecting, connected, ended }

@immutable
class CallView {
  const CallView({
    required this.phase,
    this.muted = false,
    this.speaker = false,
    this.relay = false,
    this.seconds = 0,
    this.message,
  });

  final CallPhase phase;
  final bool muted;
  final bool speaker;

  /// True when Cloudflare's relay is on for this call.
  final bool relay;
  final int seconds;

  /// Why the call ended, or an error.
  final String? message;

  CallView copyWith({
    CallPhase? phase,
    bool? muted,
    bool? speaker,
    bool? relay,
    int? seconds,
    String? message,
  }) => CallView(
    phase: phase ?? this.phase,
    muted: muted ?? this.muted,
    speaker: speaker ?? this.speaker,
    relay: relay ?? this.relay,
    seconds: seconds ?? this.seconds,
    message: message ?? this.message,
  );
}

/// Runs one call: signals through the server, audio through [media].
/// The caller sends the offer; the callee answers it. Calls stop after
/// [maxLength] (Claude's pick: 30 minutes).
class CallSession {
  CallSession({
    required this.repo,
    required this.media,
    required this.callId,
    required this.me,
    required bool incoming,
    this.poll = const Duration(milliseconds: 700),
    this.maxLength = const Duration(minutes: 30),
    this.ringFor = const Duration(seconds: 45),
  }) : view = ValueNotifier(
         CallView(phase: incoming ? CallPhase.incoming : CallPhase.dialing),
       ) {
    if (incoming) {
      // Stops ringing when the caller hangs up or someone else answers.
      _ring = Timer.periodic(poll * 2, (_) => unawaited(_checkRinging()));
    }
  }

  final CallRepository repo;
  final CallMedia media;
  final String callId;
  final String me;
  final Duration poll;
  final Duration maxLength;

  /// The server ends a call nobody answers after 45 s; the caller stops too.
  final Duration ringFor;
  final ValueNotifier<CallView> view;

  Timer? _poll;
  Timer? _clock;
  Timer? _ring;
  int _lastSignal = 0;
  int _ticks = 0;
  bool _remoteSet = false;
  bool _busy = false;
  final _pendingIce = <Map<String, dynamic>>[];

  CallView get _v => view.value;
  set _v(CallView v) => view.value = v;

  /// Caller: open the microphone and send the offer.
  Future<void> dial() async {
    _ring = Timer(ringFor, () {
      if (_v.phase == CallPhase.dialing) unawaited(_stop('No answer'));
    });
    try {
      await _openMedia();
      final offer = await media.offer();
      await repo.signal(callId, 'offer', offer);
      _startPolling();
    } on Object catch (e) {
      await _fail(e);
    }
  }

  /// Callee: pick up, open the microphone, answer the offer.
  Future<void> pickUp() async {
    if (_v.phase != CallPhase.incoming) return;
    _ring?.cancel();
    _v = _v.copyWith(phase: CallPhase.connecting);
    try {
      await repo.answer(callId);
    } on RejectedFailure catch (e) {
      // Over, or answered on another device: never end that call.
      _finish(e.message);
      return;
    } on Object catch (e) {
      await _fail(e);
      return;
    }
    try {
      await _openMedia();
      _startPolling();
    } on Object catch (e) {
      await _fail(e);
    }
  }

  /// Hang up, or decline while ringing. Safe to call twice.
  Future<void> hangUp() async {
    if (_v.phase == CallPhase.ended) return;
    final declined = _v.phase == CallPhase.incoming;
    await _stop(declined ? 'Call declined' : 'Call ended');
  }

  Future<void> _stop(String why) async {
    _finish(why);
    try {
      await repo.end(callId);
    } on AppFailure {
      // The server ends stale calls by itself.
    }
    await media.close();
  }

  Future<void> toggleMute() async {
    final m = !_v.muted;
    await media.setMuted(muted: m);
    _v = _v.copyWith(muted: m);
  }

  Future<void> toggleSpeaker() async {
    final s = !_v.speaker;
    await media.setSpeaker(on: s);
    _v = _v.copyWith(speaker: s);
  }

  void dispose() {
    _poll?.cancel();
    _ring?.cancel();
    _clock?.cancel();
    if (_v.phase != CallPhase.ended) unawaited(hangUp());
    view.dispose();
  }

  Future<void> _openMedia() async {
    final ice = await repo.ice(callId);
    _v = _v.copyWith(relay: ice.relay);
    await media.open(
      ice.servers,
      onIce: (c) => unawaited(_sendIce(c)),
      onState: _onMedia,
    );
  }

  Future<void> _sendIce(Map<String, dynamic> c) async {
    try {
      await repo.signal(callId, 'ice', c);
    } on AppFailure {
      // One lost candidate is fine; others follow.
    }
  }

  void _onMedia(MediaState s) {
    switch (s) {
      case MediaState.connected:
        if (_v.phase != CallPhase.connected && _v.phase != CallPhase.ended) {
          _v = _v.copyWith(phase: CallPhase.connected);
          _clock = Timer.periodic(const Duration(seconds: 1), (_) {
            _v = _v.copyWith(seconds: _v.seconds + 1);
            if (_v.seconds >= maxLength.inSeconds) unawaited(hangUp());
          });
        }
      case MediaState.failed:
        unawaited(_fail(const NetworkFailure()));
      case MediaState.connecting || MediaState.closed:
        break;
    }
  }

  Future<void> _checkRinging() async {
    if (_busy) return;
    _busy = true;
    try {
      final c = await repo.call(callId);
      if (_v.phase != CallPhase.incoming) return;
      switch (c?.status) {
        case CallStatus.ringing:
          break;
        case CallStatus.active:
          _finish('Answered on another device');
        case CallStatus.declined:
          _finish('Call declined');
        case CallStatus.missed || CallStatus.ended || null:
          _finish('Missed call');
      }
    } on AppFailure {
      // Try again on the next tick.
    } finally {
      _busy = false;
    }
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(poll, (_) => unawaited(_tick()));
    unawaited(_tick());
  }

  Future<void> _tick() async {
    if (_busy || _v.phase == CallPhase.ended) return;
    _busy = true;
    try {
      // Status every third tick; signals every tick until connected.
      if (_ticks++ % 3 == 0) {
        final c = await repo.call(callId);
        if (c == null || !c.status.isLive) {
          _finish(switch (c?.status) {
            CallStatus.missed => 'No answer',
            CallStatus.declined => 'Call declined',
            _ => 'Call ended',
          });
          await media.close();
          return;
        }
        if (c.status == CallStatus.active && _v.phase == CallPhase.dialing) {
          _v = _v.copyWith(phase: CallPhase.connecting);
        }
      }
      final list = await repo.signals(callId, afterId: _lastSignal);
      for (final s in list) {
        _lastSignal = s.id;
        if (s.fromId == me) continue;
        switch (s.kind) {
          case 'offer':
            final answer = await media.answer(s.payload);
            await repo.signal(callId, 'answer', answer);
            await _remoteReady();
          case 'answer':
            await media.accept(s.payload);
            await _remoteReady();
          case 'ice':
            if (_remoteSet) {
              await media.addIce(s.payload);
            } else {
              _pendingIce.add(s.payload);
            }
        }
      }
    } on AppFailure {
      // Try again on the next tick.
    } finally {
      _busy = false;
    }
  }

  Future<void> _remoteReady() async {
    _remoteSet = true;
    for (final c in _pendingIce) {
      await media.addIce(c);
    }
    _pendingIce.clear();
  }

  Future<void> _fail(Object e) async {
    _finish(
      e is AppFailure && e is! NetworkFailure
          ? e.message
          : 'Could not connect the call. Please try again or use the chat.',
    );
    try {
      await repo.end(callId);
    } on AppFailure {
      // Ignore: the server ends stale calls.
    }
    await media.close();
  }

  void _finish(String why) {
    _poll?.cancel();
    _ring?.cancel();
    _clock?.cancel();
    _v = _v.copyWith(phase: CallPhase.ended, message: why);
  }
}
