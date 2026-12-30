// Rules of the staging wipe that need no server (B365-088).
export const STAGING_URL = "https://jpvzoqzzxdulxlvomofe.supabase.co";
export const CONFIRM = "WIPE STAGING";

/** Only the staging project may wipe. Unknown or missing is a no. */
export function isStaging(url: string | undefined): boolean {
  return url?.replace(/\/+$/, "") === STAGING_URL;
}

/** Files per bucket, in groups the Storage API takes in one call. */
export function fileGroups(files: { bucket: string; path: string }[], size = 100): { bucket: string; paths: string[] }[] {
  const byBucket = new Map<string, string[]>();
  for (const f of files) byBucket.set(f.bucket, [...(byBucket.get(f.bucket) ?? []), f.path]);
  const groups: { bucket: string; paths: string[] }[] = [];
  for (const [bucket, paths] of byBucket) {
    for (let i = 0; i < paths.length; i += size) groups.push({ bucket, paths: paths.slice(i, i + size) });
  }
  return groups;
}
