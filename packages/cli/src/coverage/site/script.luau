--!strict
-- The coverage site's script (_playthrough/coverage.js): sortable tables, filters, stepping
-- through the lines not run, and the overview's charts.

return [==[
(function () {
  "use strict";
  var tip = document.getElementById("tip");
  function showTip(text, x, y) {
    tip.textContent = text; tip.hidden = false;
    var w = tip.offsetWidth, h = tip.offsetHeight;
    tip.style.left = Math.min(window.innerWidth - w - 8, x + 12) + "px";
    tip.style.top = Math.max(8, y - h - 12) + "px";
  }
  function hideTip() { tip.hidden = true; }
  document.addEventListener("mouseover", function (e) {
    var el = e.target.closest && e.target.closest("[data-tip]");
    if (el) { var r = el.getBoundingClientRect(); showTip(el.getAttribute("data-tip"), r.left, r.top); }
  });
  document.addEventListener("mouseout", function (e) { if (e.target.closest && e.target.closest("[data-tip]")) hideTip(); });
  document.addEventListener("focusin", function (e) {
    var el = e.target.closest && e.target.closest("[data-tip]");
    if (el) { var r = el.getBoundingClientRect(); showTip(el.getAttribute("data-tip"), r.left, r.top); }
  });
  document.addEventListener("focusout", hideTip);

  // Sortable tables: each header button sorts by its column's data-v, numbers as numbers.
  document.querySelectorAll("table.sortable").forEach(function (table) {
    var heads = table.querySelectorAll("thead th");
    heads.forEach(function (th, column) {
      var button = th.querySelector("button");
      if (!button) return;
      button.addEventListener("click", function () {
        var ascending = th.getAttribute("aria-sort") !== "ascending";
        heads.forEach(function (other) { other.removeAttribute("aria-sort"); });
        th.setAttribute("aria-sort", ascending ? "ascending" : "descending");
        var body = table.tBodies[0];
        var rows = Array.prototype.slice.call(body.rows);
        rows.sort(function (a, b) {
          var x = a.cells[column].getAttribute("data-v"), y = b.cells[column].getAttribute("data-v");
          var nx = parseFloat(x), ny = parseFloat(y);
          var order = (!isNaN(nx) && !isNaN(ny)) ? nx - ny : String(x).localeCompare(String(y));
          return ascending ? order : -order;
        });
        rows.forEach(function (row) { body.appendChild(row); });
      });
    });
  });
  document.querySelectorAll("[data-filter-for]").forEach(function (input) {
    var table = document.getElementById(input.getAttribute("data-filter-for"));
    input.addEventListener("input", function () {
      var text = input.value.toLowerCase();
      Array.prototype.forEach.call(table.tBodies[0].rows, function (row) {
        row.hidden = (row.getAttribute("data-filter") || "").toLowerCase().indexOf(text) < 0;
      });
    });
  });

  // Lines not run: the buttons and n / p step through them.
  var missed = Array.prototype.slice.call(document.querySelectorAll("tr.miss, tr.part"));
  var at = -1;
  function jump(step) {
    if (!missed.length) return;
    at = (at + step + missed.length) % missed.length;
    var row = missed[at];
    history.replaceState(null, "", "#" + row.id);
    row.scrollIntoView({ block: "center" });
    row.querySelector("a").focus({ preventScroll: true });
  }
  document.querySelectorAll("[data-jump]").forEach(function (button) {
    button.addEventListener("click", function () { jump(parseInt(button.getAttribute("data-jump"), 10)); });
  });
  document.addEventListener("keydown", function (e) {
    if (e.target.closest("input, select, textarea") || e.ctrlKey || e.metaKey || e.altKey) return;
    if (e.key === "n") jump(1); else if (e.key === "p") jump(-1);
  });

  var dataNode = document.getElementById("coverage-data");
  if (!dataNode) return;
  var DATA = JSON.parse(dataNode.textContent);
  var runs = DATA.runs, now = runs[runs.length - 1];
  var NS = "http://www.w3.org/2000/svg";
  function pct(pair) { return pair[1] ? pair[0] / pair[1] * 100 : null; }
  function shown(v) {
    if (v === null || v === undefined) return "–";
    var t = v.toFixed(1); if (t === "100.0" && v < 100) t = "99.9"; return t + "%";
  }
  function el(name, attrs, parent) {
    var node = document.createElementNS(NS, name);
    for (var key in attrs) node.setAttribute(key, attrs[key]);
    if (parent) parent.appendChild(node);
    return node;
  }
  function date(at) { var d = new Date(at * 1000); return d.toLocaleString(undefined, { month: "short", day: "numeric", hour: "2-digit", minute: "2-digit" }); }
  function esc(text) { return String(text).replace(/[&<>"]/g, function (c) { return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]; }); }

  // The trend: lines, functions and branches over this kind's runs, with a crosshair tooltip.
  var SERIES = [["Lines", "l", "s1"], ["Functions", "f", "s2"], ["Branches", "b", "s3"]];
  var kindRuns = runs.filter(function (r) { return r.kind === DATA.kind; });
  var trend = document.getElementById("trend");
  function drawTrend() {
    trend.innerHTML = "";
    if (kindRuns.length < 2) {
      trend.innerHTML = '<div class="empty">The trend starts with the next run with --coverage.</div>';
      return;
    }
    var legend = document.createElement("div"); legend.className = "legend";
    SERIES.forEach(function (s) { legend.innerHTML += '<span style="--swatch: var(--' + s[2] + ')">' + s[0] + "</span>"; });
    trend.appendChild(legend);
    // Drawn at the box's width, so the chart fills it with text at its real size.
    var W = Math.max(320, Math.floor(trend.clientWidth) || 860), H = 260, L = 44, R = 96, T = 12, B = 28;
    var svg = el("svg", { viewBox: "0 0 " + W + " " + H, class: "chart", role: "img", "aria-label": "Coverage over the last " + kindRuns.length + " runs" }, trend);
    var x = function (i) { return L + (W - L - R) * (kindRuns.length === 1 ? 0.5 : i / (kindRuns.length - 1)); };
    var y = function (v) { return T + (H - T - B) * (1 - v / 100); };
    [0, 25, 50, 75, 100].forEach(function (v) {
      el("line", { x1: L, x2: W - R, y1: y(v), y2: y(v), class: "grid" }, svg);
      el("text", { x: L - 8, y: y(v) + 4, "text-anchor": "end" }, svg).textContent = v + "%";
    });
    [0, kindRuns.length - 1].forEach(function (i) {
      el("text", { x: x(i), y: H - 8, "text-anchor": i === 0 ? "start" : "end" }, svg).textContent = date(kindRuns[i].at);
    });
    var ends = [];
    SERIES.forEach(function (s) {
      var d = "", last = null;
      kindRuns.forEach(function (r, i) {
        var v = pct(r[s[1]]); if (v === null) return;
        d += (d ? "L" : "M") + x(i).toFixed(1) + " " + y(v).toFixed(1); last = [i, v];
      });
      if (!d) return;
      el("path", { d: d, class: "line " + s[2] }, svg);
      ends.push({ s: s, i: last[0], v: last[1] });
    });
    // Direct labels at the line ends, nudged apart so they never overlap.
    ends.sort(function (a, b) { return y(a.v) - y(b.v); });
    var lastY = -Infinity;
    ends.forEach(function (e) {
      var ly = Math.max(y(e.v) + 4, lastY + 14); lastY = ly;
      el("circle", { cx: x(e.i), cy: y(e.v), r: 4, class: "dot " + e.s[2] }, svg);
      el("text", { x: x(e.i) + 8, y: ly, class: "label" }, svg).textContent = e.s[0] + " " + shown(e.v);
    });
    var cross = el("line", { y1: T, y2: H - B, class: "cross", visibility: "hidden" }, svg);
    var hit = el("rect", { x: L, y: T, width: W - L - R, height: H - T - B, fill: "transparent", tabindex: "0", "aria-label": "Move along the runs with the arrow keys" }, svg);
    var focusIndex = kindRuns.length - 1;
    function show(i, cx, cy) {
      var r = kindRuns[i];
      cross.setAttribute("x1", x(i)); cross.setAttribute("x2", x(i)); cross.setAttribute("visibility", "visible");
      showTip(date(r.at) + "\n" + SERIES.map(function (s) { return s[0] + ": " + shown(pct(r[s[1]])) + " (" + r[s[1]][0] + "/" + r[s[1]][1] + ")"; }).join("\n"), cx, cy);
    }
    hit.addEventListener("mousemove", function (e) {
      var box = svg.getBoundingClientRect();
      var px = (e.clientX - box.left) / box.width * W;
      var i = Math.round((px - L) / (W - L - R) * (kindRuns.length - 1));
      focusIndex = Math.max(0, Math.min(kindRuns.length - 1, i));
      show(focusIndex, e.clientX, e.clientY);
    });
    hit.addEventListener("mouseleave", function () { cross.setAttribute("visibility", "hidden"); hideTip(); });
    hit.addEventListener("keydown", function (e) {
      if (e.key !== "ArrowLeft" && e.key !== "ArrowRight") return;
      e.preventDefault();
      focusIndex = Math.max(0, Math.min(kindRuns.length - 1, focusIndex + (e.key === "ArrowRight" ? 1 : -1)));
      var box = svg.getBoundingClientRect();
      show(focusIndex, box.left + x(focusIndex) / W * box.width, box.top + 40);
    });
    hit.addEventListener("blur", function () { cross.setAttribute("visibility", "hidden"); hideTip(); });
  }
  function trendTable() {
    var html = '<table class="list"><thead><tr><th>Run</th>' + SERIES.map(function (s) { return '<th class="num">' + s[0] + "</th>"; }).join("") + "</tr></thead><tbody>";
    kindRuns.slice().reverse().forEach(function (r) {
      html += "<tr><td>" + esc(date(r.at)) + "</td>" + SERIES.map(function (s) { return '<td class="num">' + shown(pct(r[s[1]])) + "</td>"; }).join("") + "</tr>";
    });
    trend.innerHTML = html + "</tbody></table>";
  }
  var asTable = false;
  var toggle = document.querySelector('[data-toggle="trend"]');
  toggle.addEventListener("click", function () {
    asTable = !asTable; toggle.textContent = asTable ? "Show as a chart" : "Show as a table";
    if (asTable) trendTable(); else drawTrend();
  });
  if (kindRuns.length < 2) toggle.hidden = true;
  drawTrend();
  var resizing = null;
  window.addEventListener("resize", function () {
    clearTimeout(resizing);
    resizing = setTimeout(function () { if (!asTable) drawTrend(); drawSpread(); }, 150);
  });

  // Compare: the current run against any earlier one, by metric and by file.
  var select = document.getElementById("compare-with");
  var compare = document.getElementById("compare");
  var earlier = runs.slice(0, -1);
  if (!earlier.length) {
    select.parentNode.hidden = true;
    compare.innerHTML = '<div class="empty">Run with --coverage again to compare runs.</div>';
  } else {
    var preferred = -1;
    earlier.forEach(function (r, i) {
      var option = document.createElement("option");
      option.value = i;
      option.textContent = date(r.at) + " · " + r.kind + " · lines " + shown(pct(r.l));
      select.insertBefore(option, select.firstChild);
      if (r.kind === DATA.kind) preferred = i;
    });
    select.value = preferred >= 0 ? preferred : earlier.length - 1;
    var drawCompare = function () {
      var then = earlier[parseInt(select.value, 10)];
      var html = '<table class="list compare"><thead><tr><th></th><th class="num">Then</th><th class="num">Now</th><th class="num">Change</th></tr></thead><tbody>';
      SERIES.forEach(function (s) {
        var a = pct(then[s[1]]), b = pct(now[s[1]]);
        html += "<tr><td>" + s[0] + '</td><td class="num">' + shown(a) + '</td><td class="num">' + shown(b) + '</td><td class="num">' + delta(a, b) + "</td></tr>";
      });
      html += "</tbody></table>";
      var down = [], up = [], added = [], removed = [];
      Object.keys(now.files).forEach(function (file) {
        var b = pct(now.files[file]), old = then.files[file];
        if (!old) { added.push([file, b]); return; }
        var a = pct(old);
        if (a !== null && b !== null && Math.abs(b - a) >= 0.05) (b < a ? down : up).push([file, b, a]);
      });
      Object.keys(then.files).forEach(function (file) { if (!now.files[file]) removed.push([file, pct(then.files[file])]); });
      down.sort(function (p, q) { return (p[1] - p[2]) - (q[1] - q[2]); });
      up.sort(function (p, q) { return (q[1] - q[2]) - (p[1] - p[2]); });
      function list(title, items, moved) {
        if (!items.length) return "";
        var out = "<h3>" + title + ' <span class="muted">(' + items.length + ')</span></h3><table class="list"><tbody>';
        items.slice(0, 50).forEach(function (item) {
          var href = DATA.hrefs[item[0]];
          out += "<tr><td>" + (href ? '<a href="' + href + '">' + esc(item[0]) + "</a>" : esc(item[0])) + '</td><td class="num">' +
            (moved ? shown(item[2]) + " → " + shown(item[1]) + " " + delta(item[2], item[1]) : shown(item[1])) + "</td></tr>";
        });
        return out + "</tbody></table>" + (items.length > 50 ? '<p class="muted">… and ' + (items.length - 50) + " more</p>" : "");
      }
      html += list("Coverage went down", down, true) + list("Coverage went up", up, true) + list("New files", added) + list("Files no longer measured", removed);
      if (!down.length && !up.length && !added.length && !removed.length) html += '<p class="muted">No file changed its line coverage.</p>';
      compare.innerHTML = html;
    };
    select.addEventListener("change", drawCompare);
    drawCompare();
  }
  function delta(a, b) {
    if (a === null || b === null) return "";
    var d = b - a;
    if (Math.abs(d) < 0.05) return '<span class="delta muted">no change</span>';
    return '<span class="delta ' + (d > 0 ? "up" : "down") + '">' + (d > 0 ? "▲ " : "▼ ") + Math.abs(d).toFixed(1) + " pts</span>";
  }

  // The spread: how many files fall in each tenth of line coverage, with each bar's files on hover.
  var spread = document.getElementById("spread");
  var bins = [], names = [];
  for (var b = 0; b < 10; b++) { bins.push(0); names.push([]); }
  Object.keys(now.files).forEach(function (file) {
    var v = pct(now.files[file]); if (v === null) return;
    var i = Math.min(9, Math.floor(v / 10)); bins[i]++; names[i].push(file);
  });
  var max = Math.max.apply(null, bins.concat([1]));
  if (max % 2) max++;
  function drawSpread() {
  spread.innerHTML = "";
  var W = Math.max(280, Math.floor(spread.clientWidth) || 420), H = 220, L = 32, T = 10, B = 34, gap = 2, bw = (W - L) / 10;
  var svg = el("svg", { viewBox: "0 0 " + W + " " + H, class: "chart", role: "img", "aria-label": "Files by line coverage, in tenths" }, spread);
  [0, max / 2, max].forEach(function (v) {
    var yy = T + (H - T - B) * (1 - v / max);
    el("line", { x1: L, x2: W, y1: yy, y2: yy, class: "grid" }, svg);
    el("text", { x: L - 6, y: yy + 4, "text-anchor": "end" }, svg).textContent = v;
  });
  bins.forEach(function (count, i) {
    // Bars stay thin however wide the chart is; the band around them is air.
    var w = Math.min(bw - gap, 32), h = (H - T - B) * count / max, x0 = L + i * bw + (bw - w) / 2, top = H - B - h;
    if (count) {
      var r = Math.min(4, h, w / 2);
      el("path", { class: "bar", d: "M" + x0 + " " + (H - B) + "V" + (top + r) + "Q" + x0 + " " + top + " " + (x0 + r) + " " + top + "H" + (x0 + w - r) + "Q" + (x0 + w) + " " + top + " " + (x0 + w) + " " + (top + r) + "V" + (H - B) + "Z" }, svg);
    }
    var label = i * 10 + (i === 9 ? "–100%" : "–" + (i * 10 + 9) + "%");
    var hit = el("rect", { x: L + i * bw, y: T, width: bw, height: H - T - B, class: "hit", tabindex: "0", "aria-label": label + ": " + count + " files" }, svg);
    var text = label + ": " + count + " file" + (count === 1 ? "" : "s") + (count ? "\n" + names[i].slice(0, 8).join("\n") + (count > 8 ? "\n…" : "") : "");
    hit.setAttribute("data-tip", text);
    if (i % 2 === 0 || i === 9) el("text", { x: L + i * bw + bw / 2, y: H - B + 16, "text-anchor": "middle" }, svg).textContent = i * 10 + "%";
  });
  }
  drawSpread();
})();
]==]
