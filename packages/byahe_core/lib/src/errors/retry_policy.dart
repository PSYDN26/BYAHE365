import 'package:byahe_core/src/errors/app_failure.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Retry rule for the `ProviderScope` of every app. Riverpod loads a failed
/// provider again up to 10 times (about 40 s) and says "loading" meanwhile.
/// When the server said no, the answer stays no: show it at once.
Duration? retryUnlessRefused(int count, Object error) =>
    error is RejectedFailure
    ? null
    : ProviderContainer.defaultRetry(count, error);
