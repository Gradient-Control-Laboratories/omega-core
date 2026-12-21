// The frame-rate governor: while the view moves, it sizes the moving frames,
// and picks their quality, so the viewer draws at about the frame rate the
// Render panel asks for (Frame rate).
//
// A moving frame is drawn into the draft target (gsl-render-tier.js) at a
// share of the still frame's size, the scale, with the draft knobs: no
// ambient occlusion, half the step budget, one sharp refraction. At full size
// with time still in hand the governor asks for the still frame's own quality
// instead (full). The viewer reads scale and full, and shows what is being
// drawn beside the Resolution buttons.
//
// It works from both sides. A frame slower than the target is drawn smaller;
// a frame with time to spare is drawn larger, and then better. So a light
// document moves at full quality, and a heavy one at whatever size keeps it
// answering.
//
// It is fed one call per frame drawn while the view moves (frame) and one when
// the view comes to rest (rest); a frame is one the GPU has finished, since
// frames can be handed to it faster than it draws them. Every WINDOW frames
// drawn back to back, or sooner when they are slow, it reads their median time; a lone frame and a long gap (the user paused) are
// not rates. At draft quality the time follows the pixel count, so the scale
// that would meet the target is scale * sqrt(target / time), taken in steps of
// STEP between MIN_SCALE and 1. Full quality costs fullCost times draft at the
// same size: a guess until it has been tried, then what was measured. A frame
// held at the display's rate hides its real cost, so with time well in hand
// full quality is tried once.
//
// The still frame is drawn in tiles that are timed (restCost), and from that
// time the first frame of a run is sized (start): a heavy document's first
// moving frames are not drawn at a size learnt on something lighter, and only
// then made smaller, a frame at a time.

// The frame rates the Render panel offers, and the one a viewer starts with.
export const TARGET_FPS_CHOICES = [5, 10, 15, 30, 60];
export const DEFAULT_TARGET_FPS = 15;

// The smallest moving frame, as a share of the still frame's size.
export const MIN_SCALE = 0.125;

const STEP = 0.0625;
const WINDOW = 6;
const SETTLE = 2;          // frames skipped after a change: the resize's own hitch
const GAP_MS = 1000;
const UP_MARGIN = 0.9;     // go up when the predicted time is within this share of the target
const DOWN_MARGIN = 1.15;  // come down when the measured time is this much over it
const FULL_COST = 3;
const SLOW_SPAN = 3;       // how many target frames of slow frames are evidence enough,
const EARLY_MIN = 3;       // from at least this many frames
const NUDGE = 0.75;        // one step up is tried when a frame takes this share of the target or less
const TRY_FULL = 0.6;      // try full quality once when a draft frame takes this share of the target or less

function median(values) {
  const s = [...values].sort((a, b) => a - b);
  return s[Math.floor(s.length / 2)];
}

export class FrameGovernor {
  // onChange(scale, full) runs when either changes.
  constructor(onChange, targetFps = DEFAULT_TARGET_FPS) {
    this.onChange = onChange;
    this.scale = 0.5;
    this.full = false;
    this.draftMs = 0;
    this.restMs = 0;
    this.setTarget(targetFps);
  }

  // setTarget takes a new frame rate. What was learnt about full quality was
  // learnt against the old one, so it is tried afresh.
  setTarget(fps) {
    this.targetFps = fps;
    this.targetMs = 1000 / fps;
    this.fullCost = FULL_COST;
    this.triedFull = false;
    this.rest();
  }

  // rest is called when the view comes to rest: the next frame starts a new run.
  rest() {
    this.last = null;
    this.gaps = [];
    this.skip = 0;
  }

  // restCost takes ms, what the still frame takes at full size, as its tiles
  // have measured it so far.
  restCost(ms) {
    this.restMs = ms;
  }

  // start is called before each frame drawn while the view moves. Before the
  // first of a run, the scale at which a draft frame would meet the target by
  // the still frame's cost (a full-quality frame costs fullCost drafts) is
  // taken when it is smaller than the scale held.
  start() {
    if (this.last !== null || this.full || !(this.restMs > 0)) return;
    const want = Math.floor(Math.sqrt(this.targetMs * UP_MARGIN * this.fullCost / this.restMs) / STEP) * STEP;
    if (want < this.scale) this.apply(Math.max(MIN_SCALE, want), false);
  }

  // frame is called with the time, in ms, of each frame drawn while the view
  // moves.
  frame(now) {
    const prev = this.last;
    this.last = now;
    if (prev === null || now - prev > GAP_MS) {
      this.gaps = [];
      return;
    }
    if (this.skip > 0) {
      this.skip--;
      return;
    }
    this.gaps.push(now - prev);
    // A decision reads WINDOW frames, or fewer once they add up to SLOW_SPAN
    // target frames: slow frames are not waited on six at a time.
    const span = this.gaps.reduce((a, b) => a + b, 0);
    if (this.gaps.length < WINDOW && (this.gaps.length < EARLY_MIN || span < this.targetMs * SLOW_SPAN)) return;
    const ms = median(this.gaps);
    this.gaps = [];

    if (this.full) {
      if (this.draftMs > 0) this.fullCost = Math.max(1, ms / this.draftMs);
      if (ms > this.targetMs * DOWN_MARGIN) this.apply(1, false);
      return;
    }
    if (ms > this.targetMs * DOWN_MARGIN) {
      const want = Math.floor(this.scale * Math.sqrt(this.targetMs / ms) / STEP) * STEP;
      this.apply(Math.max(MIN_SCALE, Math.min(want, this.scale - STEP)), false);
    } else if (this.scale < 1) {
      // By the pixel count, or one step where that predicts no room but the
      // frame is well inside the target: a small frame costs more than its
      // pixels.
      const want = Math.floor(this.scale * Math.sqrt(this.targetMs * UP_MARGIN / ms) / STEP) * STEP;
      if (want > this.scale) this.apply(Math.min(1, want), false);
      else if (ms <= this.targetMs * NUDGE) this.apply(Math.min(1, this.scale + STEP), false);
    } else if (ms * this.fullCost <= this.targetMs * UP_MARGIN || (!this.triedFull && ms <= this.targetMs * TRY_FULL)) {
      this.draftMs = ms;
      this.triedFull = true;
      this.apply(1, true);
    }
  }

  apply(scale, full) {
    if (scale === this.scale && full === this.full) return;
    this.scale = scale;
    this.full = full;
    this.skip = SETTLE;
    this.gaps = [];
    this.onChange?.(scale, full);
  }
}
