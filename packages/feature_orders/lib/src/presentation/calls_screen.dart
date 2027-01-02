import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_notify/byahe_notify.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/call_media.dart';
import 'package:feature_orders/src/data/call_session.dart';
import 'package:feature_orders/src/data/calls.dart';
import 'package:feature_orders/src/presentation/merchant/store_popups.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

abstract final class CallPaths {
  /// [answer]: the person already tapped Answer on the ring screen.
  static String call(String id, {bool incoming = false, bool answer = false}) =>
      '/calls/$id${incoming ? '?in=1${answer ? '&answer=1' : ''}' : ''}';
}

/// Makes the audio side of a call; tests swap in a fake.
final callMediaFactoryProvider = Provider<CallMedia Function()>(
  (ref) => WebrtcCallMedia.new,
);

/// Full-screen call: Answer or Decline when it rings, then Mute, Speaker
/// and Hang up. Closes itself shortly after the call ends.
class CallScreen extends ConsumerStatefulWidget {
  const CallScreen({
    required this.callId,
    this.incoming = false,
    this.answer = false,
    this.onClose,
    super.key,
  });

  final String callId;
  final bool incoming;

  /// Set when the call is a small window (StorePopupHost), not a page.
  final VoidCallback? onClose;

  /// Pick up at once: Answer was tapped on the notification.
  final bool answer;

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen> {
  CallSession? _session;
  Timer? _close;
  bool _ringing = false;
  late final CallAlerts _alerts;

  @override
  void initState() {
    super.initState();
    _alerts = ref.read(callAlertsProvider);
    final me = ref.read(authSessionProvider).value?.userId;
    if (me == null) return;
    final s = CallSession(
      repo: ref.read(callRepositoryProvider),
      media: ref.read(callMediaFactoryProvider)(),
      callId: widget.callId,
      me: me,
      incoming: widget.incoming,
    );
    _session = s;
    s.view.addListener(_onView);
    if (!widget.incoming) {
      unawaited(s.dial());
    } else if (widget.answer) {
      unawaited(s.pickUp());
    }
    _ring();
  }

  /// Ringtone and vibration while the call waits for an answer.
  void _ring() {
    final on = _session?.view.value.phase == CallPhase.incoming;
    if (on == _ringing) return;
    _ringing = on;
    unawaited(on ? _alerts.startRing() : _alerts.stopRing());
  }

  void _onView() {
    _ring();
    if (_session?.view.value.phase == CallPhase.ended && _close == null) {
      _close = Timer(const Duration(seconds: 2), () {
        if (!mounted) return;
        if (widget.onClose case final close?) return close();
        if (context.canPop()) context.pop();
      });
    }
  }

  @override
  void dispose() {
    _close?.cancel();
    if (_ringing) unawaited(_alerts.stopRing());
    unawaited(_alerts.callDone());
    _session?.view.removeListener(_onView);
    _session?.dispose();
    super.dispose();
  }

  static String _clock(int s) =>
      '${(s ~/ 60).toString().padLeft(2, '0')}:'
      '${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final s = _session;
    if (s == null) {
      return const Scaffold(
        body: EmptyView(
          icon: Icons.phone_disabled_rounded,
          title: 'Please sign in again',
        ),
      );
    }
    return PopScope(
      canPop: widget.onClose != null || s.view.value.phase == CallPhase.ended,
      child: Scaffold(
        backgroundColor: BColors.green,
        body: SafeArea(
          child: ValueListenableBuilder<CallView>(
            valueListenable: s.view,
            builder: (context, v, _) {
              final status = switch (v.phase) {
                CallPhase.dialing => 'Calling…',
                CallPhase.incoming => 'Incoming call about your order',
                CallPhase.connecting => 'Connecting…',
                CallPhase.connected => _clock(v.seconds),
                CallPhase.ended => v.message ?? 'Call ended',
              };
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const Spacer(),
                    const CircleAvatar(
                      radius: 44,
                      backgroundColor: Color(0x33FFFFFF),
                      child: FaIcon(
                        FA.phone,
                        size: 32,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Byahe365 call',
                      style: bText(
                        22,
                        weight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      status,
                      key: const Key('call-status'),
                      textAlign: TextAlign.center,
                      style: bText(15, color: const Color(0xDDFFFFFF)),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Your number is not shown.',
                      style: bText(12, color: const Color(0xAAFFFFFF)),
                    ),
                    const Spacer(),
                    if (v.phase == CallPhase.incoming)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _RoundButton(
                            key: const Key('call-decline'),
                            icon: FA.phoneSlash,
                            label: 'Decline',
                            color: BColors.danger,
                            onTap: s.hangUp,
                          ),
                          _RoundButton(
                            key: const Key('call-answer'),
                            icon: FA.phone,
                            label: 'Answer',
                            color: BColors.okText,
                            onTap: s.pickUp,
                          ),
                        ],
                      )
                    else if (v.phase != CallPhase.ended)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _RoundButton(
                            key: const Key('call-mute'),
                            icon: v.muted ? FA.microphoneSlash : FA.microphone,
                            label: v.muted ? 'Unmute' : 'Mute',
                            color: const Color(0x33FFFFFF),
                            onTap: s.toggleMute,
                          ),
                          _RoundButton(
                            key: const Key('call-hangup'),
                            icon: FA.phoneSlash,
                            label: 'Hang up',
                            color: BColors.danger,
                            onTap: s.hangUp,
                          ),
                          _RoundButton(
                            key: const Key('call-speaker'),
                            icon: FA.volumeHigh,
                            label: v.speaker ? 'Speaker on' : 'Speaker',
                            color: v.speaker
                                ? BColors.orange
                                : const Color(0x33FFFFFF),
                            onTap: s.toggleSpeaker,
                          ),
                        ],
                      ),
                    const SizedBox(height: 32),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    super.key,
  });

  final FaIconData icon;
  final String label;
  final Color color;
  final Future<void> Function() onTap;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Material(
        color: color,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => unawaited(onTap()),
          child: SizedBox(
            width: 68,
            height: 68,
            child: Center(child: FaIcon(icon, size: 24, color: Colors.white)),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(label, style: bText(12, color: Colors.white)),
    ],
  );
}

/// "Call rider" / "Call store" / "Call customer" on an order.
class CallButton extends ConsumerWidget {
  const CallButton({required this.orderId, required this.to, super.key});

  final String orderId;
  final CallTarget to;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: ActionButton(
      key: Key('call-${to.wire}'),
      label: to.label,
      icon: Icons.call_rounded,
      variant: ActionButtonVariant.outline,
      onPressed: () async {
        try {
          final id = await ref.read(callRepositoryProvider).start(orderId, to);
          if (!context.mounted ||
              ref.read(storePopupsProvider.notifier).openCall(id)) {
            return;
          }
          unawaited(context.push(CallPaths.call(id)));
        } on AppFailure catch (e) {
          if (context.mounted) showFailure(context, e);
        }
      },
    ),
  );
}

/// Watches for a call ringing for the signed-in person while the app is
/// open, and calls [onIncoming] once per call. While the app is closed or in
/// the background, the push rings (byahe_notify, B365-066); an Answer there
/// comes in here with `answer: true`.
class IncomingCallWatcher extends ConsumerStatefulWidget {
  const IncomingCallWatcher({
    required this.child,
    required this.onIncoming,
    this.enabled = true,
    this.every = const Duration(seconds: 3),
    super.key,
  });

  final Widget child;
  final void Function(String callId, {required bool answer}) onIncoming;
  final bool enabled;
  final Duration every;

  @override
  ConsumerState<IncomingCallWatcher> createState() =>
      _IncomingCallWatcherState();
}

class _IncomingCallWatcherState extends ConsumerState<IncomingCallWatcher> {
  Timer? _timer;
  final _seen = <String>{};
  bool _busy = false;
  OpenedCall? _opened;
  late DateTime _openedAt;
  StreamSubscription<void>? _openedSub;
  late final AppLifecycleListener _life;
  late final CallAlerts _alerts;

  @override
  void initState() {
    super.initState();
    _alerts = ref.read(callAlertsProvider);
    _timer = Timer.periodic(widget.every, (_) => unawaited(_check()));
    _life = AppLifecycleListener(onResume: () => unawaited(_check()));
    _openedSub = _alerts.opened.listen((_) => unawaited(_takeOpened()));
    final env = ref.read(appEnvProvider);
    unawaited(
      _alerts.configure(url: env.supabaseUrl, key: env.supabasePublishableKey),
    );
    unawaited(_takeOpened());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _life.dispose();
    unawaited(_openedSub?.cancel());
    super.dispose();
  }

  Future<void> _takeOpened() async {
    final c = await _alerts.takeOpened();
    if (c == null || !mounted) return;
    _opened = c;
    _openedAt = DateTime.now();
    _openAnswered();
  }

  /// Opens the answered call as soon as the saved sign-in is loaded.
  void _openAnswered() {
    final c = _opened;
    if (c == null) return;
    if (ref.read(authSessionProvider).value?.userId != null) {
      _opened = null;
      _seen.add(c.callId);
      widget.onIncoming(c.callId, answer: c.answer);
    } else if (DateTime.now().difference(_openedAt).inSeconds > 15) {
      _opened = null;
      unawaited(_alerts.callDone());
    }
  }

  /// On a phone in the background the push rings, not this timer. A browser
  /// tab keeps checking.
  bool get _onScreen {
    final state = WidgetsBinding.instance.lifecycleState;
    return kIsWeb || state == null || state == AppLifecycleState.resumed;
  }

  Future<void> _check() async {
    if (!widget.enabled || _busy || !_onScreen) return;
    _busy = true;
    try {
      final me = ref.read(authSessionProvider).value?.userId;
      if (me == null) return;
      final c = await ref.read(callRepositoryProvider).ringingFor(me);
      if (c != null && mounted && _onScreen && _seen.add(c.id)) {
        widget.onIncoming(c.id, answer: false);
      }
    } on Object {
      // Not signed in yet or offline: try again on the next tick.
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authSessionProvider, (_, _) => _openAnswered());
    return widget.child;
  }
}
