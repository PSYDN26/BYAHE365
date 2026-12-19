# Build settings

Pass one file to every `flutter run` or `flutter build`:

```
flutter run -d chrome --dart-define-from-file=../../env/staging.json
```

- Only PUBLIC values go here: the Supabase project URL and the
  **publishable** key (`sb_publishable_...`). Row Level Security protects the data.
- NEVER put a secret key, service role key, database password or the
  Semaphore API key here. Those live in Supabase secrets and GitHub secrets.
- Staging publishable key: Supabase dashboard → byahe365-staging →
  Project Settings → API Keys → Publishable key. Paste it into `staging.json`.
- `prod.json` is filled when the production project (Pro plan) is created.
- With an empty key the apps still open in "Offline preview" mode.
- `MAP_TILE_URL`: map tiles. Dev and staging use the public OpenStreetMap
  tiles for light testing only. Production needs our own tiles (Cloudflare R2)
  or a tile service key before launch (OpenStreetMap tile policy).
