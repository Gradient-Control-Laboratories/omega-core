// A view sync group: the viewer pages that open with the same ?sync=name show one view. Moving the
// camera in one moves it in the others, through a BroadcastChannel, so a page needs nothing but the
// frames' addresses (two frames of an article, or two windows, on the one origin).
//
// What a page shares is its view state, a plain object the caller reads and applies (the camera rig's
// viewState and applyView): the orbit pivot, the direction and distance to the camera, the lens. It is
// in the viewer's world units, so pages of documents of different scene sizes show the same view. A
// page sends it when its own camera moves and applies the ones it receives, without sending them on, so
// a group never echoes.
//
// Before anyone has moved, the group still has one view: a page frames its own document when it opens,
// and that framing is the group's if no larger scene's is. Every page then opens on the largest scene's
// framing, so none of them shows its document cropped, and which page opened first does not matter. A
// page that joins late asks for the group's view. A reader's move beats any framing.

const CLOSE = 1e-6;

function near(a, b) {
  return Math.abs(a - b) <= CLOSE * Math.max(1, Math.abs(a), Math.abs(b));
}

// sameView tells whether two view states are the one view, to within rounding.
export function sameView(a, b) {
  for (const key of Object.keys(a)) {
    const x = a[key];
    const y = b[key];
    if (Array.isArray(x)) {
      if (!Array.isArray(y) || x.length !== y.length || x.some((v, i) => !near(v, y[i]))) return false;
    } else if (typeof x === "number") {
      if (typeof y !== "number" || !near(x, y)) return false;
    } else if (x !== y) {
      return false;
    }
  }
  return true;
}

// A view has a rank: null for one a reader made, which stands over any framing; for a document's own
// framing, the extent of its scene. outranks tells whether a view of `rank` replaces the one held, of
// rank `held`.
function outranks(rank, held) {
  if (rank === null) return true;
  return held !== null && rank > held;
}

// createViewSync joins the group:
//   group  the group's name; pages with the same one share a view
//   read   () => the page's view state
//   apply  (state) => puts the page on a view state; it may move the camera and raise change events
//   channel  the BroadcastChannel to use, for tests; by default one named for the group
// and returns
//   changed()             the page's camera moved: send its view, unless that is the view the group has
//   reframe(frame, extent)  runs frame, which moves the camera on its own account (a document opening,
//                         whose scene is `extent` wide), without sending it as a reader's move; the
//                         page's framing becomes the group's if no larger scene's is, and otherwise
//                         the group's view is put back
//   close()               leaves the group
export function createViewSync({ group, read, apply, channel }) {
  const ch = channel || new BroadcastChannel(`gsl-view:${group}`);
  let latest = null; // the view the group has, as far as this page knows: null until there is one
  let held = null; // its rank
  let quiet = 0;

  function quietly(fn) {
    quiet++;
    try {
      fn();
    } finally {
      quiet--;
    }
  }

  function put(state) {
    if (!sameView(read(), state)) quietly(() => apply(state));
  }

  function send(state, rank) {
    latest = state;
    held = rank;
    ch.postMessage({ type: "view", state, rank });
  }

  ch.onmessage = (event) => {
    const message = event.data;
    if (!message) return;
    if (message.type === "view" && message.state) {
      const rank = message.rank ?? null;
      if (latest && !outranks(rank, held)) return;
      latest = message.state;
      held = rank;
      put(latest);
    } else if (message.type === "hello" && latest) {
      ch.postMessage({ type: "view", state: latest, rank: held });
    }
  };
  ch.postMessage({ type: "hello" });

  return {
    changed() {
      if (quiet) return;
      const state = read();
      if (latest && sameView(latest, state)) return;
      send(state, null);
    },
    reframe(frame, extent) {
      quietly(frame);
      if (!latest || outranks(extent, held)) send(read(), extent);
      else put(latest);
    },
    close() {
      ch.close();
    },
  };
}
