(function () {
  const island = document.getElementById("island");
  const reduceMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  const clock = () => new Date().toLocaleTimeString([], { hour: "numeric", minute: "2-digit" });

  const svg = (d) => `<svg viewBox="0 0 24 24" aria-hidden="true"><path d="${d}"/></svg>`;
  const icon = {
    wifi: svg("M12 18.5a1.8 1.8 0 1 0 0 3.6 1.8 1.8 0 0 0 0-3.6zM5.6 13.6l1.6 1.6a6.8 6.8 0 0 1 9.6 0l1.6-1.6a9 9 0 0 0-12.8 0zM2.4 10.4 4 12a11.3 11.3 0 0 1 16 0l1.6-1.6a13.6 13.6 0 0 0-19.2 0z"),
    bt: svg("M11 2v7.6L6.7 5.3 5.3 6.7 10.6 12l-5.3 5.3 1.4 1.4 4.3-4.3V22h1l5.7-5.7-4.3-4.3 4.3-4.3L12 2h-1zm2 4.8 1.9 1.9L13 10.6V6.8zm0 6.6 1.9 1.9L13 17.2v-3.8z"),
    mic: svg("M12 14a3 3 0 0 0 3-3V5a3 3 0 1 0-6 0v6a3 3 0 0 0 3 3zm5-3a5 5 0 0 1-10 0H5a7 7 0 0 0 6 6.9V21h2v-3.1A7 7 0 0 0 19 11h-2z"),
    phone: svg("M6.6 10.8a15.1 15.1 0 0 0 6.6 6.6l2.2-2.2c.3-.3.7-.4 1-.2 1.1.4 2.3.6 3.6.6.6 0 1 .4 1 1V20c0 .6-.4 1-1 1A17 17 0 0 1 3 4c0-.6.4-1 1-1h3.5c.6 0 1 .4 1 1 0 1.3.2 2.5.6 3.6.1.3 0 .7-.2 1l-2.3 2.2z"),
    down: svg("M11 4h2v10.2l3.6-3.6L18 12l-6 6-6-6 1.4-1.4 3.6 3.6V4zM5 19h14v2H5z"),
    bell: svg("M12 22a2.2 2.2 0 0 0 2.2-2.2H9.8A2.2 2.2 0 0 0 12 22zm6.5-6V11a6.5 6.5 0 0 0-5.2-6.4V3.5a1.3 1.3 0 1 0-2.6 0v1.1A6.5 6.5 0 0 0 5.5 11v5L3.5 18v1h17v-1l-2-2z"),
  };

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
        <div class="toast-text"><span class="cap" style="color:var(--water)">Hydrate</span>
        <span class="title">Time for a glass of water</span><span class="body">Staying hydrated keeps you focused</span></div></div>`,
    },
    meeting: {
      size: [400, 78, 28],
      html: () => `<div class="row f-toast"><div class="badge round">📅</div>
        <div class="toast-text"><span class="cap" style="color:#5ac8fa">Meeting in 10 minutes</span>
        <span class="title">Sprint planning</span><span class="body">3:00 PM · Click to join</span></div></div>`,
    },
    focus: {
      size: [210, 32, 16],
      html: () => `<div class="row f-focus"><span class="ring js-ring" style="--p:100"></span>
        <span class="label">Focus</span><span class="js-time">25:00</span></div>`,
      start(face) {
        let s = 1500;
        const ring = face.querySelector(".js-ring");
        const time = face.querySelector(".js-time");
        return setInterval(() => {
          s = Math.max(0, s - 7);
          time.textContent = Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
          ring.style.setProperty("--p", (s / 1500) * 100);
        }, 120);
      },
    },
    call: {
      size: [250, 34, 17],
      html: () => `<div class="row f-call"><span class="phone">${icon.phone}</span>
        <span class="label">Browser call</span><span class="js-time">0:00</span>
        <span class="mute">${icon.mic}</span></div>`,
      start(face) {
        let s = 0;
        const time = face.querySelector(".js-time");
        return setInterval(() => {
          s += 1;
          time.textContent = Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
        }, 1000);
      },
    },
    claude: {
      size: [250, 32, 16],
      html: () => `<div class="row f-claude"><span class="asterisk" aria-hidden="true">✱</span>
        <span class="label">Editing IslandView.qml</span><span class="js-time">2:37</span></div>`,
      start(face) {
        let s = 157;
        const time = face.querySelector(".js-time");
        return setInterval(() => {
          s += 1;
          time.textContent = Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
        }, 1000);
      },
    },
    "claude-approval": {
      size: [360, 96, 24],
      html: () => `<div class="row f-toast f-claude-approval">
        <div class="badge round aster">✱</div>
        <div class="toast-text">
          <span class="cap">Claude in my-app wants to</span>
          <span class="title">Writing README.md</span>
          <div class="toast-buttons">
            <span class="btn-toast allow">Allow</span>
            <span class="btn-toast">Deny</span>
            <span class="btn-toast">In app</span>
          </div>
        </div></div>`,
    },
    speed: {
      size: [170, 32, 16],
      html: () => `<div class="row f-speed"><span class="down">${icon.down}</span><span class="js-speed">2.4 MB/s</span></div>`,
      start(face) {
        const el = face.querySelector(".js-speed");
        return setInterval(() => {
          el.textContent = (2 + Math.random() * 2.5).toFixed(1) + " MB/s";
        }, 700);
      },
    },
    panel: {
      size: [440, 180, 32],
      html: () => `<div class="f-panel">
        <div class="panel-top"><span class="big js-clock">${clock()}</span>
          <span class="dates">Monday, 30 November<br>20 Jumada al-Akhirah 1448</span>
          <span class="weather">☁️ 18°</span></div>
        <div class="toggles"><span class="on">${icon.wifi}</span><span class="on">${icon.bt}</span>
          <span>${icon.mic}</span><span>${icon.bell}</span></div>
        <div class="exp-bottom"><span class="battery">78% <i></i></span>
          <span class="chips"><span class="focus-chip">Focus</span><span>5 min</span><span>15 min</span><span>25 min</span></span></div>
      </div>`,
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
    if (!faces[mode]) return;
    const spec = faces[mode];
    const [w, h, r] = spec.size;

    const face = document.createElement("div");
    face.className = "face";
    face.innerHTML = spec.html();
    island.appendChild(face);

    if (!reduceMotion) {
      island.style.transitionDuration = "400ms";
    } else {
      island.style.transitionDuration = "1ms";
    }

    island.style.width = w + "px";
    island.style.height = h + "px";
    island.style.borderRadius = r + "px";
    island.dataset.mode = mode;

    clearInterval(ticker);
    ticker = spec.start ? spec.start(face) : null;

    requestAnimationFrame(() => {
      island.querySelectorAll(".face.on").forEach((old) => {
        old.classList.remove("on");
        setTimeout(() => old.remove(), reduceMotion ? 10 : 400);
      });
      face.classList.add("on");
    });

    current = mode;
  }

  setInterval(() => {
    const el = island.querySelector(".js-clock");
    if (el) el.textContent = clock();
  }, 10000);

  const tour = ["idle", "toast", "idle", "music", "expanded", "music", "meeting", "call", "idle", "focus", "panel", "idle", "prayer", "idle", "job", "speed", "osd", "idle", "reminder", "idle", "claude"];
  const hold = { idle: 2400, expanded: 6200, job: 3000, osd: 2200, focus: 3200, panel: 4200, call: 4000, speed: 2800, claude: 3500 };
  let step = 0;
  let tourTimer = null;
  let isTouring = false;

  function nextTour() {
    if (!isTouring) return;
    show(tour[step % tour.length]);
    tourTimer = setTimeout(nextTour, hold[tour[step % tour.length]] || 3200);
    step++;
  }

  function startTour() {
    if (isTouring || reduceMotion) return;
    isTouring = true;
    nextTour();
  }

  function stopTour() {
    isTouring = false;
    clearTimeout(tourTimer);
  }

  // Chapter specific alternating states
  let chapterTimer = null;
  function startChapterAlternation(statePattern) {
    clearInterval(chapterTimer);
    if (!statePattern) return;
    
    if (statePattern === 'claude-chapter') {
      show('claude');
      let isApproval = false;
      chapterTimer = setInterval(() => {
        isApproval = !isApproval;
        show(isApproval ? 'claude-approval' : 'claude');
      }, 3000);
    } else if (statePattern === 'call-meeting') {
      show('call');
      let isMeeting = false;
      chapterTimer = setInterval(() => {
        isMeeting = !isMeeting;
        show(isMeeting ? 'meeting' : 'call');
      }, 3000);
    } else if (statePattern === 'messages') {
      show('toast');
      let s = 0;
      const msgs = ['toast', 'osd', 'job'];
      chapterTimer = setInterval(() => {
        s++;
        show(msgs[s % msgs.length]);
      }, 3000);
    } else {
      show(statePattern);
    }
  }

  // The island follows the scroll: the section whose middle is nearest the middle of the
  // screen decides its state. It only changes when that section changes, so states that
  // alternate (calls, Claude, messages) aren't restarted on every scroll step.
  const chapters = [...document.querySelectorAll(".chapter, #hero")];
  let currentChapter = null;
  function follow() {
    const middle = window.innerHeight / 2;
    let closest = null;
    let best = Infinity;
    for (const chapter of chapters) {
      const rect = chapter.getBoundingClientRect();
      const distance = Math.abs(rect.top + rect.height / 2 - middle);
      if (distance < best) {
        best = distance;
        closest = chapter;
      }
    }
    if (!closest || closest === currentChapter) return;
    currentChapter = closest;
    if (closest.id === "hero") {
      clearInterval(chapterTimer);
      startTour();
    } else {
      stopTour();
      startChapterAlternation(closest.dataset.island);
    }
  }
  let pending = false;
  window.addEventListener("scroll", () => {
    if (pending) return;
    pending = true;
    requestAnimationFrame(() => { pending = false; follow(); });
  }, { passive: true });
  window.addEventListener("resize", follow);
  if (chapters.length) {
    follow();
  } else {
    show("idle");
    if (!reduceMotion) setTimeout(startTour, 1800);
  }

  // Copy buttons
  document.querySelectorAll(".copy-btn").forEach((btn) => btn.addEventListener("click", async () => {
    const text = btn.parentElement.querySelector("code").textContent;
    try {
      await navigator.clipboard.writeText(text);
      btn.textContent = "Copied";
    } catch (e) {
      btn.textContent = "Select and copy";
    }
    setTimeout(() => { btn.textContent = "Copy"; }, 1500);
  }));
})();
