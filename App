(() => {
  const canvas = document.getElementById("globe");
  const ctx = canvas.getContext("2d");
  const toggleBtn = document.getElementById("toggle");
  const settingsBtn = document.getElementById("settingsBtn");
  const closePanel = document.getElementById("closePanel");
  const resetZoomBtn = document.getElementById("resetZoom");
  const panel = document.getElementById("panel");
  const info = document.getElementById("info");
  const status = document.getElementById("status");
  const search = document.getElementById("search");
  const mapwrap = document.getElementById("mapwrap");

  const DEG = Math.PI / 180;
  const N = 3200;
  const GOLDEN = Math.PI * (3 - Math.sqrt(5));
  const CODE_SEA = ["0", "0", "1"];

  function llToSphere(lon, lat) {
    const la = lat * DEG;
    const lo = lon * DEG;
    const y = Math.sin(la);
    const r = Math.cos(la);
    return { x: r * Math.sin(lo), y, z: r * Math.cos(lo) };
  }

  // ----- Local TopoJSON decoder (zero external libraries) -----
  function decodeArc(topology, index) {
    const rev = index < 0;
    const arc = topology.arcs[rev ? ~index : index];
    const tf = topology.transform;
    const pts = [];
    let x = 0, y = 0;
    for (let k = 0; k < arc.length; k++) {
      x += arc[k][0];
      y += arc[k][1];
      const lon = tf ? x * tf.scale[0] + tf.translate[0] : x;
      const lat = tf ? y * tf.scale[1] + tf.translate[1] : y;
      pts.push([lon, lat]);
    }
    return rev ? pts.reverse() : pts;
  }

  function decodeRing(topology, arcIndexes) {
    const ring = [];
    for (let i = 0; i < arcIndexes.length; i++) {
      const pts = decodeArc(topology, arcIndexes[i]);
      const start = i === 0 ? 0 : 1;
      for (let j = start; j < pts.length; j++) ring.push(pts[j]);
    }
    return ring;
  }

  function topoToFeatures(topology, obj) {
    const geoms = obj.type === "GeometryCollection" ? obj.geometries : [obj];
    return geoms.map(g => {
      let rings = [];
      if (g.type === "Polygon") {
        rings = g.arcs.map(a => decodeRing(topology, a));
      } else if (g.type === "MultiPolygon") {
        for (const poly of g.arcs) {
          for (const a of poly) rings.push(decodeRing(topology, a));
        }
      }
      return {
        name: g.properties?.name || "Unknown",
        rings,
        sphereRings: rings.map(r => r.map(([lon, lat]) => llToSphere(lon, lat))),
        centroid: computeCentroid(rings)
      };
    });
  }

  function ringArea(ring) {
    let area = 0;
    for (let i = 0, n = ring.length; i < n; i++) {
      const [x1, y1] = ring[i];
      const [x2, y2] = ring[(i + 1) % n];
      area += x1 * y2 - x2 * y1;
    }
    return Math.abs(area) * 0.5;
  }

  function computeCentroid(rings) {
    if (!rings.length) return [0, 0];
    let bestRing = rings[0];
    let bestArea = -1;
    for (const r of rings) {
      const a = ringArea(r);
      if (a > bestArea) {
        bestArea = a;
        bestRing = r;
      }
    }
    let sx = 0, sy = 0;
    for (const [lon, lat] of bestRing) {
      sx += lon;
      sy += lat;
    }
    return [sx / bestRing.length, sy / bestRing.length];
  }

  function pointInRing(lon, lat, ring) {
    let inside = false;
    for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      const xi = ring[i][0], yi = ring[i][1];
      const xj = ring[j][0], yj = ring[j][1];
      const intersect = ((yi > lat) !== (yj > lat)) &&
        (lon < ((xj - xi) * (lat - yi)) / ((yj - yi) || 1e-12) + xi);
      if (intersect) inside = !inside;
    }
    return inside;
  }

  function pointInFeature(lon, lat, feat) {
    let inside = false;
    for (const r of feat.rings) {
      if (pointInRing(lon, lat, r)) inside = !inside;
    }
    return inside;
  }

  // ----- Sphere sample points -----
  const points = [];
  for (let i = 0; i < N; i++) {
    const y = 1 - (2 * (i + 0.5)) / N;
    const r = Math.sqrt(1 - y * y);
    const theta = GOLDEN * i;
    const x = Math.cos(theta) * r;
    const z = Math.sin(theta) * r;
    const lat = Math.asin(y) / DEG;
    const lon = Math.atan2(x, z) / DEG;
    const angle = (Math.sin(i * 12.9898) * 43758.5453) % (Math.PI * 2);
    const speed = 0.55 + ((i * 73) % 100) / 100;
    points.push({
      x, y, z, lat, lon,
      land: false,
      ch: CODE_SEA[Math.floor(Math.random() * CODE_SEA.length)],
      country: null,
      sandVx: Math.cos(angle) * speed - 0.55,
      sandVy: Math.sin(angle) * speed + 0.25,
      sandDelay: ((x + 1) * 0.5) * 0.35 + ((1 - y) * 0.5) * 0.15
    });
  }

  // ----- Load country data -----
  let features = [];
  let landRings = [];
  const world = window.EMBEDDED_WORLD_ATLAS;

  if (world && world.objects && world.objects.countries) {
    features = topoToFeatures(world, world.objects.countries);
    features.sort((a, b) => a.name.localeCompare(b.name));

    if (world.objects.land) {
      const landFeats = topoToFeatures(world, world.objects.land);
      for (const lf of landFeats) {
        landRings.push(...lf.sphereRings);
      }
    }

    for (const p of points) {
      for (let i = 0; i < features.length; i++) {
        if (pointInFeature(p.lon, p.lat, features[i])) {
          p.land = true;
          p.country = i;
          break;
        }
      }
    }
    status.textContent = `تم تحميل ${features.length} دولة بحدود واضحة`;
  } else {
    status.textContent = "تعذر تحميل بيانات الخريطة.";
  }

  // ----- State -----
  let w = 0, h = 0, dpr = 1, cx = 0, cy = 0, R = 0;
  let rot = -0.65, tilt = 0.42;
  let rotTarget = null, tiltTarget = null;
  let autoSpeed = 0.0025;
  let running = true;
  let dragging = false;
  let lastX = 0, lastY = 0;
  let selected = null;
  let downX = 0, downY = 0;

  function resize() {
    dpr = window.devicePixelRatio || 1;
    w = window.innerWidth;
    h = window.innerHeight;
    canvas.width = w * dpr;
    canvas.height = h * dpr;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    cx = w / 2;
    cy = h / 2;
    R = Math.min(w, h) * 0.38;
  }

  function project(p) {
    const c = Math.cos(rot), s = Math.sin(rot);
    const x1 = p.x * c + p.z * s;
    const z1 = -p.x * s + p.z * c;
    const ct = Math.cos(tilt), st = Math.sin(tilt);
    const y2 = p.y * ct - z1 * st;
    const z2 = p.y * st + z1 * ct;
    return { sx: cx + x1 * R, sy: cy - y2 * R, z: z2 };
  }

  function getSandCycle() {
    // 4.5s cycle: steady -> sand dissolve -> reassemble
    const t = (performance.now() % 4500) / 4500;
    let dissolve = 0;
    if (t >= 0.20 && t < 0.52) {
      const p = (t - 0.20) / 0.32;
      dissolve = p * p * (3 - 2 * p);
    } else if (t >= 0.52 && t < 0.84) {
      const p = (t - 0.52) / 0.32;
      dissolve = 1 - p * p * (3 - 2 * p);
    }
    return dissolve;
  }

  function drawBackground(dissolve) {
    ctx.save();
    ctx.globalAlpha = Math.max(0.18, 1 - dissolve * 0.82);

    const glow = ctx.createRadialGradient(cx, cy, R * 0.85, cx, cy, R * 1.38);
    glow.addColorStop(0, "rgba(56, 189, 248, 0.14)");
    glow.addColorStop(1, "rgba(56, 189, 248, 0)");
    ctx.fillStyle = glow;
    ctx.beginPath();
    ctx.arc(cx, cy, R * 1.38, 0, Math.PI * 2);
    ctx.fill();

    // Dark-blue ocean base to distinguish water from land
    const ocean = ctx.createRadialGradient(cx - R * 0.25, cy - R * 0.25, R * 0.1, cx, cy, R);
    ocean.addColorStop(0, "rgba(10, 46, 72, 0.95)");
    ocean.addColorStop(0.7, "rgba(5, 25, 42, 0.96)");
    ocean.addColorStop(1, "rgba(2, 12, 22, 0.98)");
    ctx.fillStyle = ocean;
    ctx.beginPath();
    ctx.arc(cx, cy, R, 0, Math.PI * 2);
    ctx.fill();
    ctx.restore();
  }

  function strokeRings(rings) {
    ctx.beginPath();
    for (const ring of rings) {
      let drawing = false;
      for (let j = 0; j < ring.length; j++) {
        const s = project(ring[j]);
        if (s.z > 0) {
          if (!drawing) {
            ctx.moveTo(s.sx, s.sy);
            drawing = true;
          } else {
            ctx.lineTo(s.sx, s.sy);
          }
        } else {
          drawing = false;
        }
      }
    }
    ctx.stroke();
  }

  function drawCountryMaps(dissolve) {
    if (!features.length) return;
    const mapAlpha = Math.max(0, 1 - dissolve * 1.15);
    if (mapAlpha <= 0.01) return;
    ctx.save();
    ctx.globalAlpha = mapAlpha;
    ctx.beginPath();
    ctx.arc(cx, cy, R, 0, Math.PI * 2);
    ctx.clip();

    // Country borders with no interior fill
    ctx.strokeStyle = "rgba(80, 240, 145, 0.78)";
    ctx.lineWidth = 0.95;
    ctx.beginPath();
    for (let i = 0; i < features.length; i++) {
      if (i === selected) continue;
      for (const ring of features[i].sphereRings) {
        let drawing = false;
        for (let j = 0; j < ring.length; j++) {
          const s = project(ring[j]);
          if (s.z > 0) {
            if (!drawing) {
              ctx.moveTo(s.sx, s.sy);
              drawing = true;
            } else {
              ctx.lineTo(s.sx, s.sy);
            }
          } else {
            drawing = false;
          }
        }
      }
    }
    ctx.stroke();

    // Sharper continental coastlines
    if (landRings.length) {
      ctx.strokeStyle = "rgba(155, 255, 200, 0.95)";
      ctx.lineWidth = 1.25;
      strokeRings(landRings);
    }

    // Highlight selected country border without fill
    if (selected !== null && features[selected]) {
      ctx.strokeStyle = "#ffffff";
      ctx.lineWidth = 2.1;
      strokeRings(features[selected].sphereRings);
    }

    ctx.restore();
  }

  function drawGlyphs(dissolve) {
    ctx.textAlign = "center";
    ctx.textBaseline = "middle";
    let lastFontSize = -1;

    for (const p of points) {
      const s = project(p);
      if (s.z <= 0) continue;
      const depth = (s.z + 1) / 2;

      // Wave-staggered sand-dispersion fade
      const localD = Math.max(0, Math.min(1, (dissolve * 1.35) - p.sandDelay));
      const spread = localD * localD * R * 0.48;
      const px = s.sx + p.sandVx * spread;
      const py = s.sy + p.sandVy * spread;
      const fade = Math.max(0, 1 - localD * 1.05);

      if (p.land) {
        // No green dots at rest; only appear as drifting sand grains during dissolve/return
        if (localD > 0.04 && fade > 0.02) {
          const grainAlpha = Math.sin(localD * Math.PI) * (0.45 + depth * 0.45);
          ctx.fillStyle = `rgba(180, 255, 210, ${grainAlpha})`;
          ctx.fillRect(px, py, 1.5, 1.5);
        }
      } else {
        const a = (0.28 + depth * 0.40) * fade;
        if (a <= 0.01) continue;
        if (localD > 0.25) {
          ctx.fillStyle = `rgba(125, 211, 252, ${a})`;
          ctx.fillRect(px, py, 1.5, 1.5);
        } else {
          const fontSize = Math.round((6 + depth * 2) * 2) / 2;
          if (fontSize !== lastFontSize) {
            ctx.font = `${fontSize}px "Courier New", monospace`;
            lastFontSize = fontSize;
          }
          ctx.fillStyle = `rgba(56, 189, 248, ${a})`;
          ctx.fillText(p.ch, px, py);
        }
      }
    }
  }

  function drawRim(dissolve) {
    ctx.strokeStyle = `rgba(56, 189, 248, ${(0.35 * Math.max(0.1, 1 - dissolve)).toFixed(3)})`;
    ctx.lineWidth = 1.2;
    ctx.beginPath();
    ctx.arc(cx, cy, R + 6, 0, Math.PI * 2);
    ctx.stroke();
  }

  function shortest(a, b) {
    const d = b - a;
    return Math.atan2(Math.sin(d), Math.cos(d));
  }

  function frame() {
    const dissolve = getSandCycle();
    ctx.clearRect(0, 0, w, h);
    drawBackground(dissolve);
    drawGlyphs(dissolve);
    drawCountryMaps(dissolve);
    drawRim(dissolve);

    if (rotTarget !== null && tiltTarget !== null) {
      const dRot = shortest(rot, rotTarget);
      const dTilt = tiltTarget - tilt;
      rot += dRot * 0.08;
      tilt += dTilt * 0.08;
      if (Math.abs(dRot) < 0.002 && Math.abs(dTilt) < 0.002) {
        rot = rotTarget;
        tilt = tiltTarget;
        rotTarget = null;
        tiltTarget = null;
      }
    } else if (running && !dragging) {
      rot += autoSpeed;
    }
    drawMiniMap();
    requestAnimationFrame(frame);
  }

  function focusOn(index) {
    const f = features[index];
    if (!f) return;
    const [lon, lat] = f.centroid;
    rotTarget = -lon * DEG;
    tiltTarget = Math.max(-1.3, Math.min(1.3, lat * DEG));
    selected = index;

    info.textContent = "";
    const titleEl = document.createElement("b");
    titleEl.textContent = f.name;
    const brEl = document.createElement("br");
    const coordsText = document.createTextNode(`الإحداثيات التقريبية: ${lat.toFixed(1)}°، ${lon.toFixed(1)}°`);
    info.append(titleEl, brEl, coordsText);

    highlightMap();
  }

  // ----- Globe interaction -----
  canvas.addEventListener("pointerdown", e => {
    dragging = true;
    rotTarget = null;
    tiltTarget = null;
    lastX = downX = e.clientX;
    lastY = downY = e.clientY;
    canvas.classList.add("dragging");
    canvas.setPointerCapture(e.pointerId);
  });

  canvas.addEventListener("pointermove", e => {
    if (!dragging) return;
    rot += (e.clientX - lastX) * 0.005;
    tilt = Math.max(-1.3, Math.min(1.3, tilt + (e.clientY - lastY) * 0.004));
    lastX = e.clientX;
    lastY = e.clientY;
  });

  canvas.addEventListener("pointerup", e => {
    dragging = false;
    canvas.classList.remove("dragging");
    if (Math.hypot(e.clientX - downX, e.clientY - downY) < 5) {
      pickCountry(e.clientX, e.clientY);
    }
  });

  canvas.addEventListener("pointercancel", () => {
    dragging = false;
    canvas.classList.remove("dragging");
  });

  function pickCountry(mx, my) {
    const x1 = (mx - cx) / R;
    const y2 = (cy - my) / R;
    const r2 = x1 * x1 + y2 * y2;
    if (r2 <= 1 && features.length) {
      const z2 = Math.sqrt(1 - r2);
      const ct = Math.cos(tilt), st = Math.sin(tilt);
      const y1 = y2 * ct + z2 * st;
      const z1 = -y2 * st + z2 * ct;
      const c = Math.cos(rot), s = Math.sin(rot);
      const x = x1 * c - z1 * s;
      const z = x1 * s + z1 * c;
      const lat = Math.asin(Math.max(-1, Math.min(1, y1))) / DEG;
      const lon = Math.atan2(x, z) / DEG;
      for (let i = 0; i < features.length; i++) {
        if (pointInFeature(lon, lat, features[i])) {
          focusOn(i);
          return;
        }
      }
    }
  }

  // ----- Controls -----
  toggleBtn.addEventListener("click", () => {
    running = !running;
    toggleBtn.textContent = running ? "Pause" : "Play";
  });

  settingsBtn.addEventListener("click", () => {
    const isOpen = panel.classList.toggle("open");
    settingsBtn.setAttribute("aria-expanded", String(isOpen));
    if (isOpen) resizeMiniMap();
  });

  closePanel.addEventListener("click", () => {
    panel.classList.remove("open");
    settingsBtn.setAttribute("aria-expanded", "false");
  });

  // ----- 3D Settings Globe Map (zero external libraries) -----
  let miniCanvas = null, miniCtx = null;
  let miniW = 0, miniH = 0, miniCx = 0, miniCy = 0, miniR = 0;
  let miniRot = -0.65, miniTilt = 0.42, miniZoom = 1;
  let miniRotTarget = null, miniTiltTarget = null;
  let miniDragging = false, miniMoved = false, miniLastX = 0, miniLastY = 0, miniDownX = 0, miniDownY = 0;
  let hoveredMini = null;

  function resizeMiniMap() {
    if (!miniCanvas) return;
    const dprMini = window.devicePixelRatio || 1;
    miniW = mapwrap.clientWidth || 500;
    miniH = mapwrap.clientHeight || 300;
    miniCanvas.width = miniW * dprMini;
    miniCanvas.height = miniH * dprMini;
    miniCtx.setTransform(dprMini, 0, 0, dprMini, 0, 0);
    miniCx = miniW / 2;
    miniCy = miniH / 2;
    miniR = Math.min(miniW, miniH) * 0.43 * miniZoom;
  }

  function projectMini(p) {
    const c = Math.cos(miniRot), s = Math.sin(miniRot);
    const x1 = p.x * c + p.z * s;
    const z1 = -p.x * s + p.z * c;
    const ct = Math.cos(miniTilt), st = Math.sin(miniTilt);
    const y2 = p.y * ct - z1 * st;
    const z2 = p.y * st + z1 * ct;
    return { sx: miniCx + x1 * miniR, sy: miniCy - y2 * miniR, z: z2 };
  }

  function strokeMiniRings(rings) {
    miniCtx.beginPath();
    for (const ring of rings) {
      let drawing = false;
      for (let j = 0; j < ring.length; j++) {
        const s = projectMini(ring[j]);
        if (s.z > 0) {
          if (!drawing) {
            miniCtx.moveTo(s.sx, s.sy);
            drawing = true;
          } else {
            miniCtx.lineTo(s.sx, s.sy);
          }
        } else {
          drawing = false;
        }
      }
    }
    miniCtx.stroke();
  }

  function drawMiniGraticule() {
    miniCtx.strokeStyle = "rgba(56, 189, 248, 0.14)";
    miniCtx.lineWidth = 0.7;
    const rings = [];
    for (let lat = -60; lat <= 60; lat += 30) {
      const r = [];
      for (let lon = -180; lon <= 180; lon += 6) r.push(llToSphere(lon, lat));
      rings.push(r);
    }
    for (let lon = -180; lon < 180; lon += 30) {
      const r = [];
      for (let lat = -84; lat <= 84; lat += 6) r.push(llToSphere(lon, lat));
      rings.push(r);
    }
    strokeMiniRings(rings);
  }

  function drawMiniMap() {
    if (!miniCtx) return;
    miniCtx.clearRect(0, 0, miniW, miniH);

    const glow = miniCtx.createRadialGradient(miniCx, miniCy, miniR * 0.85, miniCx, miniCy, miniR * 1.25);
    glow.addColorStop(0, "rgba(56, 189, 248, 0.14)");
    glow.addColorStop(1, "rgba(56, 189, 248, 0)");
    miniCtx.fillStyle = glow;
    miniCtx.beginPath();
    miniCtx.arc(miniCx, miniCy, miniR * 1.25, 0, Math.PI * 2);
    miniCtx.fill();

    const ocean = miniCtx.createRadialGradient(miniCx - miniR * 0.25, miniCy - miniR * 0.25, miniR * 0.1, miniCx, miniCy, miniR);
    ocean.addColorStop(0, "rgba(10, 46, 72, 0.96)");
    ocean.addColorStop(0.75, "rgba(5, 25, 42, 0.98)");
    ocean.addColorStop(1, "rgba(2, 12, 22, 1)");
    miniCtx.fillStyle = ocean;
    miniCtx.beginPath();
    miniCtx.arc(miniCx, miniCy, miniR, 0, Math.PI * 2);
    miniCtx.fill();

    miniCtx.save();
    miniCtx.beginPath();
    miniCtx.arc(miniCx, miniCy, miniR, 0, Math.PI * 2);
    miniCtx.clip();

    drawMiniGraticule();

    // Country borders with no solid interior fill
    miniCtx.strokeStyle = "rgba(77, 255, 150, 0.82)";
    miniCtx.lineWidth = 0.85;
    miniCtx.beginPath();
    for (let i = 0; i < features.length; i++) {
      if (i === selected || i === hoveredMini) continue;
      for (const ring of features[i].sphereRings) {
        let drawing = false;
        for (let j = 0; j < ring.length; j++) {
          const s = projectMini(ring[j]);
          if (s.z > 0) {
            if (!drawing) {
              miniCtx.moveTo(s.sx, s.sy);
              drawing = true;
            } else {
              miniCtx.lineTo(s.sx, s.sy);
            }
          } else {
            drawing = false;
          }
        }
      }
    }
    miniCtx.stroke();

    if (landRings.length) {
      miniCtx.strokeStyle = "rgba(155, 255, 200, 0.95)";
      miniCtx.lineWidth = 1.1;
      strokeMiniRings(landRings);
    }

    if (hoveredMini !== null && hoveredMini !== selected && features[hoveredMini]) {
      miniCtx.strokeStyle = "#d7ffe6";
      miniCtx.lineWidth = 1.5;
      strokeMiniRings(features[hoveredMini].sphereRings);
    }

    if (selected !== null && features[selected]) {
      miniCtx.strokeStyle = "#ffffff";
      miniCtx.lineWidth = 2.0;
      strokeMiniRings(features[selected].sphereRings);
    }

    miniCtx.restore();

    miniCtx.strokeStyle = "rgba(56, 189, 248, 0.35)";
    miniCtx.lineWidth = 1.1;
    miniCtx.beginPath();
    miniCtx.arc(miniCx, miniCy, miniR + 2, 0, Math.PI * 2);
    miniCtx.stroke();

    if (miniRotTarget !== null && miniTiltTarget !== null) {
      const dRot = shortest(miniRot, miniRotTarget);
      const dTilt = miniTiltTarget - miniTilt;
      miniRot += dRot * 0.1;
      miniTilt += dTilt * 0.1;
      if (Math.abs(dRot) < 0.002 && Math.abs(dTilt) < 0.002) {
        miniRot = miniRotTarget;
        miniTilt = miniTiltTarget;
        miniRotTarget = null;
        miniTiltTarget = null;
      }
    }
  }

  function pickMiniCountry(mx, my) {
    const x1 = (mx - miniCx) / miniR;
    const y2 = (miniCy - my) / miniR;
    const r2 = x1 * x1 + y2 * y2;
    if (r2 <= 1 && features.length) {
      const z2 = Math.sqrt(1 - r2);
      const ct = Math.cos(miniTilt), st = Math.sin(miniTilt);
      const y1 = y2 * ct + z2 * st;
      const z1 = -y2 * st + z2 * ct;
      const c = Math.cos(miniRot), s = Math.sin(miniRot);
      const x = x1 * c - z1 * s;
      const z = x1 * s + z1 * c;
      const lat = Math.asin(Math.max(-1, Math.min(1, y1))) / DEG;
      const lon = Math.atan2(x, z) / DEG;
      for (let i = 0; i < features.length; i++) {
        if (pointInFeature(lon, lat, features[i])) return i;
      }
    }
    return null;
  }

  function buildMap() {
    miniCanvas = document.createElement("canvas");
    miniCanvas.setAttribute("aria-label", "خريطة العالم ثلاثية الأبعاد");
    miniCtx = miniCanvas.getContext("2d");
    mapwrap.appendChild(miniCanvas);
    resizeMiniMap();

    miniCanvas.addEventListener("wheel", e => {
      e.preventDefault();
      const factor = e.deltaY < 0 ? 1.15 : 0.87;
      miniZoom = Math.max(1, Math.min(5, miniZoom * factor));
      miniR = Math.min(miniW, miniH) * 0.43 * miniZoom;
    }, { passive: false });

    miniCanvas.addEventListener("pointerdown", e => {
      miniDragging = true;
      miniMoved = false;
      miniRotTarget = null;
      miniTiltTarget = null;
      miniLastX = miniDownX = e.clientX;
      miniLastY = miniDownY = e.clientY;
      miniCanvas.classList.add("dragging");
      miniCanvas.setPointerCapture(e.pointerId);
    });

    miniCanvas.addEventListener("pointermove", e => {
      const rect = miniCanvas.getBoundingClientRect();
      const mx = e.clientX - rect.left;
      const my = e.clientY - rect.top;
      if (miniDragging) {
        if (Math.hypot(e.clientX - miniDownX, e.clientY - miniDownY) > 3) miniMoved = true;
        miniRot += (e.clientX - miniLastX) * 0.006 / Math.sqrt(miniZoom);
        miniTilt = Math.max(-1.3, Math.min(1.3, miniTilt + (e.clientY - miniLastY) * 0.005 / Math.sqrt(miniZoom)));
        miniLastX = e.clientX;
        miniLastY = e.clientY;
      } else {
        const hit = pickMiniCountry(mx, my);
        hoveredMini = hit;
        miniCanvas.title = hit !== null && features[hit] ? features[hit].name : "";
      }
    });

    miniCanvas.addEventListener("pointerup", e => {
      miniDragging = false;
      miniCanvas.classList.remove("dragging");
      if (!miniMoved) {
        const rect = miniCanvas.getBoundingClientRect();
        const hit = pickMiniCountry(e.clientX - rect.left, e.clientY - rect.top);
        if (hit !== null) focusOn(hit);
      }
    });

    miniCanvas.addEventListener("pointercancel", () => {
      miniDragging = false;
      miniCanvas.classList.remove("dragging");
    });

    miniCanvas.addEventListener("pointerleave", () => {
      hoveredMini = null;
    });
  }

  resetZoomBtn.addEventListener("click", () => {
    miniZoom = 1;
    miniR = Math.min(miniW, miniH) * 0.43;
  });

  function highlightMap() {
    if (selected !== null && features[selected]) {
      const [lon, lat] = features[selected].centroid;
      miniRotTarget = -lon * DEG;
      miniTiltTarget = Math.max(-1.3, Math.min(1.3, lat * DEG));
    }
  }

  search.addEventListener("input", () => {
    const q = search.value.trim().toLowerCase();
    if (!q) return;
    const idx = features.findIndex(f => f.name.toLowerCase().includes(q));
    if (idx !== -1) focusOn(idx);
  });

  window.addEventListener("resize", () => {
    resize();
    resizeMiniMap();
  });

  if (features.length) buildMap();
  resize();
  requestAnimationFrame(frame);
})();
