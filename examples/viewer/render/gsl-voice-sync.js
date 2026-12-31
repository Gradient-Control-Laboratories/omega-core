// The voice of a view sync group (?sync=name, gsl-view-sync.js): of the pages in a group, one speaks.
// Pages of one document play the same sound, so two of them sounding at once only double it, a little
// apart. The sound belongs to one page at a time, and a page that does not have it stays silent. It
// travels over a BroadcastChannel of its own.
//
// The first page to start its sound keeps it: a page asks before it starts (start), and is told yes only
// if no other page has it, or it has it itself. Of two that ask together, the earlier wins. A reader's
// choice stands over all of that: turning the sound on in a page (claim) gives that page the voice, and
// silences the one that had it, and muting the page that has it (release) leaves the group silent until
// a reader turns the sound on somewhere. A page that is closed lets go of the voice it has.

// beats tells whether a voice `next` replaces the one `held`. Each is {owner, rank, at}: rank is null for
// a reader's choice, and for a page that started on its own account the time it did. A reader's choice
// replaces any start, and the later of two choices stands; of two starts, the earlier does.
function beats(next, held) {
  if (!held) return true;
  const later = next.at > held.at || (next.at === held.at && String(next.owner) > String(held.owner));
  if (next.rank === null) return held.rank !== null || later;
  if (held.rank === null) return false;
  return next.rank < held.rank || (next.rank === held.rank && String(next.owner) < String(held.owner));
}

// createVoiceSync joins the group's voice:
//   group    the group's name; pages with the same one share a voice
//   silence  () => the page lost the voice it had: stop the sound
//   channel, now, id  the BroadcastChannel, the wall clock (ms) and the page's name, for tests
// and returns
//   start()      the page is about to start its sound on its own account: true if it may, and then it has
//                the voice, unless another page has it
//   claim()      the reader turned the sound on in this page: it has the voice, and the others fall silent
//   release()    the reader muted this page: if it has the voice, nobody does
//   silenced()   another page has the voice, or the reader muted it: this page does not speak
//   close()      leaves the group, letting go of the voice
export function createVoiceSync({
  group, silence, channel, now = Date.now, id = Math.random().toString(36).slice(2),
}) {
  const ch = channel || new BroadcastChannel(`gsl-voice:${group}`);
  let voice = null; // {owner, rank, at}: null until a page has it; its owner is null once a reader muted it

  function send(next) {
    voice = next;
    ch.postMessage({ type: "voice", voice });
  }

  ch.onmessage = (event) => {
    const message = event.data;
    if (!message) return;
    if (message.type === "voice" && message.voice) {
      if (!beats(message.voice, voice)) return;
      const mine = voice?.owner === id;
      voice = message.voice;
      if (mine && voice.owner !== id) silence();
    } else if (message.type === "free") {
      if (voice && voice.owner === message.owner) voice = null;
    } else if (message.type === "hello" && voice) {
      ch.postMessage({ type: "voice", voice });
    }
  };
  ch.postMessage({ type: "hello" });

  return {
    start() {
      if (!voice) {
        const at = now();
        send({ owner: id, rank: at, at });
      }
      return voice.owner === id;
    },
    claim() {
      if (voice && voice.owner === id && voice.rank === null) return;
      send({ owner: id, rank: null, at: now() });
    },
    release() {
      if (!voice || voice.owner !== id) return;
      send({ owner: null, rank: null, at: now() });
    },
    silenced() {
      return voice !== null && voice.owner !== id;
    },
    close() {
      if (voice && voice.owner === id) ch.postMessage({ type: "free", owner: id });
      ch.close();
    },
  };
}
