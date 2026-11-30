// The live island in the hero: plays through what the real widget shows, and the
// "Try it" buttons jump to a state (which stops the automatic tour).
(function () {
  const island = document.getElementById("island");
  const buttons = document.querySelectorAll(".try button");
  const reduceMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  const clock = () => new Date().toLocaleTimeString([], { hour: "numeric", minute: "2-digit" });

  // Each face: its size, corner radius and content. `start` runs when it appears.
  const faces = {
    idle: {
      size: [250, 30, 15],
      html: () => `<div class="row f-idle"><span class="bold js-clock">${clock()}</span>
        <span class="prayer green">🕌 Maghrib in 12m</span>
        <span class="battery dim">78% <i></i></span></div>`,
    },
    toast: {
      size: [400, 78, 28],
      html: () => `<div class="row f-toast"><div class="badge app">M</div>
        <div class="toast-text"><span class="cap dim">Messages</span>
        <span class="title">Sara</span><span class="body">Are we still on for dinner tonight?</span></div></div>`,
    },
    music: {
      size: [320, 32, 16],
      html: () => `<div class="row f-music"><span class="art"></span>
        <span class="marquee"><span><b>Midnight Static</b> <span class="dim">· The Low Hum, live at the harbour</span></span></span>
        <span class="bars"><b></b><b></b><b></b><b></b></span></div>`,
    },
    expanded: {
      size: [440, 256, 32],
      html: () => `<div class="f-expanded">
        <div class="exp-top"><span class="art"></span>
          <div class="meta"><div>Midnight Static</div><div>The Low Hum</div></div>
          <span class="bars"><b></b><b></b><b></b><b></b></span></div>
        <div class="lyric js-lyric">♪</div>
        <div class="progress"><span>1:24</span><span class="track"><i></i></span><span>-2:13</span></div>
        <div class="controls">
          <span aria-hidden="true"><svg viewBox="0 0 24 24"><path d="M6 5h2v14H6zM20 5v14L9.5 12z"/></svg></span>
          <span class="play" aria-hidden="true"><svg viewBox="0 0 24 24"><path d="M7 5h3.5v14H7zM13.5 5H17v14h-3.5z"/></svg></span>
          <span aria-hidden="true"><svg viewBox="0 0 24 24"><path d="M16 5h2v14h-2zM4 5v14l10.5-7z"/></svg></span></div>
        <div class="exp-bottom"><span class="battery">78% <i></i></span>
          <span class="chips"><span>1 min</span><span>5 min</span><span>15 min</span><span>25 min</span></span></div>
      </div>`,
      start(face) {
        const lines = ["The city hums below the wire", "and every light's a little choir",
                       "we drive until the static fades", "and morning finds the motorways"];
        let i = 0;
        const el = face.querySelector(".js-lyric");
        const show = () => { el.textContent = lines[i++ % lines.length]; };
        show();
        return setInterval(show, 1600);
      },
    },
    prayer: {
      size: [400, 78, 28],
      html: () => `<div class="row f-toast"><div class="badge round">🕌</div>
        <div class="toast-text"><span class="cap green">Prayer</span>
        <span class="title">Maghrib in 10 minutes</span><span class="body">At 4:55 PM</span></div></div>`,
    },
    job: {
      size: [300, 32, 16],
      html: () => `<div class="row f-job"><span class="folder"></span>
        <span class="name">Copying holiday-photos.zip</span>
        <span class="pct js-pct">0%</span><span class="ring js-ring"></span></div>`,
      start(face) {
        let p = 0;
        const pct = face.querySelector(".js-pct");
        const ring = face.querySelector(".js-ring");
        return setInterval(() => {
          p = Math.min(100, p + 4);
          pct.textContent = p + "%";
          ring.style.setProperty("--p", p);
        }, 90);
      },
    },
    osd: {
      size: [300, 38, 19],
      html: () => `<div class="row f-osd"><span aria-hidden="true">🔊</span>
        <span class="level js-level"><i></i></span><span class="js-vol">60</span></div>`,
      start(face) {
        let v = 40, step = 4;
        const bar = face.querySelector(".js-level");
        const num = face.querySelector(".js-vol");
        return setInterval(() => {
          v += step;
          if (v >= 80 || v <= 30) step = -step;
          bar.style.setProperty("--v", v + "%");
          num.textContent = v;
        }, 120);
      },
    },
    reminder: {
      size: [400, 78, 28],
      html: () => `<div class="row f-toast"><div class="badge round">💧</div>
        <div class="toast-text"><span class="cap" style="color:#64d2ff">Hydrate</span>
        <span class="title">Time for a glass of water</span><span class="body">Staying hydrated keeps you focused</span></div></div>`,
    },
    timer: {
      size: [196, 32, 16],
      html: () => `<div class="row f-timer"><span class="ring js-ring" style="--p:100"></span><span class="js-time">5:00</span></div>`,
      start(face) {
        let s = 300;
        const ring = face.querySelector(".js-ring");
        const time = face.querySelector(".js-time");
        return setInterval(() => {
          s = Math.max(0, s - 1);
          time.textContent = Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
          ring.style.setProperty("--p", (s / 300) * 100);
        }, 250);
      },
    },
  };

  let current = null;
  let ticker = null;

  function show(mode) {
    if (mode === current) return;
    const spec = faces[mode];
    const [w, h, r] = spec.size;

    // Build the new face, then fade the old one out underneath it.
    const face = document.createElement("div");
    face.className = "face";
    face.innerHTML = spec.html();
    island.appendChild(face);

    island.style.width = w + "px";
    island.style.height = h + "px";
    island.style.borderRadius = r + "px";
    island.dataset.mode = mode;

    clearInterval(ticker);
    ticker = spec.start ? spec.start(face) : null;

    requestAnimationFrame(() => {
      island.querySelectorAll(".face.on").forEach((old) => {
        old.classList.remove("on");
        setTimeout(() => old.remove(), 400);
      });
      face.classList.add("on");
    });

    buttons.forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.show === mode)));
    current = mode;
  }

  // Keep the idle clock current.
  setInterval(() => {
    const el = island.querySelector(".js-clock");
    if (el) el.textContent = clock();
  }, 10000);

  // The tour: something happens, then the island settles back to idle.
  const tour = ["idle", "toast", "idle", "music", "expanded", "music", "prayer", "idle", "job", "osd", "idle", "reminder", "idle"];
  const hold = { idle: 2400, expanded: 6200, job: 3000, osd: 2200 };
  let step = 0;
  let tourTimer = null;
  function next() {
    show(tour[step % tour.length]);
    tourTimer = setTimeout(next, hold[tour[step % tour.length]] || 3200);
    step++;
  }

  buttons.forEach((b) => b.addEventListener("click", () => {
    clearTimeout(tourTimer);
    show(b.dataset.show);
  }));

  show("idle");
  if (!reduceMotion) {
    tourTimer = setTimeout(() => { step = 1; next(); }, 1800);
  }

  // Copy buttons in the install steps.
  document.querySelectorAll(".copy").forEach((btn) => btn.addEventListener("click", async () => {
    const text = btn.parentElement.querySelector("code").textContent;
    try {
      await navigator.clipboard.writeText(text);
      btn.textContent = "Copied";
    } catch (e) {
      btn.textContent = "Select and copy";
    }
    setTimeout(() => { btn.textContent = "Copy"; }, 1800);
  }));
})();
