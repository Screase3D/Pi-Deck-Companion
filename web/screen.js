// The screen of the deck. noVNC draws it.
import RFB from "/novnc/core/rfb.js";
import { words } from "/words.js";

export function openScreen(root, line, ask) {
  const view = root.querySelector("#view");
  const hint = root.querySelector("#hint");
  const clip = document.getElementById("clip");
  const stop = new AbortController();
  const on = (target, type, act) => target.addEventListener(type, act, { signal: stop.signal });
  let rfb = null;
  let over = false;
  let timer = 0;
  let tries = 0;
  let known = "";
  const button = root.querySelector("#size");
  const sizes = document.getElementById("sizes");
  // What the deck shows to everybody, chosen there or in a browser.
  let shown = { size: null, whole: false, refused: false };
  // Chosen here just now, "2048x1200", with "&whole" or "" for the deck's own.
  let wish = null;
  let brief = 0;

  const say = text => {
    hint.hidden = !text;
    hint.textContent = text;
  };

  function open() {
    say(words.looking);
    // noVNC does not pass on why the other side has closed.
    // This tab still wants its monitor if the deck has started anew meanwhile.
    const size = wish ?? remembered();
    const own = monitor();
    const query = [size && `size=${size}`, wish !== null && "now", own && `monitor=${own.join("x")}`].filter(Boolean).join("&");
    wish = null;
    const socket = new WebSocket(`wss://${location.host}/ws/screen?${query}`, ["binary"]);
    let why = 0;
    socket.addEventListener("close", event => { why = event.code; });
    rfb = new RFB(view, socket, { shared: true });
    rfb.scaleViewport = true;
    rfb.background = "transparent";
    rfb.qualityLevel = 7;
    rfb.compressionLevel = 2;
    rfb.focusOnClick = true;
    rfb.addEventListener("connect", () => {
      tries = 0;
      say("");
      rfb.focus();
      offer();
    });
    rfb.addEventListener("disconnect", () => {
      rfb = null;
      if (over)
        return;
      if (why === 4003)
        return ask();
      say(why === 4001 ? words.missing : why === 4002 ? words.broken : words.looking);
      timer = setTimeout(open, Math.min(6000, 700 * 2 ** tries++));
    });
  }

  const seen = () => {
    const canvas = view.querySelector("canvas");
    return canvas ? `${canvas.width}x${canvas.height}` : "";
  };
  // A whole monitor switches off the deck, so only until this tab is closed.
  // Everything else the deck knows itself.
  function remembered() {
    try {
      return sessionStorage.getItem("size") ?? "";
    } catch {
      return "";
    }
  }
  function remember() {
    try {
      if (shown.whole)
        sessionStorage.setItem("size", `${shown.size.join("x")}&whole`);
      else
        sessionStorage.removeItem("size");
    } catch { /* Only for now. */ }
  }
  const called = lines => lines < 1080 ? "HD" : lines < 1440 ? "Full HD" : "QHD";
  function learn(facts) {
    const refused = facts.refused && !shown.refused;
    shown = facts;
    remember();
    button.classList.toggle("lit", !!shown.size);
    button.textContent = shown.whole ? words.sizeShort : shown.size ? called(Math.min(...shown.size)) : "HD";
    if (refused) {
      say(words.sizeNot);
      clearTimeout(brief);
      brief = setTimeout(() => say(""), 2600);
    }
  }
  function choose(size) {
    sizes.close();
    rfb?.focus();
    if (size.includes("whole"))
      fill();
    wish = size;
    // Comes back by itself, with the new one.
    tries = 0;
    rfb?.disconnect();
  }
  // In pixels, not more than the deck can make.
  function monitor() {
    const ratio = window.devicePixelRatio || 1;
    const w = screen.width * ratio;
    const h = screen.height * ratio;
    const less = Math.min(1, 3840 / w, 2160 / h);
    const even = n => Math.round(n * less / 2) * 2;
    return matchMedia("(pointer: fine)").matches && w >= 1200 && h >= 700 ? [even(w), even(h)] : null;
  }
  on(button, "click", async () => {
    const list = sizes.querySelector("#size-list");
    const answer = await fetch("/api/sizes").then(r => r.ok ? r.json() : null).catch(() => null);
    const own = answer?.sizes ?? [];
    const rows = own.map((size, i) => [i ? size.join("x") : "", i ? called(Math.min(...size)) : words.sizePlain, size]);
    const whole = monitor();
    if (whole)
      rows.push([`${whole.join("x")}&whole`, words.sizeWhole, whole, words.sizeWholeText]);
    list.replaceChildren(...rows.map(([value, name, size, more]) => {
      const row = document.createElement("button");
      const here = size.join("x") === seen();
      row.setAttribute("role", "radio");
      row.setAttribute("aria-checked", here);
      row.classList.toggle("on", here);
      const title = document.createElement("b");
      title.textContent = name;
      const pixels = document.createElement("span");
      pixels.textContent = size.join(" × ");
      row.append(title, pixels);
      if (more) {
        const text = document.createElement("small");
        text.textContent = more;
        row.append(text);
      }
      row.addEventListener("click", () => choose(value));
      return row;
    }));
    if (!sizes.open)
      sizes.showModal();
  });
  on(sizes.querySelector("#sizes-close"), "click", () => sizes.close());

  // What was copied here goes over, if the browser allows it.
  async function offer() {
    try {
      const state = await navigator.permissions.query({ name: "clipboard-read" });
      if (state.state === "denied")
        return;
      const text = await navigator.clipboard.readText();
      if (text && text !== known) {
        known = text;
        line.send({ t: "clip", s: text });
      }
    } catch { /* Firefox and Safari want to be asked, the button does that. */ }
  }
  on(window, "focus", offer);

  for (const button of root.querySelectorAll("[data-tap]")) {
    on(button, "click", () => {
      line.send({ t: "tap", k: button.dataset.tap });
      rfb?.focus();
    });
  }
  on(root.querySelector("#full"), "click", fill);
  async function fill() {
    await (document.documentElement.requestFullscreen?.() ?? Promise.resolve()).catch(() => {});
    // Otherwise Esc and the Super key stay with this computer.
    navigator.keyboard?.lock?.(["Escape", "MetaLeft", "MetaRight", "AltLeft", "Tab"]).catch(() => {});
    rfb?.focus();
  }
  const top = document.getElementById("top");
  on(document, "fullscreenchange", () => {
    const full = !!document.fullscreenElement;
    top.hidden = full;
    root.classList.toggle("full", full);
  });

  const field = clip.querySelector("textarea");
  on(root.querySelector("#paste"), "click", () => {
    field.value = "";
    clip.showModal();
    field.focus();
  });
  on(clip.querySelector("#clip-close"), "click", () => clip.close());
  on(clip.querySelector("#clip-send"), "click", () => {
    known = field.value;
    line.send({ t: "clip", s: known });
    clip.close();
    rfb?.focus();
  });

  open();
  return {
    picture: learn,
    // Copied on the deck. Works as long as this window is in front.
    clip(text) {
      if (text === known)
        return;
      known = text;
      navigator.clipboard?.writeText(text).catch(() => {});
    },
    close() {
      over = true;
      clearTimeout(timer);
      clearTimeout(brief);
      stop.abort();
      for (const box of [clip, sizes]) {
        if (box.open)
          box.close();
      }
      if (document.fullscreenElement)
        document.exitFullscreen().catch(() => {});
      top.hidden = false;
      rfb?.disconnect();
      say("");
    },
  };
}
