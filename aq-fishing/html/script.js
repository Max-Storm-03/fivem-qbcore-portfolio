const wrap = document.getElementById('wrap');
const zoneEl = document.getElementById('zone');
const markerEl = document.getElementById('marker');
const passesEl = document.getElementById('passes');
const titleEl = document.querySelector('.title');
const hintEl = document.querySelector('.hint');

let active = false;
let zoneWidth = 0.08;
let passDuration = 1800;
let maxPasses = 3;
let passCount = 0;
let checksNeeded = 1;
let checksDone = 0;
let isRare = false;
let direction = 1;
let position = 0;
let lastTs = 0;
let rafId = null;

function resourceName() {
    if (typeof GetParentResourceName === 'function') {
        return GetParentResourceName();
    }
    return 'aq-fishing';
}

function post(name, data) {
    fetch(`https://${resourceName()}/${name}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(data || {}),
    }).catch(() => {});
}

function playBeep(kind) {
    try {
        const ctx = new (window.AudioContext || window.webkitAudioContext)();
        const osc = ctx.createOscillator();
        const gain = ctx.createGain();
        osc.connect(gain);
        gain.connect(ctx.destination);

        if (kind === 'levelup') {
            osc.type = 'triangle';
            osc.frequency.setValueAtTime(523.25, ctx.currentTime);
            osc.frequency.exponentialRampToValueAtTime(1046.5, ctx.currentTime + 0.18);
            gain.gain.setValueAtTime(0.0001, ctx.currentTime);
            gain.gain.exponentialRampToValueAtTime(0.22, ctx.currentTime + 0.02);
            gain.gain.exponentialRampToValueAtTime(0.0001, ctx.currentTime + 0.35);
            osc.start();
            osc.stop(ctx.currentTime + 0.36);
        } else if (kind === 'success') {
            osc.type = 'sine';
            osc.frequency.value = 880;
            gain.gain.setValueAtTime(0.15, ctx.currentTime);
            gain.gain.exponentialRampToValueAtTime(0.0001, ctx.currentTime + 0.12);
            osc.start();
            osc.stop(ctx.currentTime + 0.13);
        } else {
            osc.type = 'sine';
            osc.frequency.value = 220;
            gain.gain.setValueAtTime(0.12, ctx.currentTime);
            gain.gain.exponentialRampToValueAtTime(0.0001, ctx.currentTime + 0.15);
            osc.start();
            osc.stop(ctx.currentTime + 0.16);
        }

        setTimeout(() => ctx.close(), 500);
    } catch (e) {}
}

function speedLabel(ms) {
    if (ms <= 1200) return 'FAST';
    if (ms >= 2100) return 'SLOW';
    return 'NORMAL';
}

function hide() {
    active = false;
    if (rafId) {
        cancelAnimationFrame(rafId);
        rafId = null;
    }
    wrap.classList.add('hidden');
    wrap.classList.remove('rare');
}

function finish(success) {
    if (!active) return;
    active = false;
    hide();
    playBeep(success ? 'success' : 'fail');
    post('minigameResult', { success: !!success });
}

function isInZone() {
    const half = zoneWidth / 2;
    const center = 0.5;
    return position >= (center - half) && position <= (center + half);
}

function updateHud() {
    const remaining = Math.max(0, maxPasses - passCount);
    const speed = speedLabel(passDuration);
    if (checksNeeded > 1) {
        passesEl.textContent = `Round ${checksDone + 1}/${checksNeeded} | ${speed} | Attempts left: ${remaining}`;
    } else {
        passesEl.textContent = `${speed} marker | Attempts left: ${remaining}`;
    }
}

function resetRound() {
    position = 0;
    direction = 1;
    passCount = 0;
    lastTs = 0;
    markerEl.style.left = '0%';
    updateHud();
}

function tick(ts) {
    if (!active) return;

    if (!lastTs) lastTs = ts;
    const dt = Math.min(48, ts - lastTs);
    lastTs = ts;

    const speed = 1 / passDuration;
    position += direction * speed * dt;

    if (position >= 1) {
        position = 1;
        direction = -1;
        passCount += 1;
    } else if (position <= 0) {
        position = 0;
        direction = 1;
        passCount += 1;
    }

    markerEl.style.left = `${position * 100}%`;
    updateHud();

    if (passCount >= maxPasses) {
        finish(false);
        return;
    }

    rafId = requestAnimationFrame(tick);
}

function start(data) {
    zoneWidth = Math.max(0.04, Math.min(0.4, Number(data.zoneWidth) || 0.08));
    passDuration = Math.max(600, Number(data.passDuration) || 1800);
    maxPasses = Math.max(1, Number(data.maxPasses) || 3);
    checksNeeded = Math.max(1, Number(data.checksNeeded) || 1);
    checksDone = 0;
    isRare = data.isRare === true;

    zoneEl.style.width = `${zoneWidth * 100}%`;
    wrap.classList.toggle('rare', isRare);

    if (isRare && checksNeeded > 1) {
        titleEl.textContent = 'Rare fish on the line!';
        hintEl.innerHTML = `Press <span>E</span> in the green — need ${checksNeeded} hits in a row`;
    } else {
        titleEl.textContent = 'Fish on!';
        hintEl.innerHTML = 'Press <span>E</span> when the marker is in the green zone';
    }

    resetRound();
    active = true;
    wrap.classList.remove('hidden');

    if (rafId) cancelAnimationFrame(rafId);
    rafId = requestAnimationFrame(tick);
}

window.addEventListener('message', (event) => {
    const data = event.data || {};
    if (data.action === 'start') {
        start(data);
    } else if (data.action === 'hide') {
        hide();
    } else if (data.action === 'levelup') {
        playBeep('levelup');
    }
});

window.addEventListener('keydown', (e) => {
    if (!active) return;

    const key = e.key.toLowerCase();
    if (key === 'e') {
        e.preventDefault();
        if (!isInZone()) {
            finish(false);
            return;
        }

        checksDone += 1;
        playBeep('success');
        if (checksDone >= checksNeeded) {
            finish(true);
            return;
        }

        titleEl.textContent = `Keep reeling! ${checksDone + 1}/${checksNeeded}`;
        // Slightly remix speed between rare rounds so it is not identical
        passDuration = Math.max(700, Math.floor(passDuration * (0.75 + Math.random() * 0.55)));
        resetRound();
    } else if (key === 'escape') {
        e.preventDefault();
        hide();
        post('minigameCancel', {});
    }
});
