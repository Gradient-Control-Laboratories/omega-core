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
//
// Documents have a loop, their @duration, and the pages of a group may have documents of different ones.
// The clock runs on past the shortest, which holds its last pose, and wraps when the longest does, so
// every page always shows the same moment. Each page tells the group its document's duration (0 for a
// document with none, which does not loop), and the group's loop is the longest of them: 0, no loop at
// all, if any page has none.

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
//   loop   (seconds) => the group's loop is now this long (0: it does not loop; null: no page has said)
//   channel, now, id  the BroadcastChannel, the wall clock (ms) and the page's name, for tests
// and returns
//   changed()   the reader played, paused or scrubbed the page's clock: send it
//   started()   the page started its clock on its own account: send it as a start, unless the group's
//               clock was started first, or a reader has acted, and then follow that
//   resync()    put the page's clock on the group's, as it is now (after the page held still)
//   duration(seconds)  the page's document has this @duration (0 for none)
//   close()     leaves the group
export function createClockSync({
  group, read, apply, loop, channel, now = Date.now, id = Math.random().toString(36).slice(2),
}) {
  const ch = channel || new BroadcastChannel(`gsl-clock:${group}`);
  let latest = null; // the anchor the group has, as far as this page knows: null until there is one
  let held = null; // its rank
  const durations = new Map(); // page name -> its document's duration, in seconds (0 for none)
  let reported; // the group's loop last passed to loop

  // The group's loop: the longest duration, or 0 if any page has none; null until a page has said.
  function reportLoop() {
    const values = [...durations.values()];
    const seconds = values.length === 0 ? null : values.includes(0) ? 0 : Math.max(...values);
    if (seconds === reported) return;
    reported = seconds;
    loop?.(seconds);
  }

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
    } else if (message.type === "duration" && typeof message.id === "string") {
      if (typeof message.seconds === "number") durations.set(message.id, message.seconds);
      else durations.delete(message.id);
      reportLoop();
    } else if (message.type === "hello") {
      if (latest) ch.postMessage({ type: "clock", state: latest, rank: held });
      if (durations.has(id)) ch.postMessage({ type: "duration", id, seconds: durations.get(id) });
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
    duration(seconds) {
      durations.set(id, seconds);
      ch.postMessage({ type: "duration", id, seconds });
      reportLoop();
    },
    close() {
      ch.postMessage({ type: "duration", id, seconds: null });
      ch.close();
    },
  };
}
