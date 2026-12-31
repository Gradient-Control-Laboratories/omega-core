// The animation clock of a view sync group (?sync=name, gsl-view-sync.js): the pages in a group show
// one time, and play, pause and scrub together. It travels over a BroadcastChannel of its own.
//
// A clock is not sent tick by tick. What a page shares is an anchor, {time, playing, at}: the time
// the clock showed when it was last played, paused or scrubbed, and the wall clock (Date.now) then.
// Every page reads the time off the anchor, which is time while paused and time + (now - at) while
// playing, so pages that are not drawing, such as one scrolled out of sight, are right again the
// moment they look.
//
// Only a reader's action (play, pause, a scrub) is sent as one, and it stands over anything else. A
// page that starts its clock on its own account (?play) sends that too, as a start with a rank, the
// time it began; the earliest start wins, so pages that start together settle on one clock whichever
// is heard first, and a page that opens late joins the one running. A page that joins late asks for
// the group's clock.

// beats tells whether a clock of `rank` replaces the one held, of rank `held`: a reader's (null)
// always does, and nothing but another reader's replaces it; of two starts, the earlier does.
function beats(rank, held) {
  if (rank === null) return true;
  return held !== null && rank < held;
}

// startedAt is the wall clock time at which a clock would have shown 0, had it played all along.
function startedAt(state) {
  return state.at - state.time * 1000;
}

// createClockSync joins the group's clock:
//   group  the group's name; pages with the same one share a clock
//   read   () => {time, playing}, the page's clock now, in seconds
//   apply  ({time, playing}) => puts the page's clock there, as it is now
//   channel, now  the BroadcastChannel and the wall clock (ms), for tests
// and returns
//   changed()  the reader played, paused or scrubbed the page's clock: send it
//   started()  the page started its clock on its own account: send it as a start, unless the group's
//              clock was started first, or a reader has acted, and then follow that
//   resync()   put the page's clock on the group's, as it is now (after the page held still)
//   close()    leaves the group
export function createClockSync({ group, read, apply, channel, now = Date.now }) {
  const ch = channel || new BroadcastChannel(`gsl-clock:${group}`);
  let latest = null; // the anchor the group has, as far as this page knows: null until there is one
  let held = null; // its rank

  function stamp() {
    return { ...read(), at: now() };
  }

  // follow puts the page on an anchor, as the anchor reads now.
  function follow(state) {
    apply({
      time: state.playing ? state.time + (now() - state.at) / 1000 : state.time,
      playing: state.playing,
    });
  }

  function send(state, rank) {
    latest = state;
    held = rank;
    ch.postMessage({ type: "clock", state, rank });
  }

  ch.onmessage = (event) => {
    const message = event.data;
    if (!message) return;
    if (message.type === "clock" && message.state) {
      const rank = message.rank ?? null;
      if (latest && !beats(rank, held)) return;
      latest = message.state;
      held = rank;
      follow(latest);
    } else if (message.type === "hello" && latest) {
      ch.postMessage({ type: "clock", state: latest, rank: held });
    }
  };
  ch.postMessage({ type: "hello" });

  return {
    changed() {
      send(stamp(), null);
    },
    started() {
      const state = stamp();
      if (!latest || beats(startedAt(state), held)) send(state, startedAt(state));
      else follow(latest);
    },
    resync() {
      if (latest) follow(latest);
    },
    close() {
      ch.close();
    },
  };
}
