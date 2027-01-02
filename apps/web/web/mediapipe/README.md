# Face finder for the live selfie (browser)

Google MediaPipe Tasks Vision 1.5.0 (npm `@mediapipe/tasks-vision`) and the BlazeFace short-range model
(`storage.googleapis.com/mediapipe-models/face_detector/blaze_face_short_range/float16/1`). Apache-2.0, see LICENSE.
It finds faces and does not recognize people. It runs in the browser and loads only when a selfie starts.
Used by `packages/feature_profile/lib/src/live_selfie/face_reader_web.dart`. Same files in `apps/customer/web` and `apps/web/web`.
