const app = document.getElementById('app');
const playerList = document.getElementById('playerList');
const servicesEl = document.getElementById('services');
const businessesEl = document.getElementById('businesses');

let pingGood = 60;
let pingOkay = 120;
let adminTag = 'ADMIN';
let playerCache = new Map(); // id -> row element

const ICONS = {
    shield: `<svg class="stat-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M12 3l8 3v6c0 5-3.5 8.5-8 9-4.5-.5-8-4-8-9V6l8-3z"/><path d="M9 12l2 2 4-4"/></svg>`,
    heart: `<svg class="stat-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M3 12h2l2-4 3 8 2-6 2 4h7"/></svg>`,
    flame: `<svg class="stat-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M12 3c2 3 1 5 1 5s3-1 4 2 0 6-1 7c3-1 4-4 4-6 0 5-3 10-8 10s-8-4-8-9c0-2 2-5 4-6 0 3 1 4 2 4s1-3 2-7z"/></svg>`,
    wrench: `<svg class="stat-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M14.7 6.3a4 4 0 0 0-5.4 5.4L3 18v3h3l6.3-6.3a4 4 0 0 0 5.4-5.4l-2.5 2.5-2.5-2.5 2.5-2.5z"/></svg>`,
    briefcase: `<svg class="stat-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="7" width="18" height="13" rx="1"/><path d="M8 7V5a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"/><path d="M3 12h18"/></svg>`,
    plus: `<svg class="stat-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="9"/><path d="M12 8v8M8 12h8"/></svg>`,
};

const ADMIN_SHIELD = `<svg class="shield" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M12 3l8 3v6c0 5-3.5 8.5-8 9-4.5-.5-8-4-8-9V6l8-3z"/><path d="M12 8l1.2 2.4 2.6.4-1.9 1.8.5 2.6L12 14.2 9.6 15.8l.5-2.6-1.9-1.8 2.6-.4L12 8z" fill="currentColor" stroke="none"/></svg>`;

function escapeHtml(str) {
    return String(str ?? '')
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;');
}

function padId(id) {
    return String(id).padStart(3, '0');
}

function pingClass(ping) {
    if (ping <= pingGood) return 'ping-good';
    if (ping <= pingOkay) return 'ping-okay';
    return 'ping-bad';
}

function renderStats(target, items, emptyLabel) {
    if (!items || !items.length) {
        target.innerHTML = `<div class="stat-row placeholder"><div></div><div class="stat-meta"><div class="stat-label">${emptyLabel}</div><div class="stat-sub">AVAILABLE</div></div><div class="stat-count">—</div></div>`;
        return;
    }

    target.innerHTML = items.map((item) => {
        const icon = ICONS[item.icon] || ICONS.briefcase;
        const countNum = Number(item.count) || 0;
        let sub = 'AVAILABLE';
        let subClass = '';

        if (!item.placeholder) {
            if (countNum > 0) {
                sub = 'ON DUTY';
                subClass = 'on-duty';
            } else {
                sub = 'OFF DUTY';
                subClass = 'off-duty';
            }
        }

        const count = item.placeholder ? '—' : String(countNum);
        return `
            <div class="stat-row ${item.placeholder ? 'placeholder' : ''}">
                ${icon}
                <div class="stat-meta">
                    <div class="stat-label">${escapeHtml(item.label)}</div>
                    <div class="stat-sub ${subClass}">${sub}</div>
                </div>
                <div class="stat-count">${escapeHtml(count)}</div>
            </div>
        `;
    }).join('');
}

function buildPlayerCard(p) {
    const ping = Number(p.ping) || 0;
    const cls = pingClass(ping);
    const name = (p.name && String(p.name).trim()) || ('Player ' + p.id);
    const shield = p.admin ? ADMIN_SHIELD : '';

    const el = document.createElement('div');
    el.className = `player-row${p.admin ? ' admin' : ''}`;
    el.dataset.id = String(p.id);
    el.innerHTML = `
        <span class="col-id">${padId(p.id)}</span>
        <span class="col-name">
            ${shield}
            <span class="name-text">${escapeHtml(name)}</span>
        </span>
        <span class="col-ping ${cls}">
            <span class="ping-bars" aria-hidden="true"><span></span><span></span><span></span><span></span></span>
            <span class="ping-value">${ping}</span>ms
        </span>
    `;
    return el;
}

function renderPlayers(players) {
    playerCache.clear();
    playerList.replaceChildren();

    if (!players || !players.length) {
        const empty = document.createElement('div');
        empty.className = 'player-row empty';
        empty.innerHTML = `<span class="col-id">—</span><span class="col-name"><span class="name-text">No players online</span></span><span class="col-ping">—</span>`;
        playerList.appendChild(empty);
        return;
    }

    const frag = document.createDocumentFragment();
    for (let i = 0; i < players.length; i++) {
        const card = buildPlayerCard(players[i]);
        playerCache.set(String(players[i].id), card);
        frag.appendChild(card);
    }
    playerList.appendChild(frag);
}

function applyPings(data) {
    if (!data || !data.pings) return;

    const list = data.pings;
    for (let i = 0; i < list.length; i++) {
        const entry = list[i];
        const id = String(entry.id);
        let row = playerCache.get(id);

        // Fallback if cache was cleared / got out of sync
        if (!row) {
            row = playerList.querySelector(`.player-row[data-id="${id}"]`);
            if (row) playerCache.set(id, row);
        }
        if (!row) continue;

        const ping = Number(entry.ping) || 0;
        const valueEl = row.querySelector('.ping-value');
        const pingEl = row.querySelector('.col-ping');
        if (!valueEl || !pingEl) continue;

        if (valueEl.textContent !== String(ping)) {
            valueEl.textContent = String(ping);
        }

        const nextClass = `col-ping ${pingClass(ping)}`;
        if (pingEl.className !== nextClass) {
            pingEl.className = nextClass;
        }
    }

    if (data.updatedAt) {
        document.getElementById('updatedAt').textContent = data.updatedAt;
    }
    if (typeof data.online === 'number') {
        document.getElementById('onlineCount').textContent = data.online;
    }
}

function applyData(data) {
    if (!data) return;

    pingGood = data.pingGood ?? 60;
    pingOkay = data.pingOkay ?? 120;
    adminTag = data.adminTag || 'ADMIN';

    document.getElementById('serverName').textContent = data.serverName || 'AQUILLA';
    document.getElementById('tagline').textContent = data.tagline || '';
    document.getElementById('onlineCount').textContent = data.online ?? 0;
    document.getElementById('maxPlayers').textContent = data.maxPlayers ?? 48;
    document.getElementById('updatedAt').textContent = data.updatedAt || '--:--:--';

    renderStats(servicesEl, data.services, 'NO SERVICES');
    renderStats(businessesEl, data.businesses, 'NO BUSINESSES');
    renderPlayers(data.players);
}

function openBoard(data) {
    applyData(data);
    const board = document.querySelector('.scoreboard');
    if (board) {
        board.classList.remove('closing');
        board.style.animation = 'none';
        void board.offsetWidth;
        board.style.animation = '';
    }
    app.classList.remove('hidden');
}

function closeBoard() {
    const board = document.querySelector('.scoreboard');
    if (!board || app.classList.contains('hidden')) {
        app.classList.add('hidden');
        return;
    }

    let done = false;
    const finish = () => {
        if (done) return;
        done = true;
        app.classList.add('hidden');
        board.classList.remove('closing');
        board.removeEventListener('animationend', finish);
        playerCache.clear();
    };

    board.classList.add('closing');
    board.addEventListener('animationend', finish);
    setTimeout(finish, 320);
}

window.addEventListener('message', (event) => {
    const payload = event.data;
    if (!payload || !payload.action) return;

    if (payload.action === 'open') {
        openBoard(payload.data);
    } else if (payload.action === 'update') {
        applyData(payload.data);
    } else if (payload.action === 'pings') {
        applyPings(payload.data);
    } else if (payload.action === 'close') {
        closeBoard();
    }
});

document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && !app.classList.contains('hidden')) {
        fetch(`https://${GetParentResourceName()}/close`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: '{}',
        });
    }
});
