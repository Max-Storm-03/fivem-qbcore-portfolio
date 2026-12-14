const hud = document.getElementById('hud');
const lobby = document.getElementById('lobby');
const results = document.getElementById('results');

const hudTrack = document.getElementById('hud-track');
const hudLap = document.getElementById('hud-lap');
const hudCheckpoint = document.getElementById('hud-checkpoint');
const hudTime = document.getElementById('hud-time');

const lobbyRaceId = document.getElementById('lobby-race-id');
const lobbyTrack = document.getElementById('lobby-track');
const lobbyPlayers = document.getElementById('lobby-players');
const lobbyState = document.getElementById('lobby-state');

const resultsList = document.getElementById('results-list');

const hide = (element) => element.classList.add('hidden');
const show = (element) => element.classList.remove('hidden');

window.addEventListener('message', (event) => {
    const data = event.data;
    if (!data || !data.action) return;

    switch (data.action) {
        case 'showHud':
            hudTrack.textContent = data.track;
            hudLap.textContent = `${data.lap}/${data.totalLaps}`;
            hudCheckpoint.textContent = `${data.checkpoint}/${data.checkpointTotal}`;
            hudTime.textContent = data.time;
            show(hud);
            break;
        case 'hideHud':
            hide(hud);
            break;
        case 'showLobby':
            lobbyRaceId.textContent = data.race.raceId;
            lobbyTrack.textContent = data.race.trackName;
            lobbyPlayers.textContent = `${data.race.count}/${data.race.count > 0 ? data.race.count : 0}`;
            lobbyState.textContent = data.race.state;
            show(lobby);
            break;
        case 'showResults':
            resultsList.innerHTML = '';
            data.results.forEach((row, index) => {
                const resultRow = document.createElement('div');
                resultRow.className = 'result-row';
                const time = typeof row.timeMs === 'number'
                    ? `${(row.timeMs / 1000).toFixed(3)}s`
                    : '-';
                resultRow.innerHTML = `
                    <span>#${index + 1} ${row.name}</span>
                    <span>${time}</span>
                `;
                resultsList.appendChild(resultRow);
            });
            show(results);
            setTimeout(() => hide(results), 12000);
            break;
        case 'hideLobby':
            hide(lobby);
            break;
        default:
            break;
    }
});
