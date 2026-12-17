// The model panel: what the document is made of, down the whole left side of the view.
// Claims (claim-panel.js) has the upper half and the BOM (body-panel.js) the lower, at one
// size of row; a document with no interface model has the BOM alone.
//
// Each half shows and hides itself, by the class "visible". This opens and closes the two
// as one, and says how much of the view's left they take.

let panelEl = null;
let deps = {};
let opened = false; // once, for a document that has claims

// initModelPanel takes the app's hooks:
//   opened()        the panel was opened
//   covers(pixels)  how much of the view it now takes from the left, 0 when closed
export function initModelPanel(options) {
    deps = options;
    panelEl = document.getElementById("model-panel");
    panelEl?.querySelector("#model-panel-header").addEventListener("click", () => setOpen(true));
    panelEl?.querySelector("#model-panel-close").addEventListener("click", () => setOpen(false));
}

// showModelPanel follows a compile. The first document with claims opens the panel;
// after that it stays as it was left.
export function showModelPanel({ claims }) {
    if (!panelEl) return;
    panelEl.querySelector("#model-panel-header").textContent = claims ? "Claims and BOM" : "BOM";
    if (claims && !opened) {
        opened = true;
        setOpen(true);
    }
}

function setOpen(open) {
    panelEl.classList.toggle("open", open);
    if (open) deps.opened?.();
    deps.covers?.(open ? panelEl.offsetWidth : 0);
}
