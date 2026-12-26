import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';

/// Connection state of the audio link.
enum MediaState { connecting, connected, failed, closed }

/// The audio side of a call. [WebrtcCallMedia] is the real one; tests use
/// a fake, so the call flow is tested without a microphone.
abstract interface class CallMedia {
  /// Opens the microphone and a peer connection with [iceServers].
  Future<void> open(
    List<Map<String, dynamic>> iceServers, {
    required void Function(Map<String, dynamic> candidate) onIce,
    required void Function(MediaState state) onState,
  });

  Future<Map<String, dynamic>> offer();
  Future<Map<String, dynamic>> answer(Map<String, dynamic> offer);
  Future<void> accept(Map<String, dynamic> answer);
  Future<void> addIce(Map<String, dynamic> candidate);
  Future<void> setMuted({required bool muted});
  Future<void> setSpeaker({required bool on});
  Future<void> close();
}

class WebrtcCallMedia implements CallMedia {
  RTCPeerConnection? _pc;
  MediaStream? _mic;

  @override
  Future<void> open(
    List<Map<String, dynamic>> iceServers, {
    required void Function(Map<String, dynamic> candidate) onIce,
    required void Function(MediaState state) onState,
  }) async {
    _mic = await navigator.mediaDevices.getUserMedia({
      'audio': {'echoCancellation': true, 'noiseSuppression': true},
      'video': false,
    });
    final pc = await createPeerConnection({
      'iceServers': iceServers,
      'sdpSemantics': 'unified-plan',
    });
    _pc = pc;
    for (final t in _mic!.getAudioTracks()) {
      await pc.addTrack(t, _mic!);
    }
    pc
      ..onIceCandidate = (c) {
        if (c.candidate != null) onIce(c.toMap() as Map<String, dynamic>);
      }
      ..onConnectionState = (s) => onState(switch (s) {
        RTCPeerConnectionState.RTCPeerConnectionStateConnected =>
          MediaState.connected,
        RTCPeerConnectionState.RTCPeerConnectionStateFailed =>
          MediaState.failed,
        RTCPeerConnectionState.RTCPeerConnectionStateClosed =>
          MediaState.closed,
        _ => MediaState.connecting,
      });
  }

  @override
  Future<Map<String, dynamic>> offer() async {
    final o = await _pc!.createOffer({'offerToReceiveAudio': true});
    await _pc!.setLocalDescription(o);
    return o.toMap() as Map<String, dynamic>;
  }

  @override
  Future<Map<String, dynamic>> answer(Map<String, dynamic> offer) async {
    await _pc!.setRemoteDescription(
      RTCSessionDescription(offer['sdp'] as String?, offer['type'] as String?),
    );
    final a = await _pc!.createAnswer();
    await _pc!.setLocalDescription(a);
    return a.toMap() as Map<String, dynamic>;
  }

  @override
  Future<void> accept(Map<String, dynamic> answer) => _pc!.setRemoteDescription(
    RTCSessionDescription(answer['sdp'] as String?, answer['type'] as String?),
  );

  @override
  Future<void> addIce(Map<String, dynamic> c) async => _pc?.addCandidate(
    RTCIceCandidate(
      c['candidate'] as String?,
      c['sdpMid'] as String?,
      (c['sdpMLineIndex'] as num?)?.toInt(),
    ),
  );

  @override
  Future<void> setMuted({required bool muted}) async {
    for (final t in _mic?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      t.enabled = !muted;
    }
  }

  @override
  Future<void> setSpeaker({required bool on}) async {
    try {
      await Helper.setSpeakerphoneOn(on);
    } on Object {
      // Web and desktop have no speaker switch.
    }
  }

  @override
  Future<void> close() async {
    for (final t in _mic?.getTracks() ?? const <MediaStreamTrack>[]) {
      await t.stop();
    }
    await _mic?.dispose();
    await _pc?.close();
    _pc = null;
    _mic = null;
  }
}
