import 'package:byahe_core/byahe_core.dart';
import 'package:clock/clock.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Merchant work modes (D30, B365-032). One account, one device per mode.
enum StoreMode {
  pos(
    'pos',
    'POS',
    'Tablet or computer at the counter. Live orders on one side, the '
        'order you work on beside it. New orders blink until Accept.',
  ),
  foh(
    'foh',
    'Front of house',
    'Phone for customer chats and deposit checks. No menu or store '
        'settings.',
  ),
  onePhone(
    'one_phone',
    'One phone',
    'Only one phone for everything. New orders show in a bar at the top '
        'of every page instead of a pop-up.',
  );

  const StoreMode(this.wire, this.label, this.description);
  final String wire;
  final String label;
  final String description;

  static StoreMode? fromWire(String? w) {
    for (final m in values) {
      if (m.wire == w) return m;
    }
    return null;
  }
}

/// Result of asking for a mode.
@immutable
sealed class ModeClaim {
  const ModeClaim();
}

class ModeClaimed extends ModeClaim {
  const ModeClaimed(this.mode);
  final StoreMode mode;
}

/// Another device holds the mode.
class ModeTaken extends ModeClaim {
  const ModeTaken({required this.label, this.seenAt});
  final String label;
  final DateTime? seenAt;
}

abstract interface class StoreModeRepository {
  Future<ModeClaim> claim(
    StoreMode mode, {
    required String deviceId,
    required String label,
    bool takeOver = false,
  });

  /// The mode this device still holds; null when another device took it.
  Future<StoreMode?> heartbeat(String deviceId);

  Future<void> release(String deviceId);
}

class SupabaseStoreModeRepository implements StoreModeRepository {
  SupabaseStoreModeRepository(this._client);
  final SupabaseClient _client;

  SupabaseQuerySchema get _food => _client.schema('food');

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw switch (e.message) {
        'no_store' => const RejectedFailure('Set up your store first.'),
        _ => const UnexpectedFailure('Could not change the mode.'),
      };
    } on AuthException {
      throw const AuthFailure();
    } on Exception {
      throw const NetworkFailure();
    }
  }

  @override
  Future<ModeClaim> claim(
    StoreMode mode, {
    required String deviceId,
    required String label,
    bool takeOver = false,
  }) => _guard(() async {
    final r = await _food.rpc<Map<String, dynamic>>(
      'claim_store_mode',
      params: {
        'p_mode': mode.wire,
        'p_device': deviceId,
        'p_label': label,
        'p_take_over': takeOver,
      },
    );
    if (r['ok'] == true) return ModeClaimed(mode);
    return ModeTaken(
      label: (r['label'] as String?) ?? 'another device',
      seenAt: r['seen_at'] == null
          ? null
          : DateTime.parse(r['seen_at'] as String),
    );
  });

  @override
  Future<StoreMode?> heartbeat(String deviceId) => _guard(() async {
    final r = await _food.rpc<String?>(
      'store_mode_heartbeat',
      params: {'p_device': deviceId},
    );
    return StoreMode.fromWire(r);
  });

  @override
  Future<void> release(String deviceId) => _guard(
    () => _food.rpc<void>('release_store_mode', params: {'p_device': deviceId}),
  );
}

/// A random id this device keeps, so the server can tell devices apart.
/// It is a label, not a secret: the merchant account is what is trusted.
abstract interface class DeviceIdStore {
  Future<String> deviceId();
}

class PrefsDeviceIdStore implements DeviceIdStore {
  static const _key = 'byahe_store_device_id';

  @override
  Future<String> deviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_key);
    if (saved != null) return saved;
    final id = IdempotencyKey.generate().value;
    await prefs.setString(_key, id);
    return id;
  }
}

final storeModeRepositoryProvider = Provider<StoreModeRepository>(
  (ref) => SupabaseStoreModeRepository(ref.watch(supabaseClientProvider)),
);

final deviceIdStoreProvider = Provider<DeviceIdStore>(
  (ref) => PrefsDeviceIdStore(),
);

/// Why this device lost its mode, shown once on the mode picker.
class StoreModeNotice extends Notifier<String?> {
  @override
  String? build() => null;

  // ignore: use_setters_to_change_properties, reads as an action.
  void set(String? text) => state = text;
}

final storeModeNoticeProvider = NotifierProvider<StoreModeNotice, String?>(
  StoreModeNotice.new,
);

/// The mode this device holds (null = show the mode picker). The server
/// is the truth, so it is checked at start and every minute.
///
/// A device with no mode opens in POS without asking (Sherwin, 2026-12-29).
/// The picker shows only after Change mode, or when another device is using
/// POS right now.
class StoreModeController extends AsyncNotifier<StoreMode?> {
  /// A device in use reports every minute. Silent for this long = closed.
  static const idleAfter = Duration(minutes: 10);

  @override
  Future<StoreMode?> build() async {
    // Modes start once the store is live; a new store or account starts over.
    if (ref.watch(myLiveStoreIdProvider) == null) return null;
    final repo = ref.read(storeModeRepositoryProvider);
    final notice = ref.read(storeModeNoticeProvider.notifier);
    final id = await ref.read(deviceIdStoreProvider).deviceId();
    final held = await repo.heartbeat(id);
    if (held != null) return held;

    const pos = StoreMode.pos;
    final label = '${pos.label} device';
    var r = await repo.claim(pos, deviceId: id, label: label);
    if (r is ModeTaken) {
      final seen = r.seenAt;
      if (seen != null && clock.now().difference(seen) > idleAfter) {
        r = await repo.claim(pos, deviceId: id, label: label, takeOver: true);
      }
    }
    if (r is ModeTaken) {
      if (ref.mounted) {
        notice.set(
          'POS is in use on "${r.label}". Pick another mode, or tap POS to '
          'move it here.',
        );
      }
      return null;
    }
    if (ref.mounted) notice.set(null);
    return pos;
  }

  Future<ModeClaim> claim(
    StoreMode mode, {
    required String label,
    bool takeOver = false,
  }) async {
    final id = await ref.read(deviceIdStoreProvider).deviceId();
    final r = await ref
        .read(storeModeRepositoryProvider)
        .claim(mode, deviceId: id, label: label, takeOver: takeOver);
    if (r is ModeClaimed) {
      ref.read(storeModeNoticeProvider.notifier).set(null);
      state = AsyncData(r.mode);
    }
    return r;
  }

  /// Every minute: if another device took the mode, go back to the picker.
  Future<void> check() async {
    final had = state.value;
    if (had == null) return;
    try {
      final id = await ref.read(deviceIdStoreProvider).deviceId();
      final now = await ref.read(storeModeRepositoryProvider).heartbeat(id);
      if (now != had) {
        ref
            .read(storeModeNoticeProvider.notifier)
            .set('${had.label} mode moved to another device.');
        state = AsyncData(now);
      }
    } on AppFailure {
      // Offline for a moment: keep working in the same mode.
    }
  }

  Future<void> release() async {
    final id = await ref.read(deviceIdStoreProvider).deviceId();
    await ref.read(storeModeRepositoryProvider).release(id);
    state = const AsyncData(null);
  }
}

final storeModeProvider =
    AsyncNotifierProvider<StoreModeController, StoreMode?>(
      StoreModeController.new,
    );
