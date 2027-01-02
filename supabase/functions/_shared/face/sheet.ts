// The live selfie is ONE picture. The app (live_steps.dart, buildLiveSheet)
// puts the parts at these places; keep both sides the same.
import type { Box } from "./pictures.ts";

export const SHEET = { w: 1650, h: 1550 };
export const FIRST: Box = { x: 0, y: 0, w: 750, h: 1000 };
export const CLOSER: Box = { x: 750, y: 0, w: 450, h: 600 };
export const TURN: Box = { x: 1200, y: 0, w: 450, h: 600 };
export const COLORS = 4;
/** The whole picture under one screen color: face and background. */
export const wide = (i: number): Box => ({ x: 750 + i * 225, y: 600, w: 225, h: 300 });
/** A bar with the screen color that was on. White = no picture. */
export const bar = (i: number): Box => ({ x: 750 + i * 225, y: 900, w: 225, h: 100 });
/** The same picture, only the face. */
export const near = (i: number): Box => ({ x: i * 412, y: 1000, w: 412, h: 550 });
