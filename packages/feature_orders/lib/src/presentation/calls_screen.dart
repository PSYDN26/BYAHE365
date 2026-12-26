import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/call_media.dart';
import 'package:feature_orders/src/data/call_session.dart';
import 'package:feature_orders/src/data/calls.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

abstract final class CallPaths {
  static String call(String id, {bool incoming = false}) =>
      '/calls/$id${incoming ? '?in=1' : ''}';
}

/// Makes the audio side of a call; tests swap in a fake.
final callMediaFactoryProvider = Provider<CallMedia Function()>(
  (ref) => WebrtcCallMedia.new,
);

/// Full-screen call: Answer or Decline when it rings, then Mute, Speaker
/// and Hang up. Closes itself shortly after the call ends.
class CallScreen extends ConsumerStatefulWidget {
  const CallScreen({required this.callId, this.incoming = false, super.key});

  final String callId;
  final bool incoming;

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen> {
  CallSession? _session;
  Timer? _close;

  @override
  void initState() {
    super.initState();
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
    if (!widget.incoming) unawaited(s.dial());
  }

  void _onView() {
    if (_session?.view.value.phase == CallPhase.ended && _close == null) {
      _close = Timer(const Duration(seconds: 2), () {
        if (mounted && context.canPop()) context.pop();
      });
    }
  }

  @override
  void dispose() {
    _close?.cancel();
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
      canPop: s.view.value.phase == CallPhase.ended,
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
          if (context.mounted) unawaited(context.push(CallPaths.call(id)));
        } on AppFailure catch (e) {
          if (context.mounted) showFailure(context, e);
        }
      },
    ),
  );
}

/// Watches for a call ringing for the signed-in person while the app is
/// open, and calls [onIncoming] once per call. Ringing in the background
/// needs push notifications (Firebase, B365-049).
class IncomingCallWatcher extends ConsumerStatefulWidget {
  const IncomingCallWatcher({
    required this.child,
    required this.onIncoming,
    this.enabled = true,
    this.every = const Duration(seconds: 3),
    super.key,
  });

  final Widget child;
  final void Function(String callId) onIncoming;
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

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(widget.every, (_) => unawaited(_check()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    if (!widget.enabled || _busy) return;
    _busy = true;
    try {
      final me = ref.read(authSessionProvider).value?.userId;
      if (me == null) return;
      final c = await ref.read(callRepositoryProvider).ringingFor(me);
      if (c != null && _seen.add(c.id) && mounted) widget.onIncoming(c.id);
    } on Object {
      // Not signed in yet or offline: try again on the next tick.
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
