import 'dart:async';

import 'package:byahe_notify/src/call_alerts.dart';
import 'package:byahe_notify/src/push.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Shows only when a phone or browser setting can stop calls from ringing,
/// with one button to allow it. Checks again when the person comes back.
class CallAlertsCard extends ConsumerStatefulWidget {
  const CallAlertsCard({super.key});

  @override
  ConsumerState<CallAlertsCard> createState() => _CallAlertsCardState();
}

class _CallAlertsCardState extends ConsumerState<CallAlertsCard> {
  static const _autostartKey = 'calls.autostart_done';
  late final AppLifecycleListener _life;
  CallBlock? _block;
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onResume: () => unawaited(_check()));
    unawaited(_check());
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final blocks = await ref.read(callAlertsProvider).blocks();
    if (blocks.contains(CallBlock.autostart)) {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_autostartKey) ?? false) {
        blocks.remove(CallBlock.autostart);
      }
    }
    if (mounted) setState(() => _block = blocks.firstOrNull);
  }

  Future<void> _allow(CallBlock block) async {
    await ref.read(callAlertsProvider).fix(block);
    if (block == CallBlock.autostart) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_autostartKey, true);
    }
    // Newly allowed notifications: register this device for push now.
    if (block == CallBlock.notifications) {
      unawaited(ref.read(pushServiceProvider)?.start() ?? Future.value());
    }
    await _check();
  }

  static String _text(CallBlock b) => switch (b) {
    CallBlock.notifications when kIsWeb =>
      'Notifications are off, so calls and new orders do not ring when this '
          'page is in the background. If no question shows, allow '
          'notifications for this site in your browser settings.',
    CallBlock.notifications =>
      'Notifications are off, so calls do not ring. Please allow them.',
    CallBlock.microphone =>
      'Allow the microphone now, so you can answer a call at once.',
    CallBlock.fullScreen =>
      'Allow full-screen alerts, so calls show on your lock screen.',
    CallBlock.autostart =>
      'Your phone can stop closed apps. Open settings, turn on Autostart '
          'and set the battery to "No restrictions", so calls always ring.',
  };

  @override
  Widget build(BuildContext context) {
    final block = _block;
    if (block == null || _hidden) return const SizedBox.shrink();
    return Material(
      color: context.colors.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Icon(Icons.ring_volume_rounded, color: context.colors.orange),
            const SizedBox(width: 12),
            Expanded(child: Text(_text(block), style: context.bText(13))),
            const SizedBox(width: 8),
            TextButton(
              key: const Key('call-alerts-allow'),
              onPressed: () => unawaited(_allow(block)),
              child: Text(block.opensSettings ? 'Open settings' : 'Allow'),
            ),
            IconButton(
              key: const Key('call-alerts-hide'),
              onPressed: () => setState(() => _hidden = true),
              icon: const Icon(Icons.close_rounded, semanticLabel: 'Hide'),
            ),
          ],
        ),
      ),
    );
  }
}

extension on CallBlock {
  bool get opensSettings => !kIsWeb && this != CallBlock.microphone;
}
