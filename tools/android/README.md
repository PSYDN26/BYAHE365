# Staging debug key

`staging-debug.keystore` signs staging test APKs when no Google Play upload key
is set (no `android/key.properties`). It is a debug key like Android's own
`debug.keystore`: password `android`, alias `androiddebugkey`. It is committed
on purpose so every CI build has the same signature and a new test APK installs
over the old one.

It is NOT the Play upload key and must never be used for a store release.
Store builds use the upload key from GitHub secrets (`ANDROID_UPLOAD_*`, see
`.github/workflows/release-builds.yml`).
