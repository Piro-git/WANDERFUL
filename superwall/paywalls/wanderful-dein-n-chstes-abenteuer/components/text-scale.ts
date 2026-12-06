/*
 * The user's text size. A web view ignores it, so the host reports it as
 * device.fontScale (1 = the default size); the layout scales rem by it.
 */
export const MIN_TEXT_SCALE = 0.9;
export const MAX_TEXT_SCALE = 1.35;

/** Above this, the fine print leaves the pinned footer so the CTA keeps the screen. */
export const LARGE_TEXT_SCALE = 1.15;

export function textScale(device: unknown): number {
  const reported = Number((device as { fontScale?: unknown } | undefined)?.fontScale);
  if (!Number.isFinite(reported) || reported <= 0) return 1;
  return Math.min(Math.max(reported, MIN_TEXT_SCALE), MAX_TEXT_SCALE);
}
