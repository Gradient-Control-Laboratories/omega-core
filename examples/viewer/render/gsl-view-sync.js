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
//
// A reader's view carries the time it was made (state.at, ms), and a page takes only one newer than the
// one it has. Every page answers a newcomer with the view it knows, which during a drag is already behind
// the reader's: without the time, those answers would turn every page back for a frame. The time is in
// the state, so a page that keeps a view and sends it on, as a book's own script may, sends its time too.
// A view without one is taken as made when it arrives.
//
// A lens named in a page's address (?fov=30) is the group's too. It is a setting of its own, beside the
// view, so it does not take part in the framing's ranking: a page puts the lens on whatever view the
// group has, and frames its document through it, whichever page opened first. If pages name different
// lenses the latest one named wins, in every page. It stands until a reader changes the view.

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
//   setLens  (deg) => puts the page on a lens, keeping the view's size at the pivot (degrees, 0 for
//          orthographic); it may move the camera and raise change events
//   channel  the BroadcastChannel to use, for tests; by default one named for the group
// and returns
//   changed()             the page's camera moved: send its view, unless that is the view the group has
//   reframe(frame, extent)  runs frame, which moves the camera on its own account (a document opening,
//                         whose scene is `extent` wide), without sending it as a reader's move; the
//                         page's framing becomes the group's if no larger scene's is, and otherwise
//                         the group's view is put back
//   lens(deg)             the page's address names a lens: the group's lens is that, in every page
//   close()               leaves the group
export function createViewSync({ group, read, apply, setLens, channel }) {
  const ch = channel || new BroadcastChannel(`gsl-view:${group}`);
  let latest = null; // the view the group has, as far as this page knows: null until there is one
  let held = null; // its rank
  let madeAt = 0; // when a reader made it, in ms
  let quiet = 0;
  let named = null; // the lens an address named, in degrees: null until one has, and after a reader's move
  let namedAt = 0; // when it was named, so that the latest one named wins in every page

  function quietly(fn) {
    quiet++;
    try {
      fn();
    } finally {
      quiet--;
    }
  }

  // The named lens goes on whatever view the page is on: the same size at the pivot, through that lens.
  function putLens() {
    if (named !== null && read().fov !== named) quietly(() => setLens(named));
  }

  function put(state) {
    if (!sameView(read(), state)) quietly(() => apply(state));
    // The view the group has may predate the lens an address named, or come from a page that never
    // heard of it.
    if (named !== null && read().fov !== named) {
      putLens();
      latest = read();
    }
  }

  function send(state, rank) {
    latest = state;
    held = rank;
    post();
  }

  // post tells the group the view this page has, with the time a reader made it.
  function post() {
    ch.postMessage({ type: "view", state: held === null ? { ...latest, at: madeAt } : latest, rank: held });
  }

  // A lens named here or in another page, if it is the latest named. The tie of two named in the same
  // millisecond goes to the wider, so every page lands on the same one.
  function takeLens(deg, at) {
    if (at < namedAt || (at === namedAt && deg <= (named ?? -1))) return;
    named = deg;
    namedAt = at;
    putLens();
    if (latest) latest = read();
  }

  ch.onmessage = (event) => {
    const message = event.data;
    if (!message) return;
    if (message.type === "view" && message.state) {
      const rank = message.rank ?? null;
      if (latest && !outranks(rank, held)) return;
      const { at, ...state } = message.state;
      if (rank === null) {
        const made = at ?? Date.now();
        if (made <= madeAt) return; // an answer to a newcomer, from before the view this page has
        madeAt = made;
      }
      latest = state;
      held = rank;
      if (rank === null) named = null; // a reader's view has the lens the reader chose
      put(latest);
    } else if (message.type === "lens" && typeof message.deg === "number" && typeof message.at === "number") {
      takeLens(message.deg, message.at);
    } else if (message.type === "hello") {
      if (latest) post();
      if (named !== null) ch.postMessage({ type: "lens", deg: named, at: namedAt });
    }
  };
  ch.postMessage({ type: "hello" });

  return {
    changed() {
      if (quiet) return;
      const state = read();
      if (latest && sameView(latest, state)) return;
      named = null;
      madeAt = Math.max(Date.now(), madeAt + 1); // two moves in one millisecond keep their order
      send(state, null);
    },
    reframe(frame, extent) {
      putLens(); // so the document is framed through the group's lens, and sent with it
      quietly(frame);
      if (!latest || outranks(extent, held)) send(read(), extent);
      else put(latest);
    },
    lens(deg) {
      const at = Math.max(Date.now(), namedAt);
      takeLens(deg, at);
      ch.postMessage({ type: "lens", deg, at });
    },
    close() {
      ch.close();
    },
  };
}
