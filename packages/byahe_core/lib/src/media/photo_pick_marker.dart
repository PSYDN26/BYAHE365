import 'package:shared_preferences/shared_preferences.dart';

/// Notes that the camera or gallery is open for an upload.
///
/// Android may close the app while the camera is open (low memory). The app
/// then starts again on its first page and the picture is lost unless the
/// app asks for it. This marker says what was being uploaded, so the app can
/// go back to that page and finish the upload (`ImagePicker.retrieveLostData`).
abstract final class PhotoPickMarker {
  static const _key = 'byahe.photo_pick_open';

  /// Tag for an identity document upload of [docType] (wire name).
  static String kyc(String docType) => 'kyc:$docType';

  static Future<void> set(String tag) async =>
      (await SharedPreferences.getInstance()).setString(_key, tag);

  static Future<String?> read() async {
    try {
      return (await SharedPreferences.getInstance()).getString(_key);
    } on Object {
      return null;
    }
  }

  static Future<void> clear() async =>
      (await SharedPreferences.getInstance()).remove(_key);
}
