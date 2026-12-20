/* Overview themes for the web panel. ES5 only (iOS 8 Safari): var/function, XHR, canvas, -webkit- CSS.
 *
 * The native app (ios/app/Sources/HLSkin*.m) and this file draw the same themes; the server only stores
 * which one is chosen (settings.style). Each theme is a constructor taking the stage element and
 * providing update(S), tick(date), run(on) and stop(). The stage is a 1024x710 box (the iPad's screen
 * above the tab bar) scaled to fit the window, so the layouts are pixel-designed like the app's.
 * Add ?style=<name> to the URL to preview a theme without saving it.
 */

/* script errors are kept here, so a remote check (homelab://websnap in the app) can read them */
var JS_ERRORS = [];
window.onerror = function (m, u, l) { JS_ERRORS.push(m + " @" + String(u).split("/").pop() + ":" + l); };

/* 5x7 dot-matrix font: 7 rows per glyph, low 5 bits per row (16 = left column).
   Same table as kDotChars / kDotBits in ios/app/Sources/HLDotFont.m: change both together. */
var DOT_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 !\"#%&'()*+,-./:;<=>?[]_\u00b0\u00b7\u00d7\u2192", DOT_BITS = [14,17,17,31,17,17,17,30,17,17,30,17,17,30,14,17,16,16,16,17,14,30,17,17,17,17,17,30,31,16,16,30,16,16,31,31,16,16,30,16,16,16,14,17,16,23,17,17,14,17,17,17,31,17,17,17,14,4,4,4,4,4,14,7,2,2,2,2,18,12,17,18,20,24,20,18,17,16,16,16,16,16,16,31,17,27,21,21,17,17,17,17,17,25,21,19,17,17,14,17,17,17,17,17,14,30,17,17,30,16,16,16,14,17,17,17,21,18,13,30,17,17,30,20,18,17,15,16,16,14,1,1,30,31,4,4,4,4,4,4,17,17,17,17,17,17,14,17,17,17,17,17,10,4,17,17,17,21,21,21,10,17,17,10,4,10,17,17,17,17,10,4,4,4,4,31,1,2,4,8,16,31,14,17,19,21,25,17,14,4,12,4,4,4,4,14,14,17,1,2,4,8,31,31,2,4,2,1,17,14,2,6,10,18,31,2,2,31,16,30,1,1,17,14,6,8,16,30,17,17,14,31,1,2,4,8,8,8,14,17,17,14,17,17,14,14,17,17,15,1,2,12,0,0,0,0,0,0,0,4,4,4,4,4,0,4,10,10,0,0,0,0,0,10,10,31,10,31,10,10,24,25,2,4,8,19,3,12,18,20,8,21,18,13,4,4,8,0,0,0,0,2,4,8,8,8,4,2,8,4,2,2,2,4,8,0,4,21,14,21,4,0,0,4,4,31,4,4,0,0,0,0,0,12,4,8,0,0,0,31,0,0,0,0,0,0,0,0,12,12,0,1,2,4,8,16,0,0,12,12,0,12,12,0,0,12,12,0,12,4,8,2,4,8,16,8,4,2,0,0,31,0,31,0,0,8,4,2,1,2,4,8,14,17,1,2,4,0,4,14,8,8,8,8,8,14,14,2,2,2,2,2,14,0,0,0,0,0,0,31,12,18,18,12,0,0,0,0,0,0,4,0,0,0,0,17,10,4,10,17,0,0,4,2,31,2,4,0];
function dotIndex(ch) {
  var i = DOT_CHARS.indexOf(ch.toUpperCase());
  return i < 0 ? DOT_CHARS.indexOf("?") : i;
}
function dotW(t, p) { return t.length ? (t.length * 6 - 1) * p : 0; }
function dotDraw(c, t, x, y, p, d, round, on, off) {
  var k, row, col, i, bits, lit, pass, inset = (p - d) / 2;
  for (pass = off ? 0 : 1; pass < 2; pass++) {
    c.fillStyle = pass ? on : off;
    for (k = 0; k < t.length; k++) {
      i = dotIndex(t.charAt(k));
      for (row = 0; row < 7; row++) {
        bits = DOT_BITS[i * 7 + row];
        for (col = 0; col < 5; col++) {
          lit = (bits >> (4 - col)) & 1;
          if (!!lit !== (pass === 1)) continue;
          if (round) { c.beginPath(); c.arc(x + (k * 6 + col) * p + p / 2, y + row * p + p / 2, d / 2, 0, 6.2832); c.fill(); }
          else c.fillRect(x + (k * 6 + col) * p + inset, y + row * p + inset, d, d);
        }
      }
    }
  }
}
function canvas(w, h) { var c = document.createElement("canvas"); c.width = Math.max(1, Math.ceil(w)); c.height = Math.max(1, Math.ceil(h)); return c; }
function dotCanvas(t, p, d, round, on, off, glow) {
  var pad = glow ? 6 : 0, cv = canvas(dotW(t, p) + 2 * pad, 7 * p + 2 * pad), c = cv.getContext("2d");
  if (glow) { c.shadowColor = glow; c.shadowBlur = 5; }
  dotDraw(c, t, pad, pad, p, d, round, on, off);
  return cv;
}

/* ---------------- small helpers ---------------- */
function mk(tag, cls, parent, html) {
  var e = document.createElement(tag);
  if (cls) e.className = cls;
  if (html != null) e.innerHTML = html;
  if (parent) parent.appendChild(e);
  return e;
}
function css(e, o) { for (var k in o) e.style[k] = o[k]; return e; }
function xform(e, t) { e.style.webkitTransform = t; e.style.transform = t; }
function rnd(seed) { var s = seed; return function () { s = (s * 1103515245 + 12345) % 2147483648; return ((s >> 16) & 32767) / 32767; }; }
function hosts(S) { return (S.hosts || []).slice(0, 4); }
function problems(S) { var o = [], i; for (i = 0; i < (S.alerts || []).length; i++) o.push(S.alerts[i].text); return o; }
function hstatus(h) {
  return !h.reachable ? "Unreachable" : h.critical ? h.critical + " critical" :
         h.warnings ? h.warnings + " warning" + (h.warnings > 1 ? "s" : "") : "Healthy";
}
function third(h) {   // [label, value text, percent for a bar]
  return h.temp_c != null ? ["Temp", Math.round(h.temp_c * 9 / 5 + 32) + "°F", h.temp_c] : ["Disk", Math.round(h.disk) + "%", h.disk];
}
function uptime(s) { return Math.floor(s / 86400) + "d " + Math.floor(s % 86400 / 3600) + "h"; }
function hm(d) { return (d.getHours() % 12 || 12) + ":" + pad(d.getMinutes()); }
function ampm(d) { return d.getHours() < 12 ? "AM" : "PM"; }
function longDate(d) { return DAYS[d.getDay()] + ", " + MONTHS[d.getMonth()] + " " + d.getDate(); }
function wxLine(w) { return w ? w.temp_f + "°F · " + w.text : ""; }
function stateColor(st) { return st === "crit" ? "#ff3b30" : st === "warn" ? "#ff9f0a" : st === "ok" ? "#34c759" : "#8e8e93"; }
function chipName(c) { return String(c.label).split(" · ")[0]; }
function moonPhase(d) { var p = ((d.getTime() / 1000 - 947182440) / 86400 % 29.530588853) / 29.530588853; return p < 0 ? p + 1 : p; }
function debugOpt(k) { var m = location.search.match(new RegExp("[?&]" + k + "=([^&]+)")); return m ? decodeURIComponent(m[1]) : null; }
// minutes since local midnight of an ISO time, or of now
function minuteOf(iso) { var d = iso ? new Date(Date.parse(iso)) : new Date(); return d.getHours() * 60 + d.getMinutes() + d.getSeconds() / 60; }
function nowMinute() { var h = debugOpt("hour"); return h != null ? parseFloat(h) * 60 : minuteOf(null); }
function wxCode(S) { var c = debugOpt("wx"); return c != null ? parseInt(c, 10) : (S.weather ? S.weather.code : 0); }
function isRain(c) { return (c >= 51 && c <= 67) || (c >= 80 && c <= 82) || c >= 95; }
function isSnow(c) { return (c >= 71 && c <= 77) || c === 85 || c === 86; }

/* ---------------- theme registry, stage, switching ---------------- */
var THEMES = ["classic", "cluster", "departures", "aurora", "rack", "window", "pixel", "bedside"],
    THEME_TITLES = { classic: "Classic", cluster: "Instrument Cluster", departures: "Departure Board", aurora: "Aurora",
                     rack: "Server Rack", window: "Live Window", pixel: "Pixel Art", bedside: "Bedside" },
    THEME_BLURBS = { classic: "Cards, light or dark", cluster: "Gauges and warning lights", departures: "Split-flap board",
                     aurora: "Northern lights by health", rack: "Faceplates and blinking LEDs", window: "The real sky and weather",
                     pixel: "Little server characters", bedside: "Dim red, quiet at night" },
    // a tiny painted swatch per theme for the settings picker
    THEME_SWATCH = { classic: "-webkit-linear-gradient(-45deg,#dce8ff,#f2f2f7 50%,#ffebda)",
                     cluster: "-webkit-radial-gradient(50% 40%,circle,#2a2f37,#07080a 70%)",
                     departures: "-webkit-linear-gradient(top,#151516,#0a0a0b)",
                     aurora: "-webkit-linear-gradient(top,#030614,#0a1a2e 45%,#1e6e58 70%,#050913)",
                     rack: "-webkit-linear-gradient(top,#2b2e33,#16181b)",
                     window: "-webkit-linear-gradient(top,#2f7fd6,#a9d4f5 70%,#4e6e57 71%)",
                     pixel: "-webkit-linear-gradient(top,#121530,#323a78 60%,#3fae5a 61%)",
                     bedside: "#000" },
    SKIN = null, SKIN_NAME = "classic", SKIN_RUNNING = true;

function themeName(S) {
  var p = debugOpt("style");
  if (p && THEMES.indexOf(p) >= 0) return p;
  return S && S.style && THEMES.indexOf(S.style) >= 0 ? S.style : "classic";
}
function themeIsDark(S) {
  var n = themeName(S);
  if (n === "classic") return S.theme === "dark";
  if (n === "window") return !S.daylight;
  return true;
}
function fitStage() {
  var st = document.getElementById("stage"), inner = document.getElementById("stagein");
  if (!st) return;
  var sc = Math.min(window.innerWidth / 1024, (window.innerHeight - 58) / 710);
  xform(inner, "scale(" + sc + ")");
  css(inner, { left: Math.max(0, (window.innerWidth - 1024 * sc) / 2) + "px" });
}
window.addEventListener("resize", fitStage, false);
window.addEventListener("orientationchange", fitStage, false);

var SKINS = {};   // filled below: name -> constructor
function applyTheme(S) {
  var n = themeName(S), inner = document.getElementById("stagein");
  document.body.className = (themeIsDark(S) ? "dark " : "") + "st-" + n;
  if (n !== SKIN_NAME) {
    if (SKIN) SKIN.stop();
    SKIN = null; SKIN_NAME = n;
    inner.innerHTML = ""; inner.style.cssText = ""; inner.className = ""; inner.onclick = null;
    if (n !== "classic" && SKINS[n]) {
      SKIN = new SKINS[n](inner);
      SKIN.run(SKIN_RUNNING);
    }
    fitStage();
  }
  if (SKIN) { SKIN.update(S); SKIN.tick(new Date()); }
}
function themeTick(d) { if (SKIN) SKIN.tick(d); }
function themeRun(on) { SKIN_RUNNING = on; if (SKIN) SKIN.run(on); }

/* bedside: the tab bar fades out after 12 s untouched */
var LAST_TOUCH = new Date().getTime();
document.addEventListener("touchstart", function () { LAST_TOUCH = new Date().getTime(); }, false);
document.addEventListener("mousedown", function () { LAST_TOUCH = new Date().getTime(); }, false);
setInterval(function () {
  var bar = document.getElementById("bar");
  if (bar) bar.style.opacity = SKIN_NAME === "bedside" && TAB === "overview" && new Date().getTime() - LAST_TOUCH > 12000 ? "0" : "1";
}, 1000);

/* the settings picker: one tile per theme */
function themePicker(S) {
  var cur = themeName(S), h = '<div class="tpick">', i, n;
  for (i = 0; i < THEMES.length; i++) {
    n = THEMES[i];
    h += '<a class="tile' + (n === cur ? " on" : "") + '" href="javascript:void(0)" onclick="setSetting(\'style\',\'' + n + '\')">' +
         '<span class="sw" style="background:' + THEME_SWATCH[n] + '"><span class="mini mini-' + n + '"></span></span>' +
         '<b>' + THEME_TITLES[n] + '</b><small>' + THEME_BLURBS[n] + '</small></a>';
  }
  return h + "</div>";
}

/* ---------------- CSS: the stage, the picker, each theme, and the sheets/bar palette per theme ---------------- */
var THEME_PALETTE = {   // bg, card, text, sub, accent, bar  (same as HLTheme.m)
  cluster: ["#07080a", "#15181d", "#eef1f5", "#7d8694", "#ff6a1f", "rgba(14,16,19,.97)"],
  departures: ["#0b0b0c", "#171718", "#f2f1ec", "#8b8a84", "#ffcc00", "rgba(16,16,17,.97)"],
  aurora: ["#050b16", "#0e1a2c", "#e9f3ff", "#8ea3bf", "#4febb5", "rgba(8,16,30,.97)"],
  rack: ["#0e0f11", "#1d1f23", "#e6e8eb", "#8a9099", "#35c6ff", "rgba(18,19,22,.97)"],
  pixel: ["#1b1d33", "#262a48", "#f6f3e8", "#98a6c8", "#4aa8ff", "rgba(27,29,51,.98)"],
  bedside: ["#000", "#0e0303", "#c23a2c", "#74241c", "#d8432f", "rgba(0,0,0,.98)"],
  window: ["#060b18", "#131b2e", "#eef2fa", "#8a94ad", "#5aa2ff", "rgba(10,16,32,.97)"]
};
(function () {
  var c = "#stage{position:fixed;left:0;top:0;right:0;bottom:58px;overflow:hidden;display:none;z-index:1}" +
    "#stagein{position:absolute;top:0;width:1024px;height:710px;overflow:hidden;-webkit-transform-origin:0 0;transform-origin:0 0}" +
    "body[class*=st-]:not(.st-classic) #stage{display:block}" +
    "body[class*=st-]:not(.st-classic) #hdr,body[class*=st-]:not(.st-classic) #cards,body[class*=st-]:not(.st-classic) #chips{display:none}" +
    "#bar{-webkit-transition:opacity 1s;transition:opacity 1s}" +
    ".tpick{padding:14px 6px 4px 14px;overflow:hidden}" +
    ".tile{display:inline-block;vertical-align:top;width:23%;margin:0 2% 14px 0;color:inherit;word-wrap:break-word}" +   /* inline-block, not float: tiles of different heights stay in rows */
    "@media (max-width:700px){.tile{width:31%}}@media (max-width:460px){.tile{width:47%;margin-right:3%}.tpick{padding:12px 0 2px 12px}}" +
    ".tile .sw{display:block;height:96px;border-radius:10px;border:1px solid rgba(128,128,128,.3);position:relative;overflow:hidden}" +
    ".tile.on .sw{border:3px solid #0a84ff}" +
    ".tile b{display:block;font-size:15px;margin-top:7px}.tile small{display:block;font-size:12px;color:#8e8e93;margin-top:2px}" +
    ".tile.on b{color:#0a84ff}" +
    ".mini{position:absolute;left:0;top:0;right:0;bottom:0}" +
    ".mini-cluster{background:-webkit-radial-gradient(28% 50%,circle,transparent 15px,#ff6a1f 16px,transparent 17px),-webkit-radial-gradient(72% 50%,circle,transparent 15px,#ff6a1f 16px,transparent 17px)}" +
    ".mini-departures{background:-webkit-repeating-linear-gradient(left,#222 0,#222 7px,transparent 7px,transparent 9px);opacity:.9;top:30px;bottom:30px;left:10px;right:10px}" +
    ".mini-rack{background:-webkit-repeating-linear-gradient(top,#3a3d42 0,#3a3d42 18px,#0d0e10 18px,#0d0e10 22px);left:8px;right:8px;top:6px;bottom:6px}" +
    ".mini-bedside:after{content:'5:44';position:absolute;left:0;right:0;top:30px;text-align:center;color:#c23a2c;font-size:28px;font-weight:300}" +
    ".mini-pixel{background:-webkit-linear-gradient(left,transparent 20%,#b8c2d8 20%,#b8c2d8 30%,transparent 30%,transparent 45%,#6c7be0 45%,#6c7be0 55%,transparent 55%,transparent 70%,#f2a65a 70%,#f2a65a 80%,transparent 80%);top:38px;bottom:38px}";
  var n, p;
  for (n in THEME_PALETTE) {
    p = THEME_PALETTE[n];
    var b = "body.st-" + n;
    c += b + "{background:" + p[0] + ";color:" + p[2] + "}" +
      b + " .sheet{background:" + p[0] + "}" + b + " .group," + b + " #mbox{background:" + p[1] + "}" +
      b + " .sub," + b + " .dim," + b + " .sheet h3," + b + " .item .r," + b + " .item .small," + b + " .tile small{color:" + p[3] + "}" +
      b + " #bar{background:" + p[5] + ";border-top-color:rgba(255,255,255,.06)}" + b + " #bar a{color:" + p[3] + "}" +
      b + " #bar a.on," + b + " a," + b + " .tile.on b{color:" + p[4] + "}" + b + " .tile.on .sw{border-color:" + p[4] + "}" +
      b + " .btn{background:" + p[4] + ";color:" + (n === "departures" ? "#111" : "#fff") + "}" +
      b + " .seg{background:" + p[1] + "}" + b + " .seg a.on{background:" + p[4] + ";color:#fff}" +
      b + " .item{border-bottom-color:rgba(255,255,255,.07)}" +
      b + " #arm{background:" + (n === "bedside" ? "#2a0a08" : p[4]) + ";color:" + (n === "bedside" ? "#c23a2c" : n === "departures" ? "#111" : "#fff") + "}";
  }
  // Live Window in daylight: a light palette
  c += "body.st-window:not(.dark){background:#eef4fa;color:#13202d}body.st-window:not(.dark) .sheet{background:#eef4fa}" +
       "body.st-window:not(.dark) .group,body.st-window:not(.dark) #mbox{background:#fff}" +
       "body.st-window:not(.dark) #bar{background:rgba(249,249,251,.97)}body.st-window:not(.dark) #bar a.on,body.st-window:not(.dark) a{color:#0a84ff}" +
       "body.st-window:not(.dark) .sub,body.st-window:not(.dark) .sheet h3,body.st-window:not(.dark) .item .r{color:#5d6b78}" +
       "body.st-window:not(.dark) .item{border-bottom-color:rgba(0,0,0,.08)}";
  // shared bits for theme content
  c += ".abs{position:absolute}.glass{position:absolute;border-radius:18px;border:1px solid rgba(255,255,255,.12);padding:12px 16px;-webkit-box-sizing:border-box}" +
    ".glass .t{font-size:20px;font-weight:600;white-space:nowrap}.glass .u{font-size:13px;margin-top:2px;white-space:nowrap;overflow:hidden}" +
    ".glass .st{position:absolute;right:16px;top:16px;font-size:13px;font-weight:600}.glass .st i{display:inline-block;width:8px;height:8px;border-radius:4px;margin-right:5px;vertical-align:0}" +
    ".glass .r{position:relative;height:26px;margin-top:2px}.glass .r .l{position:absolute;left:0;top:4px;font-size:13px;font-weight:500}" +
    ".glass .r .tr{position:absolute;left:46px;right:60px;top:11px;height:5px;border-radius:3px}.glass .r .tr i{display:block;height:5px;border-radius:3px;-webkit-transition:width .8s}" +
    ".glass .r .v{position:absolute;right:0;top:3px;font-size:14px;font-weight:600}.glass .f{position:absolute;left:16px;bottom:12px;font-size:12px;font-weight:500}" +
    ".gchip{display:inline-block;border-radius:15px;border:1px solid rgba(255,255,255,.12);padding:0 13px;height:34px;line-height:34px;margin-right:8px;font-size:13px;font-weight:500}" +
    ".gchip i{display:inline-block;width:8px;height:8px;border-radius:4px;margin-right:7px;vertical-align:0}" +
    "@-webkit-keyframes blink{0%,49%{opacity:1}50%,100%{opacity:.15}}@keyframes blink{0%,49%{opacity:1}50%,100%{opacity:.15}}" +
    "@-webkit-keyframes pulse{from{opacity:1}to{opacity:.25}}@keyframes pulse{from{opacity:1}to{opacity:.25}}" +
    ".paused *,.paused{-webkit-animation-play-state:paused!important;animation-play-state:paused!important}";
  var s = document.createElement("style");
  s.appendChild(document.createTextNode(c));
  document.getElementsByTagName("head")[0].appendChild(s);
})();

/* glass host cards and chips, shared by aurora and window. g = [bg, border, text, sub, track, fill] */
function glassCards(parent, S, g, top) {
  var hs = hosts(S), i, h, t, html, x, w = (1024 - 64 - 42) / 4, rows, k;
  parent.innerHTML = "";
  for (i = 0; i < hs.length; i++) {
    h = hs[i]; t = third(h);
    x = 32 + i * (w + 14);
    rows = [["CPU", h.cpu, Math.round(h.cpu) + "%"], ["RAM", h.ram, Math.round(h.ram) + "%"], [t[0], t[2], t[1]]];
    html = '<div class="t">' + esc(h.title) + '</div><div class="u" style="color:' + g[3] + '">' + esc(h.subtitle) +
      (h.battery ? " " + batt(h.battery) : "") + '</div>' +
      '<div class="st" style="color:' + (h.state === "ok" ? g[3] : stateColor(h.state)) + '"><i style="background:' + stateColor(h.state) + '"></i>' + hstatus(h) + '</div>' +
      '<div style="height:10px"></div>';
    for (k = 0; k < 3; k++)
      html += '<div class="r"><span class="l" style="color:' + g[3] + '">' + rows[k][0] + '</span><span class="tr" style="background:' + g[4] + '"><i style="width:' +
        Math.max(3, Math.min(100, rows[k][1])) + '%;background:' + (rows[k][1] > 85 ? "#ff3b30" : rows[k][1] > 70 ? "#ff9f0a" : g[5]) + '"></i></span><span class="v">' + rows[k][2] + '</span></div>';
    html += '<div class="f" style="color:' + g[3] + '">up ' + uptime(h.uptime_s) + ' · ' + h.apps_running + '/' + h.apps_total + ' apps · ' + h.tailscale + '</div>';
    var card = mk("div", "glass", parent, html);
    css(card, { left: x + "px", top: top + "px", width: w + "px", height: "178px", background: g[0], color: g[2],
                borderColor: h.state === "warn" || h.state === "crit" ? stateColor(h.state) : g[1] });
    card.setAttribute("onclick", "openHost('" + h.id + "')");
  }
  var chips = mk("div", "abs", parent), c;
  css(chips, { left: "32px", top: (top + 192) + "px", right: "32px", whiteSpace: "nowrap", overflow: "hidden" });
  html = "";
  for (i = 0; i < (S.chips || []).length; i++) {
    c = S.chips[i];
    html += '<span class="gchip" style="background:' + g[0] + ';border-color:' + g[1] + ';color:' + g[2] + '"><i style="background:' +
      stateColor(c.state) + '"></i>' + batt(c.battery) + esc(c.label) + '</span>';
  }
  chips.innerHTML = html;
}

/* ======================= Bedside ======================= */
SKINS.bedside = function (root) {
  css(root, { background: "#000" });
  var clock = mk("div", "abs", root), date = mk("div", "abs", root), prob = mk("div", "abs", root), more = mk("div", "abs", root),
      bats = mk("div", "abs", root), S0 = null;
  css(clock, { left: 0, right: 0, top: "150px", textAlign: "center", color: "#c23a2c", fontSize: "210px", fontWeight: 300, lineHeight: "230px", letterSpacing: "-4px" });
  css(date, { left: 0, right: 0, top: "392px", textAlign: "center", color: "#74241c", fontSize: "24px" });
  css(prob, { left: "60px", right: "60px", top: "482px", textAlign: "center", fontSize: "24px", fontWeight: 500 });
  css(more, { left: "60px", right: "60px", top: "518px", textAlign: "center", fontSize: "17px", color: "#74241c" });
  css(bats, { left: 0, right: 0, top: "660px", textAlign: "center", fontSize: "14px", color: "#74241c", opacity: 0.75 });
  prob.onclick = function () { if (S0 && S0.alerts.length && S0.alerts[0].host) openHost(S0.alerts[0].host); };
  this.update = function (S) {
    S0 = S;
    var p = problems(S), i, h = [], c;
    prob.innerHTML = p.length ? esc(p[0]) : "";
    prob.style.color = S.critical ? "#ff3020" : "#e0602a";
    more.innerHTML = p.length > 1 ? "and " + (p.length - 1) + " more" : "";
    for (i = 0; i < hosts(S).length; i++) if (S.hosts[i].battery) h.push(batt(S.hosts[i].battery) + esc(S.hosts[i].title) + " " + S.hosts[i].battery.level + "%");
    for (i = 0; i < (S.chips || []).length; i++) { c = S.chips[i]; if (c.battery) h.push(batt(c.battery) + esc(c.label)); }
    bats.innerHTML = h.join('<span style="display:inline-block;width:28px"></span>');
  };
  this.tick = function (d) {
    clock.innerHTML = hm(d) + '<span style="font-size:34px;letter-spacing:0;color:#74241c;margin-left:8px">' + ampm(d) + "</span>";
    date.innerHTML = longDate(d) + (S0 && S0.weather ? "  ·  " + S0.weather.temp_f + "°F" : "");
  };
  this.run = function () {};
  this.stop = function () {};
};

/* ======================= Departure board ======================= */
SKINS.departures = function (root) {
  var WHEEL = " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.:-/%°+&'×<>", running = true, shown = false, S0 = null, self = this;
  css(root, { background: "-webkit-linear-gradient(top,#151516,#0a0a0b)" });
  mk("style", null, root,
    ".fl{position:absolute;display:block;border-radius:2.5px;background:-webkit-linear-gradient(top,#222224 50%,#1a1a1c 50%);" +
    "font-family:'DIN Condensed','DINCondensed-Bold','Arial Narrow',sans-serif;font-weight:700;text-align:center;color:#f2f1ec;overflow:hidden}" +
    ".fl:after{content:'';position:absolute;left:0;right:0;top:50%;height:1px;margin-top:-.5px;background:#050505}" +
    ".fl.go{-webkit-animation:flap .07s linear;animation:flap .07s linear}" +
    "@-webkit-keyframes flap{0%{-webkit-transform:scaleY(1)}50%{-webkit-transform:scaleY(.05)}100%{-webkit-transform:scaleY(1)}}" +
    "@keyframes flap{0%{transform:scaleY(1)}50%{transform:scaleY(.05)}100%{transform:scaleY(1)}}" +
    ".bh{position:absolute;color:#ffcc00;font-family:'DIN Condensed','Arial Narrow',sans-serif;font-weight:700;font-size:16px}" +
    ".brule{position:absolute;left:28px;right:28px;height:1px;background:#2c2c2e}" +
    "@-webkit-keyframes tick{from{-webkit-transform:translateX(0)}to{-webkit-transform:translateX(-100%)}}" +
    "@keyframes tick{from{transform:translateX(0)}to{transform:translateX(-100%)}}");
  function row(x, y, n, w, h, gap) {
    var cells = [], i, e;
    for (i = 0; i < n; i++) {
      e = mk("b", "fl", root);
      css(e, { left: (x + i * (w + gap)) + "px", top: y + "px", width: w + "px", height: h + "px", lineHeight: (h * 1.12) + "px", fontSize: (h * 0.86) + "px" });
      cells.push({ el: e, ch: " ", color: "#f2f1ec", gen: 0, target: " ", tcolor: "#f2f1ec" });
    }
    return { cells: cells, x: x, y: y, w: n * (w + gap) - gap };
  }
  function flip(cell, ch, color, delay) {
    if (cell.target === ch && cell.tcolor === color) return;   // already showing it, or spinning toward it
    cell.target = ch; cell.tcolor = color;
    var gen = ++cell.gen;
    if (!running || !shown) { cell.ch = ch; cell.color = color; cell.el.innerHTML = ch === " " ? "" : esc(ch); cell.el.style.color = color; return; }
    var from = WHEEL.indexOf(cell.ch), to = WHEEL.indexOf(ch), path = [], n, k;
    if (from >= 0 && to >= 0 && from !== to) {
      n = (to - from + WHEEL.length) % WHEEL.length;
      for (k = Math.max(1, n - 3); k < n; k++) path.push(WHEEL.charAt((from + k) % WHEEL.length));
    }
    path.push(ch);
    var i = 0;
    function step() {
      if (gen !== cell.gen || i >= path.length) return;
      var c = path[i++], last = i === path.length;
      cell.el.className = "fl";
      void cell.el.offsetWidth;          // restart the animation
      cell.el.className = "fl go";
      setTimeout(function () {
        if (gen !== cell.gen) return;
        cell.ch = c; cell.el.innerHTML = c === " " ? "" : esc(c);
        if (last) { cell.color = color; cell.el.style.color = color; }
      }, 35);
      setTimeout(step, 75);
    }
    setTimeout(step, delay * 1000);
  }
  function setText(r, t, color, right, delay) {
    t = String(t).toUpperCase();
    var n = r.cells.length, i, ch, padn;
    if (t.length > n) t = t.slice(0, n);
    padn = right ? n - t.length : 0;
    for (i = 0; i < n; i++) {
      ch = i >= padn && i - padn < t.length ? t.charAt(i - padn) : " ";
      if (WHEEL.indexOf(ch) < 0) ch = " ";
      flip(r.cells[i], ch, color, delay + i * 0.025);
    }
  }
  function label(t, x, y, size, color) { var e = mk("div", "bh", root, t); css(e, { left: x + "px", top: y + "px", fontSize: size + "px", color: color || "#ffcc00" }); return e; }
  var X = 28, ROWY = 150, ROWH = 48, SVCY = 400, CW = 17, CG = 2, GAP = 16, HC = [2, 10, 10, 4, 4, 5, 10], SC = [12, 9];
  function colX(cols, k, x) { for (var i = 0; i < k; i++) x += cols[i] * (CW + CG) - CG + GAP; return x; }
  label("DEPARTURES", X, 18, 46);
  var sub = label("", X, 70, 20, "#a9a79f"), foot = label("", X, 640, 18, "#a9a79f");
  // clock flaps
  var right = 1024 - X, sx = right - 2 * 26 - 3, ss = row(sx, 18 + 62 - 38, 2, 26, 38, 3),
      mx = sx - 14 - 2 * 42 - 3, mm = row(mx, 18, 2, 42, 62, 3), hx = mx - 22 - 2 * 42 - 3, hh = row(hx, 18, 2, 42, 62, 3);
  var colon = label(":", hx + 2 * 42 + 3, 20, 52); css(colon, { width: "22px", textAlign: "center" });
  mk("div", "brule", root).style.top = "108px";
  var heads = ["PL", "DESTINATION", "VIA", "CPU", "RAM", "TEMP/DISK", "REMARKS"], hostRows = [], svcRows = [], r, k;
  for (k = 0; k < heads.length; k++) label(heads[k], colX(HC, k, X), 118, 16);
  for (r = 0; r < 4; r++) { var cols = []; for (k = 0; k < 7; k++) cols.push(row(colX(HC, k, X), ROWY + r * ROWH, HC[k], CW, 34, CG)); hostRows.push(cols); }
  mk("div", "brule", root).style.top = (SVCY - 34) + "px";
  var colW = colX(SC, 2, 0) - GAP;
  for (k = 0; k < 2; k++) { label("SERVICE", X + k * (colW + 60), SVCY - 26, 16); label("STATUS", colX(SC, 1, X + k * (colW + 60)), SVCY - 26, 16); }
  for (k = 0; k < 6; k++) {
    var x0 = X + Math.floor(k / 3) * (colW + 60), y = SVCY + (k % 3) * ROWH;
    svcRows.push([row(x0, y, SC[0], CW, 34, CG), row(colX(SC, 1, x0), y, SC[1], CW, 34, CG)]);
  }
  // notice ticker
  var panel = mk("div", "abs", root), plate = label("NOTICE", X + 8, 574, 18, "#0b0b0c"), clip = mk("div", "abs", root), tape = mk("div", "abs", clip), tickerText = "";
  css(panel, { left: X + "px", top: "562px", width: (1024 - 2 * X) + "px", height: "51px", background: "#070605", borderRadius: "4px", border: "1px solid #2a2a2c" });
  css(plate, { background: "#ffcc00", width: "84px", height: "27px", lineHeight: "30px", textAlign: "center" });
  css(clip, { left: (X + 104) + "px", top: "570px", width: (1024 - 2 * X - 112) + "px", height: "35px", overflow: "hidden" });
  var offDots = dotCanvas(new Array(40).join("8888888"), 5, 4, true, "rgba(0,0,0,0)", "#2a1b06");
  clip.insertBefore(offDots, tape); css(offDots, { position: "absolute", left: 0, top: 0 });
  css(tape, { left: 0, top: 0, whiteSpace: "nowrap", paddingLeft: clip.style.width });
  var bats = mk("div", "abs", root);
  var hostIds = [];
  root.onclick = function (e) {
    var rect = root.getBoundingClientRect(), sc = rect.width / 1024, y = (e.clientY - rect.top) / sc, i;
    for (i = 0; i < hostIds.length; i++) if (y > ROWY + i * ROWH - 5 && y < ROWY + (i + 1) * ROWH - 5 && hostIds[i]) { openHost(hostIds[i]); return; }
  };
  function via(h) { var s = String(h.subtitle).split(" · ")[0].toUpperCase(); if (s.length > 10) { s = s.split(" "); s = s[s.length - 1]; } return s; }
  function setTicker(t) {
    if (t === tickerText) return;
    tickerText = t;
    tape.innerHTML = "";
    var cv = dotCanvas(t, 5, 4, true, "#ffb000", null, null);
    tape.appendChild(cv);
    var w = cv.width + parseInt(clip.style.width, 10);
    tape.style.webkitAnimation = "tick " + (w / 70) + "s linear infinite";
    tape.style.animation = "tick " + (w / 70) + "s linear infinite";
  }
  this.update = function (S) {
    S0 = S;
    var hs = hosts(S), i, h, st, remark, rc, vals, chips = S.chips || [], c, name, status, sc, html = "";
    hostIds = [];
    for (i = 0; i < 4; i++) {
      h = hs[i];
      hostIds.push(h ? h.id : "");
      remark = ""; rc = "#f2f1ec";
      if (h) {
        if (!h.reachable) { remark = "CANCELLED"; rc = "#ff4a3d"; }
        else if (h.state === "crit") { remark = "DISRUPTED"; rc = "#ff4a3d"; }
        else if (h.state === "warn") { remark = "DELAYED " + h.warnings; rc = "#ffb020"; }
        else { remark = "ON TIME"; rc = "#7be38e"; }
        if (h.battery) html += '<span class="abs" style="left:' + (hostRows[i][6].x + hostRows[i][6].w + 8) + 'px;top:' + (ROWY + i * ROWH + 9) + 'px;color:#f2f1ec">' + batt(h.battery) + "</span>";
      }
      vals = h ? [String(i + 1), h.title, via(h), Math.round(h.cpu) + "%", Math.round(h.ram) + "%", third(h)[1], remark] : ["", "", "", "", "", "", ""];
      for (k = 0; k < 7; k++) setText(hostRows[i][k], vals[k], k === 6 ? rc : (k === 0 ? "#ffcc00" : "#f2f1ec"), k === 0 || (k >= 3 && k <= 5), k * 0.06 + i * 0.05);
    }
    for (i = 0; i < svcRows.length; i++) {
      c = chips[i];
      name = c ? chipName(c) : "";
      st = c ? c.state : "";
      if (c && c.battery) name = name.replace(/ \d+%$/, "");
      status = !c ? "" : st === "ok" ? "ON TIME" : st === "warn" ? "DELAYED" : st === "crit" ? "CANCELLED" : "NO INFO";
      if (c && c.battery && st === "ok") status = c.battery.level + "%";
      sc = st === "ok" ? "#7be38e" : st === "warn" ? "#ffb020" : st === "crit" ? "#ff4a3d" : "#f2f1ec";
      setText(svcRows[i][0], name, "#f2f1ec", false, 0.4 + i * 0.05);
      setText(svcRows[i][1], status, sc, false, 0.5 + i * 0.05);
      if (c && c.battery) html += '<span class="abs" style="left:' + (svcRows[i][0].x + (name.length + 1) * (CW + CG)) + 'px;top:' + (svcRows[i][0].y + 9) + 'px;color:#f2f1ec">' + batt(c.battery) + "</span>";
    }
    bats.innerHTML = html;
    var p = problems(S);
    setTicker(p.length ? "SERVICE NOTICE:  " + p.join("   +++   ").toUpperCase() : "GOOD SERVICE ON ALL LINES   +++   HAVE A PLEASANT DAY");
    foot.innerHTML = esc((S.summary.line + "   ·   BOARD UPDATED " + clock(S.generated_at)).toUpperCase());
    shown = true;
  };
  this.tick = function (d) {
    setText(hh, pad(d.getHours()), "#f2f1ec", true, 0);
    setText(mm, pad(d.getMinutes()), "#f2f1ec", true, 0);
    setText(ss, pad(d.getSeconds()), "#ffcc00", true, 0);
    var w = S0 && S0.weather, t = DAYS[d.getDay()] + " " + d.getDate() + " " + MONTHS[d.getMonth()];
    sub.innerHTML = esc((t + (w ? "   ·   " + w.temp_f + "°F " + w.text + "   ·   " + w.place : "")).toUpperCase());
  };
  this.run = function (on) { running = on; root.className = on ? "" : "paused"; };
  this.stop = function () { running = false; };
};

/* ======================= Instrument cluster ======================= */
var ICONS = {   // tell-tale icons as SVG paths on a 34x34 grid (same shapes as HLSkinCluster.m)
  internet: '<circle cx="17" cy="17" r="14"/><ellipse cx="17" cy="17" rx="6" ry="14"/><path d="M5 17H29M7 10H27M7 24H27"/>',
  vpn: '<rect x="6" y="15" width="22" height="16" rx="3"/><path d="M11 15V11a6 6 0 0 1 12 0v4M17 21v5"/>',
  dns: '<path d="M17 3L29 7Q29 26 17 31Q5 26 5 7Z"/><path d="M12 17l4 4 7-8"/>',
  tailscale: '<rect x="3" y="12" width="18" height="10" rx="5"/><rect x="13" y="12" width="18" height="10" rx="5"/>',
  backups: '<ellipse cx="17" cy="8" rx="12" ry="4"/><path d="M5 8V26M29 8V26M5 26a12 4 0 0 0 24 0M5 17a12 4 0 0 0 24 0"/>',
  battery: '<rect x="3" y="10" width="24" height="14" rx="3"/><rect x="28" y="14" width="3" height="6"/><path d="M18 12l-5 6h4l-3 6"/>',
  other: '<circle cx="17" cy="17" r="13"/><path d="M17 9v11M17 24v1"/>'
};
function iconKind(c) {
  if (c.battery || /^battery/.test(c.id)) return "battery";
  return ICONS[c.id] && c.id !== "other" ? c.id : "other";
}
SKINS.cluster = function (root) {
  var START = -225, SWEEP = 270, D = 222, running = true, swept = false, S0 = null, probs = [], tripI = 0, tripT = 0;
  css(root, { background: "-webkit-radial-gradient(50% 35%,circle,#1c1f24,#050607 75%)" });
  mk("style", null, root,
    ".din{font-family:'DIN Alternate','DINAlternate-Bold','Helvetica Neue',sans-serif;font-weight:700}" +
    ".dinc{font-family:'DIN Condensed','DINCondensed-Bold','Arial Narrow',sans-serif;font-weight:700}" +
    ".ndl{position:absolute;width:0;height:0;-webkit-transition:-webkit-transform .9s cubic-bezier(.2,1.25,.4,1);transition:transform .9s cubic-bezier(.2,1.25,.4,1)}" +
    ".ndl i{position:absolute;left:-3px;width:6px;border-radius:3px 3px 2px 2px;background:#ff5a1f;box-shadow:0 0 6px #ff5a1f}" +
    ".cseg{position:absolute;width:13px;height:10px;border-radius:1.5px;background:#252a31}" +
    ".tt{position:absolute;text-align:center;font-size:14px}.tt svg{display:block;margin:10px auto 4px;fill:none;stroke-width:2.4;stroke-linecap:round;stroke-linejoin:round}");
  function rad(d) { return d * Math.PI / 180; }
  function face() {
    var cv = canvas(D, D), c = cv.getContext("2d"), r = D / 2, i, a, g, major, mid, r1, r2;
    g = c.createLinearGradient(0, 0, 0, D); g.addColorStop(0, "#6b7079"); g.addColorStop(0.55, "#1a1c21"); g.addColorStop(1, "#4d5259");
    c.fillStyle = g; c.beginPath(); c.arc(r, r, r, 0, 6.2832); c.fill();
    g = c.createRadialGradient(r, r * 0.8, 0, r, r, r); g.addColorStop(0, "#1a1c21"); g.addColorStop(1, "#050506");
    c.fillStyle = g; c.beginPath(); c.arc(r, r, r - 5, 0, 6.2832); c.fill();
    c.strokeStyle = "#e0261b"; c.lineWidth = 7; c.beginPath(); c.arc(r, r, r - 17, rad(START + SWEEP * 0.85), rad(START + SWEEP)); c.stroke();
    for (i = 0; i <= 40; i++) {
      a = rad(START + SWEEP * i / 40); major = i % 4 === 0; mid = i % 2 === 0;
      r1 = r - 13; r2 = r1 - (major ? 14 : mid ? 8 : 5);
      c.strokeStyle = i >= 34 ? "#ff5a4e" : major ? "#e6e9ee" : "rgba(230,233,238,.6)"; c.lineWidth = major ? 2.5 : 1.2;
      c.beginPath(); c.moveTo(r + Math.cos(a) * r1, r + Math.sin(a) * r1); c.lineTo(r + Math.cos(a) * r2, r + Math.sin(a) * r2); c.stroke();
    }
    c.font = "bold 15px 'DIN Alternate','DINAlternate-Bold',sans-serif"; c.textAlign = "center"; c.textBaseline = "middle";
    for (i = 0; i <= 10; i += 2) {
      a = rad(START + SWEEP * i / 10);
      c.fillStyle = i >= 9 ? "#ff5a4e" : "#c9ced6";
      c.fillText(String(i * 10), r + Math.cos(a) * (r - 42), r + Math.sin(a) * (r - 42) + 1);
    }
    return cv;
  }
  var pods = [], gap = (1024 - 4 * D) / 5, i, k, faceImg = face();
  for (i = 0; i < 4; i++) {
    var x = gap + i * (D + gap), p = mk("div", "abs", root), b;
    css(p, { left: x + "px", top: "134px", width: D + "px", height: (D + 90) + "px" });
    var glow = mk("div", "abs", p); css(glow, { left: "-30px", top: "-30px", width: (D + 60) + "px", height: (D + 60) + "px", borderRadius: "50%", opacity: 0 });
    var f = faceImg.cloneNode(false); f.getContext("2d").drawImage(faceImg, 0, 0); css(f, { position: "absolute", left: 0, top: 0 }); p.appendChild(f);
    var odo = mk("div", "abs", p); css(odo, { left: (D / 2 - 46) + "px", top: (D / 2 - 44) + "px", width: "92px", height: "18px", lineHeight: "18px", textAlign: "center",
      font: "bold 12px Menlo,monospace", color: "#cfd5dd", background: "#0b0c0e", border: "1px solid #30353d", borderRadius: "3px" });
    var val = mk("div", "abs din", p); css(val, { left: 0, right: 0, top: (D / 2 + 18) + "px", textAlign: "center", fontSize: "34px", color: "#f4f6f8" });
    var unit = mk("div", "abs dinc", p, "CPU %"); css(unit, { left: 0, right: 0, top: (D / 2 + 54) + "px", textAlign: "center", fontSize: "14px", color: "#7d8694" });
    var name = mk("div", "abs dinc", p); css(name, { left: 0, right: 0, top: (D - 32) + "px", textAlign: "center", fontSize: "26px", color: "#f4f6f8" });
    var stat = mk("div", "abs dinc", p); css(stat, { left: 0, right: 0, top: (D + 4) + "px", textAlign: "center", fontSize: "15px" });
    var bt = mk("div", "abs", p); css(bt, { left: 0, right: 0, top: (D / 2 - 68) + "px", textAlign: "center", color: "#eef1f5" });
    var nd = mk("div", "ndl", p); css(nd, { left: D / 2 + "px", top: D / 2 + "px" });
    var blade = mk("i", null, nd); css(blade, { top: -(D / 2 - 22) + "px", height: (D / 2 - 22 + 18) + "px" });
    var cap = mk("div", "abs", p); css(cap, { left: (D / 2 - 11) + "px", top: (D / 2 - 11) + "px", width: "22px", height: "22px", borderRadius: "11px", background: "#1d2026", border: "1.5px solid #4a505a", boxSizing: "border-box" });
    var bars = [];
    for (b = 0; b < 2; b++) {
      var by = D + 30 + b * 24, lab = mk("div", "abs dinc", p), v = mk("div", "abs din", p), segs = [];
      css(lab, { left: "4px", top: (by - 1) + "px", fontSize: "14px", color: "#7d8694" });
      css(v, { right: "4px", top: (by - 1) + "px", fontSize: "14px", color: "#e8ecf2" });
      for (k = 0; k < 10; k++) { var sgm = mk("span", "cseg", p); css(sgm, { left: (44 + k * 12) + "px", top: (by + 2) + "px", width: "9px" }); segs.push(sgm); }
      bars.push({ lab: lab, v: v, segs: segs });
    }
    p.onclick = (function (idx) { return function () { if (pods[idx].id) openHost(pods[idx].id); }; })(i);
    pods.push({ el: p, glow: glow, odo: odo, val: val, name: name, stat: stat, bt: bt, nd: nd, bars: bars, cpu: 0, id: "" });
  }
  function angle(pct) { return START + 90 + SWEEP * Math.max(0, Math.min(100, pct)) / 100; }
  function setNeedle(pd, pct, slow) {
    pd.nd.style.webkitTransitionDuration = pd.nd.style.transitionDuration = slow ? "0.8s" : "";
    xform(pd.nd, "rotate(" + angle(pct) + "deg)");
  }
  function setBar(br, pct, label, value) {
    br.lab.innerHTML = label; br.v.innerHTML = value;
    var lit = Math.ceil(Math.max(0, Math.min(100, pct)) / 10 - 0.001), k;
    for (k = 0; k < 10; k++) br.segs[k].style.background = k < lit ? (k >= 9 ? "#ff3b30" : k >= 7 ? "#ffb020" : "#e8ecf2") : "#252a31";
  }
  // top: outside temperature, clock, the panel's battery
  var outL = mk("div", "abs dinc", root), out = mk("div", "abs din", root), clk = mk("div", "abs din", root), dte = mk("div", "abs dinc", root),
      batL = mk("div", "abs dinc", root), batBox = mk("div", "abs", root), batFill = mk("div", "abs", batBox);
  css(outL, { left: "36px", top: "30px", fontSize: "15px", color: "#7d8694" });
  css(out, { left: "36px", top: "48px", fontSize: "30px", color: "#eef1f5" });
  css(clk, { left: 0, right: 0, top: "16px", textAlign: "center", fontSize: "64px", color: "#f4f6f8" });
  css(dte, { left: 0, right: 0, top: "92px", textAlign: "center", fontSize: "18px", color: "#7d8694" });
  css(batL, { right: "36px", top: "30px", fontSize: "15px", color: "#7d8694" });
  css(batBox, { right: "36px", top: "56px", width: "150px", height: "22px", border: "1.5px solid #4a505a", borderRadius: "4px", boxSizing: "border-box" });
  css(batFill, { left: "2px", top: "2px", height: "15px", borderRadius: "2px" });
  var lights = mk("div", "abs", root), trip = mk("div", "abs", root);
  css(lights, { left: "36px", top: "484px", width: (1024 - 72) + "px", height: "74px", background: "rgba(11,12,14,.9)", borderRadius: "14px", border: "1px solid #23272e" });
  css(trip, { left: "150px", top: "584px", width: (1024 - 300) + "px", height: "70px", borderRadius: "12px", border: "1px solid #2a2f37",
              background: "-webkit-linear-gradient(top,#15181d,#0a0b0d)", overflow: "hidden" });
  var tIcon = mk("div", "abs din", trip), tText = mk("div", "abs dinc", trip), tCount = mk("div", "abs dinc", trip);
  css(tIcon, { left: "14px", top: "14px", width: "44px", textAlign: "center", fontSize: "30px" });
  css(tText, { left: "66px", top: "14px", right: "20px", fontSize: "28px", color: "#f4f6f8", whiteSpace: "nowrap", overflow: "hidden" });
  css(tCount, { left: "66px", top: "44px", right: "20px", fontSize: "16px", color: "#7d8694", whiteSpace: "nowrap" });
  function showTrip() {
    if (!probs.length) {
      tIcon.innerHTML = "✓"; tIcon.style.color = "#34d27b"; tText.innerHTML = "ALL SYSTEMS NORMAL";
      tCount.innerHTML = esc(S0.summary.line.toUpperCase()); return;
    }
    if (tripI >= probs.length) tripI = 0;
    tIcon.innerHTML = "⚠"; tIcon.style.color = S0.critical ? "#ff3b30" : "#ffb020";
    tText.innerHTML = esc(probs[tripI].toUpperCase());
    tCount.innerHTML = esc(((tripI + 1) + " of " + probs.length + "  ·  " + S0.summary.line).toUpperCase());
  }
  this.update = function (S) {
    S0 = S;
    var hs = hosts(S), i, h, pd, t, sc, c, chips = S.chips || [], html = "", cw;
    for (i = 0; i < 4; i++) {
      pd = pods[i]; h = hs[i];
      pd.el.style.display = h ? "" : "none";
      if (!h) continue;
      pd.id = h.id; pd.cpu = h.cpu;
      if (swept) setNeedle(pd, h.cpu);
      pd.val.innerHTML = Math.round(h.cpu);
      pd.name.innerHTML = esc(h.title.toUpperCase());
      sc = h.state === "crit" ? "#ff3b30" : h.state === "warn" ? "#ffb020" : "#34d27b";
      pd.stat.innerHTML = esc(hstatus(h).toUpperCase()); pd.stat.style.color = sc;
      pd.odo.innerHTML = "UP " + uptime(h.uptime_s).toUpperCase();
      setBar(pd.bars[0], h.ram, "RAM", Math.round(h.ram) + "%");
      t = third(h);
      setBar(pd.bars[1], t[0] === "Temp" ? (h.temp_c - 25) / 0.75 : t[2], t[0].toUpperCase(), t[1]);
      pd.glow.style.background = h.state === "ok" ? "" : "-webkit-radial-gradient(50% 50%,circle," + (h.state === "crit" ? "rgba(255,59,48,.55)" : "rgba(255,176,32,.5)") + ",transparent 70%)";
      pd.glow.style.opacity = h.state === "ok" ? 0 : 1;
      pd.glow.style.webkitAnimation = h.state === "crit" ? "pulse .8s ease-in-out infinite alternate" : "";
      pd.bt.innerHTML = h.battery ? batt(h.battery) : "";
    }
    if (!swept) {   // the self-test sweep: needles to the stop, then to their values
      swept = true;
      for (i = 0; i < 4; i++) setNeedle(pods[i], 0);
      setTimeout(function () { for (var j = 0; j < 4; j++) setNeedle(pods[j], 100, true); }, 50);
      setTimeout(function () { for (var j = 0; j < 4; j++) setNeedle(pods[j], pods[j].cpu, true); }, 850);
    }
    var w = S.weather;
    outL.innerHTML = "OUTSIDE  ·  " + esc((w ? w.place : "").toUpperCase());
    out.innerHTML = w ? w.temp_f + "°F  " + esc(w.text.toUpperCase()) : "";
    var pb = null, pn = "";
    for (i = 0; i < chips.length; i++) if (chips[i].battery) { pb = chips[i].battery; pn = chips[i].label.split(" ")[0]; break; }
    batBox.style.display = pb ? "" : "none";
    batL.innerHTML = pb ? esc(pn.toUpperCase()) + " BATTERY  " + pb.level + "%" + (pb.plugged ? "  ⚡" : "") : "";
    if (pb) css(batFill, { width: (143 * pb.level / 100) + "px", background: pb.level <= 10 ? "#ff3b30" : pb.level <= 20 ? "#ffb020" : "#34d27b" });
    cw = (1024 - 72) / Math.max(1, chips.length);
    for (i = 0; i < chips.length; i++) {
      c = chips[i];
      sc = c.state === "crit" ? "#ff3b30" : c.state === "warn" ? "#ffb020" : "#3a4049";
      html += '<div class="tt dinc" style="left:' + (i * cw) + 'px;width:' + cw + 'px;color:' + (c.state === "ok" ? "#6b7380" : sc) + '">' +
        (c.state === "warn" || c.state === "crit" ? '<span class="abs" style="left:' + (cw / 2 - 30) + 'px;top:4px;width:60px;height:60px;border-radius:30px;background:-webkit-radial-gradient(50% 50%,circle,' +
          (c.state === "crit" ? "rgba(255,59,48,.6)" : "rgba(255,176,32,.6)") + ',transparent 70%);' + (c.state === "crit" ? "-webkit-animation:pulse .6s infinite alternate" : "") + '"></span>' : "") +
        '<svg width="34" height="34" viewBox="0 0 34 34" style="position:relative;stroke:' + sc + '">' + ICONS[iconKind(c)] + '</svg>' + esc(chipName(c).toUpperCase()) + '</div>';
    }
    lights.innerHTML = html;
    probs = problems(S);
    showTrip();
  };
  this.tick = function (d) {
    clk.innerHTML = hm(d) + '<span style="font-size:20px;color:#7d8694;margin-left:6px">' + ampm(d) + "</span>";
    dte.innerHTML = (DAYS[d.getDay()] + "  ·  " + MONTHS[d.getMonth()] + " " + d.getDate()).toUpperCase();
    if (running && probs.length > 1 && ++tripT % 4 === 0) { tripI = (tripI + 1) % probs.length; showTrip(); }
  };
  this.run = function (on) { running = on; root.className = on ? "" : "paused"; };
  this.stop = function () {};
};

/* ======================= Aurora ======================= */
SKINS.aurora = function (root) {
  var mood = null, layers = [], self = this, running = true;
  mk("style", null, root,
    "@-webkit-keyframes adrift{from{-webkit-transform:translateX(-70px)}to{-webkit-transform:translateX(70px)}}" +
    "@-webkit-keyframes abreath{from{-webkit-transform:scale(.96,.88)}to{-webkit-transform:scale(1.05,1.12)}}" +
    "@-webkit-keyframes aglow{from{opacity:.55}to{opacity:1}}" +
    "@-webkit-keyframes twk{from{opacity:.05}to{opacity:1}}" +
    ".acur{position:absolute;-webkit-transition:opacity 2.5s}.acur canvas{display:block}");
  // sky, stars and the ridge: one canvas, drawn once
  var bg = canvas(1024, 768), c = bg.getContext("2d"), R = rnd(99), g, i, x, y, r;
  g = c.createLinearGradient(0, 0, 0, 768); g.addColorStop(0, "#02040c"); g.addColorStop(0.55, "#071224"); g.addColorStop(0.8, "#0d2133");
  c.fillStyle = g; c.fillRect(0, 0, 1024, 768);
  for (i = 0; i < 420; i++) {
    x = R() * 1024; y = R() * 576; r = R() < 0.92 ? 0.6 + R() * 0.6 : 1.4;
    c.fillStyle = "rgba(220,235,255," + (0.25 + 0.6 * R() * (1 - y / 768)) + ")";
    c.beginPath(); c.arc(x, y, r, 0, 6.2832); c.fill();
  }
  css(bg, { position: "absolute", left: 0, top: 0 });
  root.appendChild(bg);
  var stars = mk("div", "abs", root), cur = mk("div", "abs", root), ridge = canvas(1024, 768), rc = ridge.getContext("2d");
  css(cur, { left: 0, top: 0, width: "1024px", height: "768px" });
  var SR = rnd(2024);
  for (i = 0; i < 26; i++) {
    var st = mk("i", "abs", stars);
    css(st, { left: SR() * 1024 + "px", top: SR() * 420 + "px", width: "3px", height: "3px", borderRadius: "2px", background: "#e6f0ff",
              boxShadow: "0 0 5px #e6f0ff", webkitAnimation: "twk " + (1.5 + SR() * 3) + "s ease-in-out " + (SR() * 3) + "s infinite alternate" });
  }
  for (var L = 0; L < 2; L++) {
    var rs = rnd(5 + L * 17), base = 768 * (L ? 0.8 : 0.68), amp = L ? 50 : 80;
    y = base;
    rc.beginPath(); rc.moveTo(0, 768);
    for (x = 0; x <= 1044; x += 18) {
      y += (rs() - 0.5) * 26 + (base - y) * 0.12;
      rc.lineTo(x, y - amp * Math.pow(Math.abs(Math.sin(x / 1024 * Math.PI * (L ? 3.2 : 2.1) + L)), 3));
    }
    rc.lineTo(1024, 768); rc.closePath();
    if (!L) { rc.shadowColor = "rgba(77,255,180,.25)"; rc.shadowBlur = 6; rc.shadowOffsetY = -2; rc.fillStyle = "#080d17"; }
    else { rc.shadowColor = "transparent"; rc.fillStyle = "#03050a"; }
    rc.fill();
  }
  css(ridge, { position: "absolute", left: 0, top: 0 });
  root.appendChild(ridge);
  function curtain(w, h, seed, low, high) {
    var cv = canvas(w, h), c = cv.getContext("2d"), R = rnd(seed), p1 = R() * 6.28, p2 = R() * 6.28, p3 = R() * 6.28, x, t, base, env, fl, br, top, gr;
    c.globalCompositeOperation = "lighter";
    for (x = 0; x < w; x++) {
      t = x / w;
      base = h * (0.72 + 0.12 * Math.sin(t * 6.28 * 1.3 + p1) + 0.05 * Math.sin(t * 6.28 * 4.1 + p2));
      env = Math.pow(Math.sin(Math.PI * t), 0.6);
      fl = 0.55 + 0.45 * Math.sin(t * 6.28 * 9.7 + p3) * Math.sin(t * 6.28 * 3.3 + p1);
      br = Math.max(0, Math.min(1, env * (0.35 + 0.65 * fl) * (0.7 + 0.3 * R())));
      top = base - h * (0.30 + 0.35 * fl * env);
      gr = c.createLinearGradient(0, base + 6, 0, top);
      gr.addColorStop(0, "rgba(" + low + ",0)"); gr.addColorStop(0.08, "rgba(" + low + "," + Math.min(1, 1.1 * br) + ")");
      gr.addColorStop(0.45, "rgba(" + high + "," + (0.5 * br) + ")"); gr.addColorStop(1, "rgba(" + high + ",0)");
      c.fillStyle = gr; c.fillRect(x, top, 1, base + 6 - top);
    }
    return cv;
  }
  var COLORS = { ok: ["60,255,158", "138,92,255", "60,224,255", "79,255,192"], warn: ["255,179,71", "255,92,138", "157,255,122", "200,107,255"],
                 crit: ["255,59,71", "176,60,255", "255,106,59", "255,46,122"] };
  function setMood(m) {
    if (m === mood) return;
    var first = mood === null, grp = mk("div", "abs", cur), col = COLORS[m], spec = [[0, 60, 1300, 1], [0.18, 200, 1200, 0.75], [-0.08, 20, 1400, 0.55]], k;
    mood = m;
    css(grp, { left: 0, top: 0, width: "1024px", height: "768px", opacity: first ? 1 : 0, webkitTransition: "opacity 2.5s" });
    for (k = 0; k < 3; k++) {
      var s = spec[k], w = s[2], d1 = mk("div", "acur", grp), d2 = mk("div", "acur", d1);
      var cv = curtain(w / 2, 200, 7 + k * 31, col[k === 1 ? 2 : 0], col[k === 2 ? 3 : 1]);
      css(cv, { width: w + "px", height: "420px" });
      d2.appendChild(cv);
      css(d1, { left: ((1024 - w) / 2) + "px", top: (s[1] + s[0] * 768) + "px", webkitAnimation: "adrift " + (23 + k * 7) + "s ease-in-out " + (-k * 3) + "s infinite alternate" });
      css(d2, { position: "relative", opacity: s[3], webkitAnimation: "abreath " + (11 + k * 3) + "s ease-in-out infinite alternate" });
      css(cv, { webkitAnimation: "aglow " + (7 + k * 2.5) + "s ease-in-out infinite alternate" });
    }
    if (!first) {
      var old = layers.slice(0);
      setTimeout(function () { grp.style.opacity = 1; for (var j = 0; j < old.length; j++) old[j].style.opacity = 0; }, 30);
      setTimeout(function () { for (var j = 0; j < old.length; j++) if (old[j].parentNode) old[j].parentNode.removeChild(old[j]); }, 2700);
    }
    layers = [grp];
  }
  var ui = mk("div", "abs", root);
  css(ui, { left: 0, top: 0, width: "1024px", height: "710px" });
  var clk = mk("div", "abs", ui), dte = mk("div", "abs", ui), wx = mk("div", "abs", ui), sumT = mk("div", "abs", ui), sumL = mk("div", "abs", ui), cards = mk("div", "abs", ui);
  css(clk, { left: "28px", top: "4px", fontSize: "104px", fontWeight: 300, color: "#f2f7ff", letterSpacing: "-2px", textShadow: "0 0 8px rgba(0,0,0,.5)" });
  css(dte, { left: "32px", top: "122px", fontSize: "20px", fontWeight: 500, color: "#9db0cc" });
  css(wx, { left: "32px", top: "148px", fontSize: "20px", fontWeight: 500, color: "#e9f3ff" });
  css(sumT, { right: "32px", top: "30px", width: "540px", textAlign: "right", fontSize: "26px", fontWeight: 600, color: "#e9f3ff", textShadow: "0 0 8px rgba(0,0,0,.5)" });
  css(sumL, { right: "32px", top: "68px", width: "540px", textAlign: "right", fontSize: "15px", lineHeight: "21px", color: "#9db0cc" });
  css(cards, { left: 0, top: 0, width: "1024px", height: "710px" });
  this.update = function (S) {
    var more = S.summary.more.slice(0);
    if (S.summary.extra) more.push("+" + S.summary.extra + " more");
    wx.innerHTML = S.weather ? esc(wxLine(S.weather) + " · " + S.weather.place) : "";
    sumT.innerHTML = esc(S.summary.title);
    sumL.innerHTML = esc(S.summary.line) + (more.length ? "<br>" + esc(more.join(" · ")) : "");
    glassCards(cards, S, ["rgba(10,20,36,.62)", "rgba(255,255,255,.12)", "#eef5ff", "#92a6c2", "rgba(255,255,255,.12)", "#4febb5"], 452);
    setMood(debugOpt("mood") || (S.critical ? "crit" : problems(S).length ? "warn" : "ok"));
  };
  this.tick = function (d) { clk.innerHTML = hm(d); dte.innerHTML = longDate(d); };
  this.run = function (on) { running = on; root.className = on ? "" : "paused"; };
  this.stop = function () {};
};

/* ======================= Server rack ======================= */
SKINS.rack = function (root) {
  var W = 1024, UH = 104, TOP = 112, GAP = 6, running = true, S0 = null, lastClock = "";
  mk("style", null, root,
    ".led{position:absolute;border-radius:50%;border:.5px solid rgba(255,255,255,.35)}" +
    "@-webkit-keyframes flick{0%{opacity:1}13%{opacity:.15}21%{opacity:1}40%{opacity:1}47%{opacity:.15}58%{opacity:1}71%{opacity:.15}80%{opacity:1}}" +
    ".tape{position:absolute;font:bold 11px Menlo,monospace;color:#15171a;background:#e9e6da;padding:1px 6px;white-space:nowrap}");
  function brushed(c, x, y, w, h, tone, seed) {
    var b = Math.round((0.13 + 0.30 * tone) * 255), R = rnd(seed), yy, v;
    c.fillStyle = "rgb(" + b + "," + (b + 1) + "," + (b + 4) + ")"; c.fillRect(x, y, w, h);
    for (yy = y; yy < y + h; yy++) { v = (R() - 0.5) * 0.06; c.fillStyle = v > 0 ? "rgba(255,255,255," + v + ")" : "rgba(0,0,0," + (-v) + ")"; c.fillRect(x, yy, w, 1); }
    c.fillStyle = "rgba(255,255,255,.1)"; c.fillRect(x, y, w, 1); c.fillStyle = "rgba(0,0,0,.5)"; c.fillRect(x, y + h - 1, w, 1);
  }
  function screw(c, x, y) {
    c.fillStyle = "#9ea3ad"; c.beginPath(); c.arc(x, y, 5, 0, 6.2832); c.fill();
    c.fillStyle = "#595e66"; c.beginPath(); c.arc(x, y, 3.5, 0, 6.2832); c.fill();
    c.strokeStyle = "#1f1f23"; c.lineWidth = 1.6; c.beginPath(); c.moveTo(x - 3, y + 1.5); c.lineTo(x + 3, y - 1.5); c.stroke();
  }
  function inset(c, x, y, w, h) { c.fillStyle = "#050506"; c.fillRect(x, y, w, h); c.fillStyle = "rgba(255,255,255,.12)"; c.fillRect(x + 3, y + h, w - 6, 1); }
  function place(cv, x, y) { css(cv, { position: "absolute", left: x + "px", top: y + "px" }); root.appendChild(cv); return cv; }
  function led(parent, x, y, size, color) {
    var e = mk("i", "led", parent);
    css(e, { left: (x - size / 2) + "px", top: (y - size / 2) + "px", width: size + "px", height: size + "px", background: color, boxShadow: "0 0 " + size + "px " + color });
    return e;
  }
  function setLed(e, color, anim) {
    e.style.background = color; e.style.boxShadow = "0 0 " + e.style.width + " " + color;
    e.style.webkitAnimation = anim || ""; e.style.opacity = "";
  }
  // rack interior and rails
  var bg = canvas(W, 768), c = bg.getContext("2d"), y;
  c.fillStyle = "#090a0b"; c.fillRect(0, 0, W, 768);
  for (var side = 0; side < 2; side++) {
    var rx = side ? W - 44 : 0;
    brushed(c, rx, 0, 44, 768, 0.25, 3 + side);
    c.fillStyle = "#030303";
    for (y = 6; y < 768; y += 14.8) c.fillRect(rx + 17, y, 9, 9);
  }
  place(bg, 0, 0);
  // display unit with two VFD windows
  var top = canvas(W - 28, 96), tc = top.getContext("2d");
  brushed(tc, 0, 0, W - 28, 96, 0.05, 77);
  screw(tc, 15, 20); screw(tc, 15, 76); screw(tc, W - 43, 20); screw(tc, W - 43, 76);
  inset(tc, 40, 10, 470, 76); inset(tc, 526, 10, W - 28 - 566, 76);
  place(top, 14, 8);
  var vClock = mk("div", "abs", root), vDate = mk("div", "abs", root), vSum = mk("div", "abs", root), vLine = mk("div", "abs", root);
  css(vClock, { left: "64px", top: "20px" }); css(vDate, { left: "64px", top: "68px" }); css(vSum, { left: "550px", top: "24px" }); css(vLine, { left: "550px", top: "56px" });
  function vfd(el, t, p, color) { el.innerHTML = ""; var cv = dotCanvas(t, p, p * 0.78, true, color, "rgba(53,224,255,.07)", color); css(cv, { margin: "-6px" }); el.appendChild(cv); }
  // the four servers
  var units = [], i, b;
  for (i = 0; i < 4; i++) {
    var tone = i === 3 ? 0.85 : i === 1 ? 0.45 : 0, uw = W - 28, fp = canvas(uw, UH), f = fp.getContext("2d"), uy = TOP + i * (UH + GAP);
    brushed(f, 0, 0, uw, UH, tone, 11 + i * 7);
    for (side = 0; side < 2; side++) {
      var ex = side ? uw - 30 : 0;
      f.fillStyle = "rgba(0,0,0,.25)"; f.fillRect(ex, 0, 30, UH);
      screw(f, ex + 15, 22); screw(f, ex + 15, UH - 22);
    }
    for (b = 0; b < 4; b++) {
      var bx = 388 + b * 92;
      inset(f, bx, 14, 84, UH - 28);
      var tv = Math.round((0.16 + tone * 0.25) * 255);
      f.fillStyle = "rgb(" + tv + "," + tv + "," + (tv + 4) + ")"; f.fillRect(bx + 3, 17, 78, UH - 34);
      f.fillStyle = "rgba(0,0,0,.55)";
      for (y = 23; y < UH - 35; y += 5) f.fillRect(bx + 11, y, 62, 2);
      f.fillStyle = "#0d0d0f"; f.fillRect(bx + 9, UH - 30, 54, 8);
    }
    f.fillStyle = "rgba(0,0,0,.75)";
    for (y = 16; y < UH - 16; y += 7) for (var vx = 768; vx < uw - 46; vx += 12) f.fillRect(vx, y, 9, 4);
    inset(f, 180, 16, 196, 54);
    f.fillStyle = "#0d0d0f"; f.beginPath(); f.arc(58, UH / 2, 14, 0, 6.2832); f.fill();
    f.fillStyle = "#383a40"; f.beginPath(); f.arc(58, UH / 2, 11, 0, 6.2832); f.fill();
    place(fp, 14, uy);
    var u = { y: uy, tone: tone, el: mk("div", "abs", root) };
    css(u.el, { left: "14px", top: uy + "px", width: uw + "px", height: UH + "px" });
    u.name = mk("div", "abs", u.el); css(u.name, { left: "84px", top: "20px", width: "92px", fontSize: "19px", fontWeight: 700, color: tone > 0.6 ? "#111316" : "#f0f2f5", whiteSpace: "nowrap", overflow: "hidden" });
    u.sub = mk("div", "abs", u.el); css(u.sub, { left: "84px", top: "44px", width: "96px", fontSize: "11px", fontWeight: 500, lineHeight: "14px", color: tone > 0.6 ? "#3a3e45" : "#9aa0a8" });
    u.bat = mk("div", "abs", u.el); css(u.bat, { left: "84px", top: "76px", color: tone > 0.6 ? "#111316" : "#f0f2f5" });
    u.lcd = mk("div", "abs", u.el); css(u.lcd, { left: "184px", top: "20px", width: "188px", height: "46px" });
    u.segs = [];
    for (b = 0; b < 10; b++) { var sg = mk("i", "abs", u.el); css(sg, { left: (184 + b * 19) + "px", top: "76px", width: "15px", height: "10px", borderRadius: "1.5px" }); u.segs.push(sg); }
    u.bays = []; for (b = 0; b < 4; b++) u.bays.push(led(u.el, 388 + b * 92 + 72, UH - 23, 6, "#2fe05b"));
    u.nics = [led(u.el, uw - 58, UH - 14, 5, "#2fe05b"), led(u.el, uw - 72, UH - 14, 5, "#ffb000")];
    u.power = led(u.el, 58, UH / 2, 8, "#2fe05b");
    u.el.onclick = (function (k) { return function () { if (units[k].id) openHost(units[k].id); }; })(i);
    units.push(u);
  }
  var patch = canvas(W - 28, 96), pc = patch.getContext("2d"), py = TOP + 4 * (UH + GAP);
  brushed(pc, 0, 0, W - 28, 96, 0, 55);
  screw(pc, 15, 20); screw(pc, 15, 76); screw(pc, W - 43, 20); screw(pc, W - 43, 76);
  place(patch, 14, py);
  var ports = mk("div", "abs", root); css(ports, { left: "14px", top: py + "px", width: (W - 28) + "px", height: "96px" });
  function lcd(l1, l2) {
    var cv = canvas(188, 46), c = cv.getContext("2d"), g = c.createLinearGradient(0, 0, 0, 46);
    g.addColorStop(0, "#b0cc38"); g.addColorStop(1, "#8ca821"); c.fillStyle = g; c.fillRect(0, 0, 188, 46);
    function padTo(s) { s = s.slice(0, 16); while (s.length < 16) s += " "; return s; }
    dotDraw(c, padTo(l1), 4, 4, 1.95, 1.6, false, "#16200a", "rgba(22,32,10,.08)");
    dotDraw(c, padTo(l2), 4, 26, 1.95, 1.6, false, "#16200a", "rgba(22,32,10,.08)");
    return cv;
  }
  function flick(rate, R) { return "flick " + (8 / Math.max(0.3, rate)).toFixed(2) + "s steps(1) " + (-R() * 3).toFixed(2) + "s infinite"; }
  function sp3(n) { n = String(Math.round(n)); while (n.length < 3) n = " " + n; return n; }
  this.update = function (S) {
    S0 = S;
    var hs = hosts(S), i, h, u, R = rnd(31), k, al = S.alerts || [], fault, faultCrit, a, t, st, pcol, html = "", chips = S.chips || [], cw, cx, cc, lc;
    for (i = 0; i < 4; i++) {
      u = units[i]; h = hs[i];
      u.el.style.display = h ? "" : "none";
      if (!h) continue;
      u.id = h.id;
      u.name.innerHTML = esc(h.title);
      u.sub.innerHTML = esc(h.subtitle).replace(" · ", "<br>");
      u.bat.innerHTML = h.battery ? batt(h.battery) : "";
      t = third(h)[1].replace("°", "");
      u.lcd.innerHTML = "";
      u.lcd.appendChild(h.reachable ? lcd("CPU" + sp3(h.cpu) + "% RAM" + sp3(h.ram) + "%", (t + "     ").slice(0, 5) + " UP " + uptime(h.uptime_s).replace(" ", "").toUpperCase())
                                    : lcd("NO SIGNAL", "CHECK HOST"));
      var lit = Math.max(1, Math.ceil(Math.min(100, h.cpu) / 10 - 0.001));
      for (k = 0; k < 10; k++) u.segs[k].style.background = k < lit ? (k >= 8 ? "#ff3b30" : k >= 6 ? "#ffb000" : "#2fe05b") : "rgba(0,0,0,.55)";
      st = h.state;
      pcol = st === "crit" ? "#ff3b30" : st === "warn" ? "#ffb000" : "#2fe05b";
      setLed(u.power, pcol, st === "crit" ? "pulse .6s infinite alternate" : "");
      fault = false; faultCrit = false;
      for (k = 0; k < al.length; k++) {
        a = al[k];
        if (a.host !== h.id) continue;
        if (/^Smart/.test(a.name) || a.text.indexOf("disk") >= 0) { fault = true; faultCrit = faultCrit || a.text.indexOf("failing") >= 0; }
      }
      for (k = 0; k < 4; k++) {
        var isF = fault && k === 0;
        setLed(u.bays[k], isF ? (faultCrit ? "#ff3b30" : "#ffb000") : "#2fe05b",
               !h.reachable ? "" : isF ? (faultCrit ? "pulse .5s infinite alternate" : "") : flick(0.6 + h.cpu / 6 + k * 0.4, R));
        if (!h.reachable) u.bays[k].style.opacity = 0.1;
      }
      setLed(u.nics[0], h.tailscale === "relayed" ? "#ffb000" : "#2fe05b");
      setLed(u.nics[1], "#ffb000", flick(3 + h.cpu / 4, R));
    }
    // summary VFD
    var p = problems(S), col = S.critical ? "#ff4a3d" : p.length ? "#ffb000" : "#35e0ff", title = p.length ? p[0].toUpperCase() : "ALL SYSTEMS NOMINAL", line;
    if (title.length > 26) title = title.slice(0, 25) + ">";
    vfd(vSum, title, 2.6, col);
    line = S.summary.line.toUpperCase().replace(/ OF /g, "/").replace("HOSTS ONLINE", "HOSTS").replace("MONITORS UP", "MON");
    if (p.length > 1) line = "+" + (p.length - 1) + " MORE · " + line;
    vfd(vLine, line.slice(0, 33), 2, "rgba(53,224,255,.85)");
    lastClock = "";
    this.tick(new Date());
    // patch panel ports
    cw = (W - 28 - 88) / Math.max(1, chips.length);
    for (i = 0; i < chips.length; i++) {
      cc = chips[i]; cx = 44 + cw * (i + 0.5);
      lc = cc.state === "crit" ? "#ff3b30" : cc.state === "warn" ? "#ffb000" : "#2fe05b";
      html += '<span class="abs" style="left:' + (cx - 22) + 'px;top:18px;width:44px;height:34px;background:#030303">' +
        '<span class="abs" style="left:4px;top:4px;width:36px;height:22px;background:#1f1f21"></span>' +
        '<span class="abs" style="left:8px;top:6px;width:28px;height:6px;background:-webkit-repeating-linear-gradient(left,#bf9933 0,#bf9933 1.6px,transparent 1.6px,transparent 3.7px)"></span></span>' +
        '<i class="led" style="left:' + (cx - 17.5) + 'px;top:7.5px;width:5px;height:5px;background:' + lc + ';box-shadow:0 0 5px ' + lc + ';' +
        (cc.state === "crit" ? "-webkit-animation:pulse .5s infinite alternate" : "") + '"></i>' +
        '<i class="led" style="left:' + (cx + 12.5) + 'px;top:7.5px;width:5px;height:5px;background:#ffb000;box-shadow:0 0 5px #ffb000;' +
        (cc.state === "ok" ? "-webkit-animation:" + flick(2 + R() * 3, R) : "opacity:.12") + '"></i>' +
        '<span class="tape" style="left:' + cx + 'px;top:58px;-webkit-transform:translateX(-50%)">' + esc(chipName(cc).toUpperCase()) + '</span>' +
        (cc.battery ? '<span class="abs" style="left:' + (cx - 16) + 'px;top:76px;color:#e6e8eb">' + batt(cc.battery) + "</span>" : "");
    }
    ports.innerHTML = html;
  };
  this.tick = function (d) {
    var t = (d.getHours() % 12 || 12) + ":" + pad(d.getMinutes()) + ":" + pad(d.getSeconds()) + " " + ampm(d);
    if (t === lastClock) return;
    lastClock = t;
    vfd(vClock, t, 5, "#35e0ff");
    var w = S0 && S0.weather;
    vfd(vDate, (DAYS[d.getDay()].slice(0, 3) + " " + d.getDate() + " " + MONTHS[d.getMonth()].slice(0, 3) + (w ? "  " + w.temp_f + "°F " + w.text : "")).toUpperCase(), 2, "rgba(53,224,255,.85)");
  };
  this.run = function (on) { running = on; root.className = on ? "" : "paused"; };
  this.stop = function () {};
};

/* ======================= Live window ======================= */
SKINS.window = function (root) {
  var S0 = null, code = -1, cloudKey = "", hillKey = "", dayness = 1, lastSky = 0, running = true;
  mk("style", null, root,
    "@-webkit-keyframes cdrift{from{-webkit-transform:translateX(-450px)}to{-webkit-transform:translateX(1474px)}}" +
    "@-webkit-keyframes rain{from{-webkit-transform:translate(0,-40px)}to{-webkit-transform:translate(-90px,800px)}}" +
    "@-webkit-keyframes snow{0%{-webkit-transform:translate(0,-20px)}50%{-webkit-transform:translate(30px,380px)}100%{-webkit-transform:translate(-10px,790px)}}" +
    "@-webkit-keyframes flash{0%,89.9%{opacity:0}90.5%{opacity:.75}91.5%{opacity:.1}92.5%{opacity:.55}96%,100%{opacity:0}}" +
    "@-webkit-keyframes fogd{from{-webkit-transform:translateX(-120px)}to{-webkit-transform:translateX(120px)}}" +
    ".drop{position:absolute;top:0;width:1.5px;height:22px;background:-webkit-linear-gradient(top,rgba(215,230,255,0),rgba(215,230,255,.55))}" +
    ".flake{position:absolute;top:0;width:7px;height:7px;border-radius:4px;background:-webkit-radial-gradient(50% 50%,circle,#fff,rgba(255,255,255,0) 70%)}");
  var sky = mk("div", "abs", root), stars = canvas(1024, 768), sun = mk("div", "abs", root), moon = canvas(120, 120), clouds = mk("div", "abs", root),
      fog = mk("div", "abs", root), precip = mk("div", "abs", root), hills = canvas(1024, 768), flash = mk("div", "abs", root);
  css(sky, { left: 0, top: 0, width: "1024px", height: "768px" });
  var sc = stars.getContext("2d"), R = rnd(4242), i;
  for (i = 0; i < 300; i++) { sc.fillStyle = "rgba(255,255,255," + (0.3 + 0.6 * R()) + ")"; sc.beginPath(); sc.arc(R() * 1024, R() * 538, R() < 0.9 ? 0.6 + R() * 0.5 : 1.3, 0, 6.2832); sc.fill(); }
  css(stars, { position: "absolute", left: 0, top: 0 }); root.insertBefore(stars, sun);
  css(sun, { width: "220px", height: "220px", borderRadius: "110px", background: "-webkit-radial-gradient(50% 50%,circle,#fff8dc 0,#fff8dc 26px,rgba(255,230,153,.9) 28px,rgba(255,230,153,.3) 60px,rgba(255,230,153,0) 110px)",
              marginLeft: "-110px", marginTop: "-110px", webkitTransition: "left 2s,top 2s,opacity 2s" });
  css(moon, { position: "absolute", marginLeft: "-60px", marginTop: "-60px", webkitTransition: "left 2s,top 2s,opacity 2s" }); root.insertBefore(moon, clouds);
  css(clouds, { left: 0, top: 0, width: "1024px", height: "768px" }); css(fog, { left: 0, top: 0, width: "1024px", height: "768px" });
  css(precip, { left: 0, top: 0, width: "1024px", height: "768px", overflow: "hidden" });
  css(hills, { position: "absolute", left: 0, top: 0 }); root.insertBefore(hills, flash);
  css(flash, { left: 0, top: 0, width: "1024px", height: "768px", background: "#eef2ff", opacity: 0 });
  function mix(a, b, t) { t = Math.max(0, Math.min(1, t)); return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t]; }
  function hx(h) { return [(h >> 16) & 255, (h >> 8) & 255, h & 255]; }
  function rgb(c, a) { return "rgba(" + Math.round(c[0]) + "," + Math.round(c[1]) + "," + Math.round(c[2]) + "," + (a == null ? 1 : a) + ")"; }
  function cloudiness(c) { return c === 0 ? 0.05 : c === 1 ? 0.2 : c === 2 ? 0.45 : c === 3 ? 0.9 : (c === 45 || c === 48) ? 0.7 : 0.95; }
  function cloudImg(seed, w, lit, shade) {
    var h = w * 0.42, cv = canvas(w, h), c = cv.getContext("2d"), pass, k, R, r, x, y, g;
    for (pass = 0; pass < 2; pass++) {
      R = rnd(seed);
      for (k = 0; k < 14; k++) {
        r = h * (0.22 + 0.22 * R()); x = w * (0.12 + 0.76 * R()); y = h * (0.55 + 0.12 * R()) - (pass ? r * 0.25 : 0);
        r *= 1 - 0.45 * Math.abs(x - w / 2) / (w / 2);
        g = c.createRadialGradient(x, y, 0, x, y, r);
        g.addColorStop(0, rgb(pass ? lit : shade, 0.92)); g.addColorStop(0.6, rgb(pass ? lit : shade, 0.55)); g.addColorStop(1, rgb(pass ? lit : shade, 0));
        c.fillStyle = g; c.fillRect(0, 0, w, h);
      }
    }
    return cv;
  }
  function drawMoon(p) {
    var c = moon.getContext("2d"), off = p < 0.5 ? -44 * (p * 2) : 44 * (2 - p * 2);
    c.clearRect(0, 0, 120, 120);
    c.save(); c.shadowColor = "rgba(217,230,255,.6)"; c.shadowBlur = 24; c.fillStyle = "#f5f2e6"; c.beginPath(); c.arc(60, 60, 22, 0, 6.2832); c.fill(); c.restore();
    c.fillStyle = "#d1cfc2"; c.beginPath(); c.arc(54, 53, 6, 0, 6.2832); c.arc(66, 66, 4.5, 0, 6.2832); c.fill();
    c.save(); c.beginPath(); c.arc(60, 60, 22, 0, 6.2832); c.clip();
    c.fillStyle = "rgba(8,13,28,.92)"; c.beginPath(); c.arc(60 + off, 60, 23, 0, 6.2832); c.fill(); c.restore();
  }
  function drawHills(dn, tw, snow) {
    var c = hills.getContext("2d"), far = mix(hx(0x0b1222), hx(0x7c9bb0), dn), near = mix(hx(0x060a12), hx(0x4e6e57), dn), L, x, R, base, k;
    far = mix(far, hx(0x5b3b5e), tw * 0.5); near = mix(near, hx(0x2b2233), tw * 0.5);
    if (snow) { far = mix(far, hx(0xdce6ee), 0.55 * dn + 0.15); near = mix(near, hx(0xe8eef3), 0.6 * dn + 0.15); }
    c.clearRect(0, 0, 1024, 768);
    for (L = 0; L < 2; L++) {
      R = rnd(21 + L * 9); base = 768 * (L ? 0.7 : 0.62);
      c.beginPath(); c.moveTo(0, 768);
      for (x = 0; x <= 1040; x += 16) c.lineTo(x, base - 34 * Math.sin(x / 1024 * Math.PI * (L ? 2.3 : 1.4) + L * 2) - 10 * R() * L);
      c.lineTo(1024, 768); c.closePath(); c.fillStyle = rgb(L ? near : far); c.fill();
    }
    R = rnd(3);
    for (k = 0; k < 7; k++) {
      var hxp = 60 + R() * 904, w = 18 + R() * 14, h = 12 + R() * 10, y = 768 * 0.7 - 34 * Math.sin(hxp / 1024 * Math.PI * 2.3 + 2) - h + 4;
      c.fillStyle = rgb(mix(near, [0, 0, 0], 0.25)); c.fillRect(hxp, y, w, h);
      c.beginPath(); c.moveTo(hxp - 3, y); c.lineTo(hxp + w / 2, y - h * 0.6); c.lineTo(hxp + w + 3, y); c.closePath(); c.fill();
      if (dn < 0.3 && R() > 0.25) { c.fillStyle = "rgba(255,209,115,.95)"; c.fillRect(hxp + w * 0.3, y + h * 0.35, 4, 4); }
    }
  }
  function buildClouds(code, dn, tw) {
    clouds.innerHTML = ""; fog.innerHTML = "";
    var cl = cloudiness(code), n = Math.round(cl * 10) + (code === 0 ? 1 : 0), stormy = isRain(code) || isSnow(code) || code >= 95, k, R = rnd(900);
    var lit = mix(hx(0x2a3350), [255, 255, 255], dn); lit = mix(lit, hx(0xffb59a), tw * 0.7); if (stormy) lit = mix(lit, hx(0x6e7884), 0.55 * dn + 0.2);
    var shade = mix(lit, hx(0x1a2030), stormy ? 0.55 : 0.3), imgs = [];
    for (k = 0; k < 3; k++) imgs.push(cloudImg(31 + k * 17, 260 + k * 60, lit, shade));
    for (k = 0; k < n; k++) {
      var src = imgs[k % 3], s = 0.7 + R() * 0.9, w = src.width * s, cv = canvas(src.width, src.height), d = 160 + R() * 160;
      cv.getContext("2d").drawImage(src, 0, 0);
      css(cv, { position: "absolute", left: 0, top: (768 * (0.05 + 0.42 * R())) + "px", width: w + "px", height: (src.height * s) + "px",
                opacity: 0.75 + 0.25 * R(), webkitAnimation: "cdrift " + d + "s linear " + (-R() * d) + "s infinite" });
      clouds.appendChild(cv);
    }
    if (code === 45 || code === 48) for (k = 0; k < 3; k++) {
      var fc = rgb(mix(hx(0x3a4252), hx(0xe6ecf2), dn), 0.55), band = mk("div", "abs", fog);
      css(band, { left: "-200px", top: (768 * (0.38 + k * 0.12)) + "px", width: "1424px", height: "160px",
                  background: "-webkit-linear-gradient(top,rgba(0,0,0,0)," + fc + ",rgba(0,0,0,0))", webkitAnimation: "fogd " + (40 + k * 13) + "s ease-in-out infinite alternate" });
    }
  }
  function buildPrecip(code) {
    precip.innerHTML = "";
    var k, R = rnd(8), e, n;
    if (isRain(code)) {
      n = (code === 51 || code === 53 || code === 61 || code === 80) ? 40 : 80;
      for (k = 0; k < n; k++) { e = mk("i", "drop", precip); css(e, { left: (R() * 1110) + "px", opacity: 0.4 + R() * 0.6, webkitAnimation: "rain " + (0.9 + R() * 0.5) + "s linear " + (-R() * 2) + "s infinite" }); }
    }
    if (isSnow(code)) {
      n = code === 75 || code === 86 ? 70 : 45;
      for (k = 0; k < n; k++) { e = mk("i", "flake", precip); var s = 0.5 + R(); css(e, { left: (R() * 1024) + "px", opacity: 0.4 + R() * 0.6, width: 7 * s + "px", height: 7 * s + "px", webkitAnimation: "snow " + (9 + R() * 8) + "s linear " + (-R() * 15) + "s infinite" }); }
    }
    flash.style.webkitAnimation = code >= 95 ? "flash 17s infinite" : "";
  }
  function updateSky() {
    if (!S0) return;
    var c = wxCode(S0), t = nowMinute(), r = S0.sun ? minuteOf(S0.sun.rise) : 420, s = S0.sun ? minuteOf(S0.sun.set) : 1080, tw45 = 45;
    var dn = Math.max(0, Math.min(1, Math.min((t - r) / tw45, (s - t) / tw45) * 0.5 + 0.5)), tw = Math.max(0, 1 - Math.min(Math.abs(t - r), Math.abs(t - s)) / tw45);
    var st = (t - r) / (s - r), up = t > r && t < s, nt = up ? -1 : ((t >= s ? t - s : t + 1440 - s) / (1440 - (s - r))), cl = cloudiness(c);
    dayness = dn;
    var top = mix(hx(0x050a1a), hx(0x2f7fd6), dn), mid = mix(hx(0x0b1630), hx(0x5fa6e8), dn), hor = mix(hx(0x17233f), hx(0xa9d4f5), dn),
        grey = mix(hx(0x0d121b), hx(0x8c99a7), dn);
    top = mix(top, hx(0x233066), tw * 0.6); mid = mix(mid, hx(0x7a4f8e), tw * 0.75); hor = mix(hor, hx(0xf2895c), tw * 0.9);
    top = mix(top, grey, cl * 0.75); mid = mix(mid, grey, cl * 0.7); hor = mix(hor, mix(grey, [255, 255, 255], 0.12 * dn), cl * 0.6);
    sky.style.background = "-webkit-linear-gradient(top," + rgb(top) + " 0%," + rgb(mid) + " 55%," + rgb(hor) + " 85%)";
    stars.style.opacity = (1 - dn) * (1 - cl * 0.9);
    var horizon = 768 * 0.62, arc = 768 * 0.48;
    css(sun, { left: (1024 * (0.08 + 0.84 * st)) + "px", top: (horizon - Math.sin(Math.PI * Math.max(0, Math.min(1, st))) * arc) + "px", opacity: up ? 1 - cl * 0.85 : 0 });
    css(moon, { left: (1024 * (0.08 + 0.84 * Math.max(0, nt))) + "px", top: (horizon - Math.sin(Math.PI * Math.max(0, Math.min(1, nt))) * arc * 0.9) + "px", opacity: nt >= 0 ? 1 - cl * 0.8 : 0 });
    var ck = c + "-" + dn.toFixed(1) + "-" + tw.toFixed(1);
    if (ck !== cloudKey) { cloudKey = ck; buildClouds(c, dn, tw); }
    var hk = dn.toFixed(1) + "-" + tw.toFixed(1) + "-" + isSnow(c);
    if (hk !== hillKey) { hillKey = hk; drawHills(dn, tw, isSnow(c)); }
    if (c !== code) { code = c; buildPrecip(c); }
    drawMoon(moonPhase(new Date()));
  }
  var ui = mk("div", "abs", root), clk = mk("div", "abs", ui), dte = mk("div", "abs", ui), wx = mk("div", "abs", ui), sumT = mk("div", "abs", ui), sumL = mk("div", "abs", ui), cards = mk("div", "abs", ui);
  css(ui, { left: 0, top: 0, width: "1024px", height: "710px", color: "#fff", textShadow: "0 1px 6px rgba(0,13,38,.45)" });
  css(clk, { left: "28px", top: "4px", fontSize: "104px", fontWeight: 300, letterSpacing: "-2px" });
  css(dte, { left: "32px", top: "122px", fontSize: "20px", fontWeight: 500 }); css(wx, { left: "32px", top: "148px", fontSize: "20px", fontWeight: 500 });
  css(sumT, { right: "32px", top: "30px", width: "540px", textAlign: "right", fontSize: "26px", fontWeight: 600 });
  css(sumL, { right: "32px", top: "68px", width: "540px", textAlign: "right", fontSize: "15px", lineHeight: "21px", fontWeight: 500 });
  css(cards, { left: 0, top: 0, width: "1024px", height: "710px", textShadow: "none" });
  function updateCards() {
    var g = dayness > 0.5 ? ["rgba(255,255,255,.72)", "rgba(255,255,255,.6)", "#13202d", "#4e5d6c", "rgba(19,32,45,.12)", "#0a84ff"]
                          : ["rgba(10,16,32,.6)", "rgba(255,255,255,.12)", "#eef2fa", "#9aa6c0", "rgba(255,255,255,.12)", "#5aa2ff"];
    glassCards(cards, S0, g, 452);
  }
  this.update = function (S) {
    S0 = S;
    var more = S.summary.more.slice(0);
    if (S.summary.extra) more.push("+" + S.summary.extra + " more");
    wx.innerHTML = S.weather ? esc(wxLine(S.weather) + " · " + S.weather.place) : "";
    sumT.innerHTML = esc(S.summary.title);
    sumL.innerHTML = esc(S.summary.line) + (more.length ? "<br>" + esc(more.join(" · ")) : "");
    updateSky(); lastSky = new Date().getTime();
    updateCards();
  };
  this.tick = function (d) {
    clk.innerHTML = hm(d); dte.innerHTML = longDate(d);
    if (new Date().getTime() - lastSky > 60000) { lastSky = new Date().getTime(); updateSky(); updateCards(); }
  };
  this.run = function (on) { running = on; root.className = on ? "" : "paused"; };
  this.stop = function () {};
};

/* ======================= Pixel art ======================= */
// A 256x192 pixel scene drawn at 4x (every pixel a 4x4 block), same art as HLSkinPixel.m.
SKINS.pixel = function (root) {
  var PW = 256, PH = 192, K = 4, cv = canvas(PW * K, PH * K), ctx = cv.getContext("2d"), S0 = null, bg = null, bgKey = "", ov = null,
      frame = 0, timer = null, bubble = "", typed = 0, night = false, dusk = false, hs = [], lastMin = "";
  css(cv, { position: "absolute", left: 0, top: 0 });
  root.appendChild(cv);
  function hexs(h) { return "#" + ("000000" + h.toString(16)).slice(-6); }
  function px(c, x, y, w, h, col) { c.fillStyle = typeof col === "number" ? hexs(col) : col; c.fillRect(x * K, y * K, w * K, h * K); }
  function txt(c, t, x, y, s, col, sh) {
    if (sh) dotDraw(c, t, (x + s) * K, (y + s) * K, s * K, s * K, false, hexs(sh), null);
    dotDraw(c, t, x * K, y * K, s * K, s * K, false, hexs(col), null);
  }
  function tw(t, s) { return dotW(t, s); }
  function phase() {
    var t = nowMinute(), r = S0.sun ? minuteOf(S0.sun.rise) : 420, s = S0.sun ? minuteOf(S0.sun.set) : 1080;
    night = t < r - 30 || t > s + 30; dusk = !night && (Math.abs(t - r) < 45 || Math.abs(t - s) < 45);
  }
  function background() {
    var c = canvas(PW * K, PH * K), g = c.getContext("2d"), code = wxCode(S0), grey = code >= 3, i, x, y, R, row, w, h, top, base,
        day = [0x3e8ee8, 0x4e9cf0, 0x62acf5, 0x79bdf8, 0x93cdfa, 0xaeddfc], nig = [0x0e1030, 0x131640, 0x191d4e, 0x20255c, 0x282e6a, 0x323a78],
        dus = [0x2c2f6e, 0x4a3a84, 0x7b4a92, 0xc0567e, 0xf07a64, 0xffb262], gry = [0x5e6878, 0x67717f, 0x717b88, 0x7c8692, 0x87909b, 0x939ba5],
        band = night ? nig : dusk ? dus : grey ? gry : day, moon = moonPhase(new Date());
    for (i = 0; i < 6; i++) px(g, 0, i * 14, PW, 14, band[i]);
    for (i = 1; i < 6; i++) for (x = i % 2; x < PW; x += 2) px(g, x, i * 14 - 1, 1, 1, band[i]);
    px(g, 0, 84, PW, 30, band[5]);
    if (night) {
      R = rnd(12);
      for (i = 0; i < 70; i++) px(g, Math.floor(R() * PW), Math.floor(R() * 80), 1, 1, R() > 0.7 ? 0xffffff : 0x9aa4d8);
      var off = moon < 0.5 ? -14 * (moon * 2) : 14 * (2 - moon * 2);
      for (y = -7; y <= 7; y++) for (x = -7; x <= 7; x++) {
        if (x * x + y * y > 49) continue;
        px(g, 226 + x, 72 + y, 1, 1, (x - off) * (x - off) + y * y <= 49 ? 0x262c5c : ((x + y) % 5 === 0 ? 0xe2dcc4 : 0xfff6da));
      }
    } else if (!grey) {
      for (y = -10; y <= 10; y++) for (x = -10; x <= 10; x++) {
        var d2 = x * x + y * y;
        if (d2 <= 64) px(g, 226 + x, (dusk ? 80 : 70) + y, 1, 1, dusk ? 0xffd166 : 0xfff3a6);
        else if (d2 <= 100 && (x + y) % 2 === 0) px(g, 226 + x, (dusk ? 80 : 70) + y, 1, 1, dusk ? 0xff9f5a : 0xffe27a);
      }
    }
    var far = night ? 0x252a5a : dusk ? 0x5b4a8a : grey ? 0x5a6475 : 0x7f9cd6, near = night ? 0x181b3e : dusk ? 0x3b2f64 : grey ? 0x454e5e : 0x5b78b8;
    R = rnd(77);
    for (row = 0; row < 2; row++) {
      x = -4;
      while (x < PW) {
        w = 10 + Math.floor(R() * 16); h = (row ? 16 : 22) + Math.floor(R() * (row ? 18 : 20));
        if (x > 196 && x < 250) h = Math.min(h, row ? 24 : 30);
        base = 114; top = base - h;
        px(g, x, top, w, h, row ? near : far);
        if (R() > 0.6) px(g, x + Math.floor(w / 2) - 1, top - 4, 1, 4, row ? near : far);
        for (y = top + 3; y < base - 2; y += 4) for (var wx = x + 2; wx < x + w - 2; wx += 3)
          if (night ? R() > 0.55 : R() > 0.85) px(g, wx, y, 1, 2, night ? 0xffd36b : (row ? 0x9ec1f5 : 0xb9d3fa));
        x += w + (row ? 1 : 3);
      }
    }
    var grass = night ? 0x1f5a3a : 0x3fae5a, grassD = night ? 0x17452c : 0x2f8a47;
    px(g, 0, 114, PW, 78, grass);
    for (x = 0; x < PW; x += 2) px(g, x, 114, 1, 1, night ? 0x2b7a4e : 0x6bd47a);
    R = rnd(3);
    for (i = 0; i < 60; i++) px(g, Math.floor(R() * PW), 118 + Math.floor(R() * 50), 2, 1, grassD);
    px(g, 0, 172, PW, 20, night ? 0x2a2030 : 0x7a5236);
    for (x = 0; x < PW; x += 3) px(g, x, 172, 2, 1, grassD);
    return c;
  }
  function battery(g, x, y, b) {
    var lv = b.level;
    px(g, x, y, 9, 5, 0x1b1d33); px(g, x + 9, y + 1, 1, 3, 0x1b1d33); px(g, x + 1, y + 1, 7, 3, 0x3a3f66);
    px(g, x + 1, y + 1, Math.max(1, Math.round(7 * lv / 100)), 3, lv <= 10 ? 0xff4d5e : lv <= 20 ? 0xffc94a : 0x52e07a);
  }
  function wxIcon(g, x, y) {
    var code = wxCode(S0), k, r, rows = ["..###", ".##..", "##...", "##...", "##...", ".##..", "..###"];
    if (code <= 1) {
      if (night) { for (r = 0; r < 7; r++) for (k = 0; k < 5; k++) if (rows[r].charAt(k) === "#") px(g, x + 2 + k, y + 1 + r, 1, 1, 0xfff6da); }
      else { px(g, x + 2, y + 2, 6, 6, 0xffe27a); px(g, x + 4, y, 2, 10, 0xffe27a); px(g, x, y + 4, 10, 2, 0xffe27a); }
      return;
    }
    px(g, x + 1, y + 3, 9, 4, 0xf2f4fa); px(g, x + 3, y + 1, 4, 3, 0xf2f4fa); px(g, x + 2, y + 6, 7, 1, 0xc9cfde);
    if (isRain(code)) for (k = 0; k < 3; k++) px(g, x + 2 + k * 3, y + 8, 1, 2, 0x7cc0ff);
    if (isSnow(code)) for (k = 0; k < 3; k++) px(g, x + 2 + k * 3, y + 8 + (k % 2), 1, 1, 0xffffff);
  }
  function overlay() {
    var c = canvas(PW * K, PH * K), g = c.getContext("2d"), d = new Date(), ink = 0xffffff, sh = 0x1b1d33, w = S0.weather, i, x, y, ch, lab, st, lamp, cw, b, h, cx, name, nw, tagW, t, rows, k, v, vc, lit, q, val,
        map = { internet: "NET", vpn: "VPN", dns: "DNS", tailscale: "MESH", backups: "BKUP" };
    var clock = hm(d);
    txt(g, clock, 6, 5, 2, ink, sh); txt(g, ampm(d), 8 + tw(clock, 2), 12, 1, ink, sh);
    txt(g, (DAYS[d.getDay()].slice(0, 3) + " " + MONTHS[d.getMonth()].slice(0, 3) + " " + d.getDate()).toUpperCase(), 6, 23, 1, 0xdde6ff, sh);
    if (w) {   // one word, so it never runs under the speech bubble
      var wt = w.text.toUpperCase().split(" ").pop().replace("THUNDERSTORM", "STORM");
      wxIcon(g, 6, 33); txt(g, w.temp_f + "°F " + wt, 18, 35, 1, ink, sh);
    }
    x = 6; y = 48;
    for (i = 0; i < (S0.chips || []).length; i++) {
      ch = S0.chips[i];
      lab = map[ch.id] || ch.label.split(" ")[0].toUpperCase();
      st = ch.state; lamp = st === "crit" ? 0xff4d5e : st === "warn" ? 0xffc94a : st === "ok" ? 0x52e07a : 0x8890a8;
      cw = tw(lab, 1) + 9 + (ch.battery ? 12 : 0);
      px(g, x, y, cw, 11, 0x1b1d33); px(g, x + 1, y + 1, cw - 2, 9, 0x2e3358); px(g, x + 2, y + 3, 4, 5, lamp); px(g, x + 2, y + 3, 1, 1, 0xffffff);
      txt(g, lab, x + 8, y + 2, 1, ink, 0);
      if (ch.battery) battery(g, x + 8 + tw(lab, 1) + 2, y + 3, ch.battery);
      x += cw + 3;
    }
    for (i = 0; i < hs.length; i++) {
      h = hs[i]; cx = 31 + i * 64;
      name = h.title.toUpperCase().slice(0, 9); nw = tw(name, 1); tagW = nw + 6 + (h.battery ? 12 : 0);
      px(g, cx - Math.floor(tagW / 2), 119, tagW, 11, 0x1b1d33); px(g, cx - Math.floor(tagW / 2) + 1, 120, tagW - 2, 9, 0xf6f3e8);
      txt(g, name, cx - Math.floor(tagW / 2) + 3, 121, 1, 0x1b1d33, 0);
      if (h.battery) battery(g, cx - Math.floor(tagW / 2) + 3 + nw + 2, 122, h.battery);
      t = third(h);
      rows = [["CPU", h.cpu, Math.round(h.cpu) + "%"], ["RAM", h.ram, Math.round(h.ram) + "%"], [t[0] === "Temp" ? "TMP" : "DSK", t[2], t[1].replace("°", "").toUpperCase()]];
      for (k = 0; k < 3; k++) {
        y = 134 + k * 10; v = rows[k][1]; vc = v > 85 ? 0xff6b7d : v > 70 ? 0xffd36b : ink;
        txt(g, rows[k][0], cx - 29, y, 1, 0xc9d4f2, sh);
        lit = Math.ceil(Math.min(100, v) / 25 - 0.001);
        for (q = 0; q < 4; q++) px(g, cx - 10 + q * 4, y + 1, 3, 5, q < Math.max(1, lit) ? (q >= 3 ? 0xff4d5e : q >= 2 ? 0xffc94a : 0x52e07a) : 0x1b1d33);
        val = rows[k][2]; txt(g, val, cx + 29 - tw(val, 1), y, 1, vc, sh);
      }
    }
    return c;
  }
  function character(g, h, i, f) {
    var bodies = [0xb8c2d8, 0x6c7be0, 0xb57be0, 0xf2a65a], body = bodies[i % 4], dark = 0x1b1d33, up = h.reachable, st = h.state,
        cx = 31 + i * 64, bob = up && (Math.floor(f / 2) + i) % 2 ? -1 : 0, x = cx - 11, y = 86 + bob, k;
    px(g, cx - 10, 114, 20, 2, 0x2a7a40);
    px(g, x, y, 22, 26, dark); px(g, x + 1, y + 1, 20, 24, body); px(g, x + 1, y + 1, 20, 1, 0xffffff); px(g, x + 19, y + 2, 2, 23, 0x000000);
    px(g, x + 17, y + 2, 4, 23, "rgba(0,0,0,.18)");
    px(g, x + 3, y + 26, 5, 2 - bob, dark); px(g, x + 14, y + 26, 5, 2 - bob, dark);
    var scr = !up ? 0x8890a8 : st === "crit" ? 0xff6b7d : st === "warn" ? 0xffd36b : 0x7dffb0, blinkNow = up && (f + i * 7) % 23 === 0;
    px(g, x + 3, y + 3, 16, 11, dark); px(g, x + 4, y + 4, 14, 9, 0x0f1a2a);
    if (!up) { px(g, x + 6, y + 8, 3, 1, scr); px(g, x + 13, y + 8, 3, 1, scr); px(g, x + 9, y + 11, 4, 1, scr); }
    else if (st === "crit") {
      for (k = 0; k < 3; k++) { px(g, x + 6 + k, y + 6 + k, 1, 1, scr); px(g, x + 8 - k, y + 6 + k, 1, 1, scr); px(g, x + 13 + k, y + 6 + k, 1, 1, scr); px(g, x + 15 - k, y + 6 + k, 1, 1, scr); }
      px(g, x + 9, y + 11, 4, 1, scr); px(g, x + 8, y + 12, 1, 1, scr); px(g, x + 13, y + 12, 1, 1, scr);
    } else if (st === "warn") {
      if (blinkNow) { px(g, x + 6, y + 7, 3, 1, scr); px(g, x + 13, y + 7, 3, 1, scr); }
      else { px(g, x + 6, y + 6, 3, 3, scr); px(g, x + 13, y + 6, 3, 3, scr); px(g, x + 7, y + 7, 1, 1, 0x0f1a2a); px(g, x + 14, y + 7, 1, 1, 0x0f1a2a); }
      px(g, x + 8, y + 11, 6, 1, scr);
    } else {
      if (blinkNow) { px(g, x + 6, y + 7, 3, 1, scr); px(g, x + 13, y + 7, 3, 1, scr); }
      else { px(g, x + 6, y + 7, 1, 1, scr); px(g, x + 7, y + 6, 1, 1, scr); px(g, x + 8, y + 7, 1, 1, scr); px(g, x + 13, y + 7, 1, 1, scr); px(g, x + 14, y + 6, 1, 1, scr); px(g, x + 15, y + 7, 1, 1, scr); }
      px(g, x + 8, y + 10, 1, 1, scr); px(g, x + 9, y + 11, 4, 1, scr); px(g, x + 13, y + 10, 1, 1, scr);
    }
    px(g, x + 4, y + 17, 12, 1, dark); px(g, x + 4, y + 20, 12, 1, dark);
    var rate = Math.max(1, 4 - Math.floor(h.cpu / 25)), on = up && (Math.floor(f / rate) + i) % 2 === 0;
    px(g, x + 17, y + 17, 2, 1, on ? 0x52e07a : 0x2a3350);
    px(g, x + 17, y + 20, 2, 1, up ? (st === "ok" ? 0x52e07a : st === "warn" ? 0xffc94a : 0xff4d5e) : 0x2a3350);
    if (!up) txt(g, "Z", x + 18, y - 4 - f % 8, 1, 0xdde6ff, 0x1b1d33);
    else if (st === "crit" && f % 2 === 0) {
      px(g, cx - 4, y - 13, 9, 10, 0x1b1d33); px(g, cx - 3, y - 12, 7, 8, 0xff4d5e); px(g, cx, y - 11, 1, 4, 0xffffff); px(g, cx, y - 6, 1, 1, 0xffffff); px(g, cx - 1, y - 3, 3, 1, 0x1b1d33);
    } else if (st === "warn") { var dy = Math.floor(f / 2) % 6; px(g, x - 2, y + 2 + dy, 2, 3, 0x7cc0ff); px(g, x - 1, y + 1 + dy, 1, 1, 0x7cc0ff); }
  }
  function wrap(s, w, max) {
    var words = s.split(" "), lines = [], cur = "", i, wd;
    for (i = 0; i < words.length; i++) {
      wd = words[i].slice(0, w);
      if (cur.length && cur.length + 1 + wd.length > w) { lines.push(cur); cur = ""; }
      cur += (cur.length ? " " : "") + wd;
    }
    if (cur.length) lines.push(cur);
    if (lines.length > max) { lines = lines.slice(0, max); lines[max - 1] = lines[max - 1].slice(0, w - 2) + ".."; }
    return lines;
  }
  function drawBubble(g) {
    var lines = wrap(bubble, 21, 3), bw = 6 * 21 + 8, bh = 9 * Math.max(1, lines.length) + 7, bx = PW - bw - 6, by = 6, left = Math.min(typed, bubble.length), i, ln, part,
        ink = S0.critical ? 0xc0283a : problems(S0).length ? 0x8a4b00 : 0x1b6e3a;
    px(g, bx + 1, by, bw - 2, bh, 0x1b1d33); px(g, bx, by + 1, bw, bh - 2, 0x1b1d33); px(g, bx + 1, by + 1, bw - 2, bh - 2, 0xf6f3e8);
    px(g, bx + 14, by + bh - 1, 6, 2, 0xf6f3e8); px(g, bx + 12, by + bh + 1, 5, 2, 0xf6f3e8);
    px(g, bx + 11, by + bh + 1, 1, 3, 0x1b1d33); px(g, bx + 12, by + bh + 3, 3, 1, 0x1b1d33); px(g, bx + 20, by + bh - 1, 1, 2, 0x1b1d33); px(g, bx + 17, by + bh + 1, 3, 1, 0x1b1d33);
    for (i = 0; i < lines.length && left > 0; i++) {
      ln = lines[i]; part = left >= ln.length ? ln : ln.slice(0, left);
      txt(g, part, bx + 5, by + 4 + i * 9, 1, ink, 0);
      left = left > ln.length + 1 ? left - ln.length - 1 : 0;
    }
  }
  function draw() {
    if (!S0) return;
    phase();
    var code = wxCode(S0), key = night + "" + dusk + (code >= 3) + moonPhase(new Date()).toFixed(2), f = frame, i, n, w, y, x, cloud, cshade, R;
    if (key !== bgKey) { bgKey = key; bg = background(); }
    ctx.drawImage(bg, 0, 0);
    if (night) { R = rnd(12 + Math.floor(f / 3)); for (i = 0; i < 8; i++) px(ctx, Math.floor(R() * PW), Math.floor(R() * 80), 1, 1, 0xffffff); }
    n = code === 0 ? 1 : code <= 2 ? 3 : 5;
    cloud = night ? 0x4a5285 : code >= 3 ? 0xc9cfda : 0xffffff; cshade = night ? 0x383f6e : code >= 3 ? 0xa4acba : 0xd8e4f5;
    for (i = 0; i < n; i++) {
      w = 22 + (i * 13) % 18; y = 58 + (i * 11) % 22;
      x = ((i * 97 + Math.floor(f / (2 + i % 2))) % (PW + w + 20)) - w - 10;
      px(ctx, x + 4, y, w - 8, 3, cloud); px(ctx, x, y + 3, w, 5, cloud); px(ctx, x + 2, y + 8, w - 4, 2, cshade); px(ctx, x + Math.floor(w / 3), y - 2, Math.floor(w / 3), 2, cloud);
    }
    if (isRain(code)) for (i = 0; i < 40; i++) px(ctx, (i * 37 + f * 3) % PW, (i * 53 + f * 9) % 140, 1, 3, 0x9ccbff);
    if (isSnow(code)) for (i = 0; i < 40; i++) px(ctx, ((i * 37 + Math.floor(f / 2) + Math.floor(3 * Math.sin((f + i) / 4))) % PW + PW) % PW, (i * 53 + f * 2) % 140, 1, 1, 0xffffff);
    ctx.drawImage(ov, 0, 0);
    for (i = 0; i < hs.length; i++) character(ctx, hs[i], i, f);
    drawBubble(ctx);
  }
  cv.onclick = function (e) {
    var r = cv.getBoundingClientRect(), x = (e.clientX - r.left) / r.width * PW, y = (e.clientY - r.top) / r.height * PH, i;
    for (i = 0; i < hs.length; i++) if (Math.abs(x - (31 + i * 64)) < 30 && y > 70 && y < 166) { openHost(hs[i].id); return; }
  };
  this.update = function (S) {
    S0 = S; hs = hosts(S);
    var p = problems(S), b = p.length ? p[0].toUpperCase() : "ALL SYSTEMS GO! EVERYONE IS HAPPY.";
    if (p.length > 1) b += " (+" + (p.length - 1) + " MORE)";
    if (b !== bubble) { bubble = b; typed = timer ? 0 : b.length; }
    ov = overlay(); draw();
  };
  this.tick = function (d) { var m = hm(d); if (S0 && m !== lastMin) { lastMin = m; ov = overlay(); if (!timer) draw(); } };
  this.run = function (on) {
    if (timer) clearInterval(timer);
    timer = null;
    if (on) timer = setInterval(function () { frame++; if (typed < bubble.length) typed += 2; draw(); }, 250);
    else { typed = bubble.length; draw(); }
  };
  this.stop = function () { if (timer) clearInterval(timer); timer = null; };
};
