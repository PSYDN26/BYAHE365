import 'package:feature_profile/src/media/webp_photo.dart';

Future<WebpPhoto?> pickWebp(
  PhotoUse use, {
  required PhotoSource source,
  required int quality,
}) => throw UnsupportedError('Picking photos is not supported here.');

Future<WebpPhoto?> recoverLostPhoto(
  PhotoUse use, {
  required int quality,
}) async => null;
