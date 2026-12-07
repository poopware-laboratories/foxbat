"use strict";
// Used by Hangar and Maintenance.
const view = document.getElementById("view"), toast = document.getElementById("toast");
// Maintenance is one folder further down.
const ROOT = /\/maintenance\/$/.test(location.pathname) ? "../" : "";
let jobs = [], watching = null, shown = null;

function el(tag, props, ...kids) {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(props || {}))
    if (k === "class") e.className = v; else if (k.startsWith("on")) e.addEventListener(k.slice(2), v); else if (v !== null && v !== undefined && v !== false) e.setAttribute(k, v);
  for (const c of kids.flat(9)) if (c !== null && c !== undefined && c !== false) e.append(c);
  return e;
}
async function get(path) { const r = await fetch(ROOT + path, {cache: "no-store"}); if (!r.ok) throw Error("This couldn't be loaded."); return r.json(); }
let toastTimer;
function say(t) { toast.textContent = t; toast.hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => toast.hidden = true, 6000); }
const jobFor = id => jobs.findLast(j => j.app === id && (j.state === "waiting" || j.state === "working"));
const size = n => n > 1e9 ? (n / 1e9).toFixed(1) + " GB" : n > 1e6 ? Math.round(n / 1e6) + " MB" : Math.max(1, Math.round(n / 1e3)) + " KB";
function progress(j) { const i = el("i"); i.style.width = j.percent + "%"; return el("div", {class: "bar"}, i); }
function watch() { if (!watching) watching = setInterval(poll, 1000); poll(); }
async function ask(what, id, how) {
  const r = await fetch(ROOT + "api/do", {method: "POST", headers: {"Content-Type": "application/json"}, body: JSON.stringify({what, id: id || "", how: how || null})});
  if (!r.ok) return say("That didn't work. Try again.");
  watch();
  return r.json();
}
