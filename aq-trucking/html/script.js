let playerData = null;
let availableTrucks = [];
let deliveries = [];
let bodyRepairCostPerPercent = 50;
let engineRepairCostPerPercent = 50;
let allowEngineRepairWhenDbShowsFull = true;
let engineRepairWhenDbFullFee = 0;
let activeRenameTruck = null;
let activeSellTruckId = null;
let activeSpawnedTruckId = null;
let pendingSpawnTruckId = null;
let truckSellMultiplier = 0.75;

/** Same grid as server HudAlignedVehicleHealthStorage (qb-hud style steps of 10 on 0–1000). */
function hudAlignedHealthStorage(v) {
    const raw = Number(v);
    if (!Number.isFinite(raw)) return 1000;
    const stepped = Math.floor((raw / 10.0) + 0.5) * 10;
    return Math.max(0, Math.min(1000, stepped));
}

// Listen for messages from client - MUST be outside document.ready
window.addEventListener('message', function(event) {
    const data = event.data;

    if (data.action === 'openUI') {
        playerData = data.playerData;
        availableTrucks = data.trucks;
        deliveries = data.deliveries;
        if (typeof data.bodyRepairCostPerPercent === 'number') bodyRepairCostPerPercent = data.bodyRepairCostPerPercent;
        if (typeof data.engineRepairCostPerPercent === 'number') engineRepairCostPerPercent = data.engineRepairCostPerPercent;
        if (typeof data.allowEngineRepairWhenDbShowsFull === 'boolean') allowEngineRepairWhenDbShowsFull = data.allowEngineRepairWhenDbShowsFull;
        if (typeof data.engineRepairWhenDbFullFee === 'number') engineRepairWhenDbFullFee = data.engineRepairWhenDbFullFee;
        if (typeof data.truckSellMultiplier === 'number') truckSellMultiplier = data.truckSellMultiplier;

        openUI();
    } else if (data.action === 'hide') {
        $('#container').addClass('hidden');
    } else if (data.action === 'purchaseComplete') {
        if (data.success) {
            closeUI();
        }
    } else if (data.action === 'deliveryStartResult') {
        if (data.success) {
            closeUI();
        }
    } else if (data.action === 'spawnResult') {
        if (data.success) {
            activeSpawnedTruckId = pendingSpawnTruckId;
        }
        pendingSpawnTruckId = null;
        populateFleetService();
    } else if (data.action === 'returnResult') {
        if (data.success) {
            activeSpawnedTruckId = null;
        }
        populateFleetService();
    } else if (data.action === 'playerDataUpdated') {
        playerData = data.playerData;
        if (activeSpawnedTruckId != null && playerData.trucks && Array.isArray(playerData.trucks)) {
            const stillOwned = playerData.trucks.some(t => Number(t.id) === Number(activeSpawnedTruckId));
            if (!stillOwned) activeSpawnedTruckId = null;
        }
        updateBalances();
        populateFleetService();
        populateAccountTab();
    } else if (data.action === 'accountTransferResult') {
        if (data.playerData) {
            playerData = data.playerData;
        }
        updateBalances();
        populateAccountTab();
        setAccountTransferMessage(data.success ? data.message : (data.message || 'Transfer failed'), !data.success);
    }
});

$(document).ready(function() {
    // Close button handler
    $('#closeBtn').on('click', function() {
        closeUI();
    });

    $('#sellConfirmCancelBtn').on('click', function() {
        closeSellConfirmModal();
    });
    $('#sellConfirmYesBtn').on('click', function() {
        confirmSellTruckFromModal();
    });

    $('#depositCompanyBtn').on('click', function() {
        submitCompanyTransfer('deposit');
    });

    $('#withdrawCompanyBtn').on('click', function() {
        submitCompanyTransfer('withdraw');
    });

    $('.account-quick-btn').on('click', function() {
        applyAccountQuickAmount($(this).data('quick'));
    });

    $('#accountTransferAmount').on('keydown', function(event) {
        if (event.key === 'Enter') {
            event.preventDefault();
            submitCompanyTransfer('deposit');
        }
    });
});

// Open UI
function openUI() {
    $('#container').removeClass('hidden');
    updateBalances();
    populateTruckStore();
    populateFleetService();
    populateJobsList();
    populateAccountTab();
    setAccountTransferMessage('', false);
}

// Close UI
function closeUI() {
    $('#container').addClass('hidden');
    closeRenameModal();
    closeSellConfirmModal();
    $.post('https://aq-trucking/closeUI', JSON.stringify({}));
}

// Update balances
function updateBalances() {
    if (!playerData) return;
    const company = Number(playerData.balance) || 0;
    const bank = Number(playerData.playerMoney) || 0;
    $('#companyBalance').text('$' + company.toLocaleString());
    $('#accountTabCompanyBalance').text('$' + company.toLocaleString());
    $('#accountTabBankBalance').text('$' + bank.toLocaleString());
}

function populateAccountTab() {
    updateBalances();
}

function setAccountTransferMessage(text, isError) {
    const el = $('#accountTransferMessage');
    el.removeClass('success error');
    if (!text) {
        el.text('');
        return;
    }
    el.addClass(isError ? 'error' : 'success');
    el.text(text);
}

function getAccountTransferAmount() {
    const raw = $('#accountTransferAmount').val();
    const amount = Math.floor(Number(raw));
    if (!Number.isFinite(amount) || amount < 1) {
        return null;
    }
    return amount;
}

function applyAccountQuickAmount(kind) {
    if (!playerData) return;
    if (kind === 'all-company') {
        $('#accountTransferAmount').val(Math.max(0, Math.floor(Number(playerData.balance) || 0)));
        return;
    }
    if (kind === 'all-bank') {
        $('#accountTransferAmount').val(Math.max(0, Math.floor(Number(playerData.playerMoney) || 0)));
        return;
    }
    const preset = Math.floor(Number(kind));
    if (preset > 0) {
        $('#accountTransferAmount').val(preset);
    }
}

function submitCompanyTransfer(direction) {
    const amount = getAccountTransferAmount();
    if (!amount) {
        setAccountTransferMessage('Enter a valid amount of at least $1', true);
        return;
    }

    setAccountTransferMessage('Processing transfer...', false);
    const endpoint = direction === 'withdraw' ? 'withdrawCompanyFunds' : 'depositCompanyFunds';
    $.post(`https://aq-trucking/${endpoint}`, JSON.stringify({ amount: amount }));
}

// Tab switching
$('.tab-btn').on('click', function() {
    const tab = $(this).data('tab');
    
    $('.tab-btn').removeClass('active');
    $(this).addClass('active');
    
    $('.tab-content').removeClass('active');
    $('#' + tab + '-tab').addClass('active');
});

// Populate Truck Store
function populateTruckStore() {
    const container = $('#truckStore');
    container.empty();
    
    availableTrucks.forEach(truck => {
        const imageSrc = truckImageSrc(truck);
        const imageHtml = imageSrc !== ''
            ? `<img class="truck-card-image" src="${imageSrc}" alt="${escapeHtml(truck.label)}" loading="lazy" onerror="this.style.display='none'; this.parentElement.classList.add('no-truck-image');">`
            : '';
        const card = $(`
            <div class="truck-card">
                <div class="truck-card-image-frame ${imageHtml === '' ? 'no-truck-image' : ''}">
                    ${imageHtml}
                </div>
                <h3>${truck.label}</h3>
                <div class="model">Model: ${truck.model}</div>
                <div class="price">$${truck.price.toLocaleString()}</div>
                <button class="purchase-btn" data-model="${truck.model}" data-price="${truck.price}">Purchase</button>
            </div>
        `);
        
        // Add click handler
        card.find('.purchase-btn').on('click', function() {
            const model = $(this).data('model');
            const price = $(this).data('price');
            purchaseTruck(model, price);
        });
        
        container.append(card);
    });
}

// Purchase Truck
function purchaseTruck(model, price) {
    if (playerData.playerMoney < price) {
        alert('Insufficient funds!');
        return;
    }

    $.post('https://aq-trucking/purchaseTruck', JSON.stringify({
        model: model,
        price: price
    }));
}

function truckModelKey(model) {
    return String(model || '').toLowerCase().trim();
}

function truckDisplayLabel(model) {
    const key = truckModelKey(model);
    const def = availableTrucks.find(t => truckModelKey(t.model) === key);
    return def ? def.label : String(model || 'Truck');
}

function truckBuyPriceByModel(model) {
    const key = truckModelKey(model);
    const def = availableTrucks.find(t => truckModelKey(t.model) === key);
    if (!def || typeof def.price !== 'number') return null;
    return def.price;
}

function truckSellPriceByModel(model) {
    const p = truckBuyPriceByModel(model);
    if (p == null) return null;
    const m = typeof truckSellMultiplier === 'number' && Number.isFinite(truckSellMultiplier) ? truckSellMultiplier : 0.75;
    return Math.floor(p * m);
}

function escapeHtml(value) {
    return String(value ?? '')
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;');
}

function truckImageSrc(truck) {
    const fileName = String(truck?.image || '').trim();
    if (fileName === '') return '';
    return `img/${encodeURIComponent(fileName)}`;
}

function truckDisplayName(truck) {
    const custom = String(truck.custom_name || '').trim();
    return custom !== '' ? custom : truckDisplayLabel(truck.model);
}

function renameTruck(plate, name) {
    $.post('https://aq-trucking/renameTruck', JSON.stringify({
        plate: plate,
        name: name
    }));
}

function openRenameModal(truck) {
    activeRenameTruck = truck;
    const current = String(truck.custom_name || '').trim();
    const fallback = truckDisplayLabel(truck.model);
    const shown = current !== '' ? current : fallback;

    $('#renameModalSubtitle').text(`Plate ${truck.plate} (default: ${fallback})`);
    $('#renameTruckInput').val(shown);
    $('#renameModal').removeClass('hidden');
    setTimeout(() => {
        const input = $('#renameTruckInput');
        input.trigger('focus');
        const v = input.val();
        if (typeof v === 'string') {
            const len = v.length;
            input[0].setSelectionRange(0, len);
        }
    }, 0);
}

function closeRenameModal() {
    activeRenameTruck = null;
    $('#renameModal').addClass('hidden');
}

function openSellConfirmModal(truck) {
    const sp = truckSellPriceByModel(truck.model);
    if (sp == null) return;
    activeSellTruckId = truck.id;
    $('#sellConfirmMessage').text(`Are you sure you wish to sell the vehicle for $${sp.toLocaleString()}?`);
    $('#sellConfirmModal').removeClass('hidden');
}

function closeSellConfirmModal() {
    activeSellTruckId = null;
    $('#sellConfirmModal').addClass('hidden');
}

function confirmSellTruckFromModal() {
    if (activeSellTruckId == null) return;
    const id = activeSellTruckId;
    closeSellConfirmModal();
    $.post('https://aq-trucking/sellTruck', JSON.stringify({ id }));
}

function commitRenameFromModal(forceReset) {
    if (!activeRenameTruck) return;
    const fallback = truckDisplayLabel(activeRenameTruck.model);
    const current = String(activeRenameTruck.custom_name || '').trim();
    const shown = current !== '' ? current : fallback;
    const typed = String($('#renameTruckInput').val() || '').trim();
    const next = forceReset ? '' : typed;
    if (next === shown || (forceReset && current === '')) {
        closeRenameModal();
        return;
    }
    renameTruck(activeRenameTruck.plate, next);
    closeRenameModal();
}

/** Shared stats + repair pricing for fleet UI. */
function computeTruckUiMetrics(truck) {
    const engineVal = Number(truck.engine);
    const bodyVal = Number(truck.body);
    const fuelVal = Number(truck.fuel);
    const bodyAligned = hudAlignedHealthStorage(Number.isFinite(bodyVal) ? bodyVal : 1000);
    const engineAligned = hudAlignedHealthStorage(Number.isFinite(engineVal) ? engineVal : 1000);
    const enginePercent = (engineAligned / 1000) * 100;
    const bodyPercent = (bodyAligned / 1000) * 100;
    const fuelPercent = Number.isFinite(fuelVal) ? fuelVal : 100;

    const engineClass = enginePercent > 70 ? 'good' : enginePercent > 40 ? 'medium' : 'bad';
    const bodyClass = bodyPercent > 70 ? 'good' : bodyPercent > 40 ? 'medium' : 'bad';
    const fuelClass = fuelPercent > 50 ? 'good' : fuelPercent > 25 ? 'medium' : 'bad';

    const needsBodyRepair = bodyPercent < 99.5;
    const needsEngineRepair = enginePercent < 99.5 || allowEngineRepairWhenDbShowsFull;

    const bodyDamage = Math.max(0, 1000 - bodyAligned);
    const engineDamage = Math.max(0, 1000 - engineAligned);
    const bodyDamagePct = (bodyDamage / 1000) * 100;
    const engineDamagePct = (engineDamage / 1000) * 100;
    const estBodyRepairCost = Math.ceil(bodyDamagePct * bodyRepairCostPerPercent);
    let estEngineRepairCost = Math.ceil(engineDamagePct * engineRepairCostPerPercent);
    if (engineDamage === 0 && allowEngineRepairWhenDbShowsFull) {
        estEngineRepairCost = Math.max(0, Math.floor(Number(engineRepairWhenDbFullFee)) || 0);
    }
    const fmt = (n) => '$' + n.toLocaleString();
    const bodyBtnLabel = needsBodyRepair ? `Repair body (${fmt(estBodyRepairCost)})` : 'Repair body';
    let engineBtnLabel = 'Repair engine';
    if (enginePercent < 99.5) {
        engineBtnLabel = `Repair engine (${fmt(estEngineRepairCost)})`;
    } else if (allowEngineRepairWhenDbShowsFull) {
        engineBtnLabel = estEngineRepairCost > 0
            ? `Sync engine (${fmt(estEngineRepairCost)})`
            : 'Sync engine (free)';
    }
    const bodyRepairTitle = needsBodyRepair
        ? `Cosmetic body + panels. Charged from bank: ${fmt(estBodyRepairCost)}`
        : 'Body cosmetics are fine';
    const engineRepairTitle = enginePercent < 99.5
        ? `Engine + tank in DB to full. Charged from bank: ${fmt(estEngineRepairCost)}`
        : allowEngineRepairWhenDbShowsFull
            ? `If the truck still feels broken with DB at 100%, sync world state. Charged from bank: ${fmt(estEngineRepairCost)}`
            : 'Engine shows full';
    return {
        enginePercent,
        bodyPercent,
        fuelPercent,
        engineClass,
        bodyClass,
        fuelClass,
        needsBodyRepair,
        needsEngineRepair,
        bodyBtnLabel,
        engineBtnLabel,
        bodyRepairTitle,
        engineRepairTitle,
    };
}

function wireFleetRepairButtons(card, m, serviceLocked) {
    const lockTitle = 'Please return your truck to repair.';
    if (serviceLocked) {
        card.find('.repair-engine-btn').attr('title', lockTitle);
        card.find('.repair-btn').attr('title', lockTitle);
    } else {
        card.find('.repair-engine-btn').attr('title', m.engineRepairTitle);
        card.find('.repair-btn').attr('title', m.bodyRepairTitle);
    }

    card.find('.repair-engine-btn').on('click', function() {
        if ($(this).prop('disabled')) return;
        repairEngine($(this).data('plate'));
    });
    card.find('.repair-btn').on('click', function() {
        if ($(this).prop('disabled')) return;
        repairTruck($(this).data('plate'));
    });
}

function wireFleetSpawnAndSell(card, truck) {
    card.find('.spawn-btn').on('click', function() {
        const id = $(this).data('id');
        if (Number(activeSpawnedTruckId) === Number(id)) {
            returnTruck();
        } else {
            spawnTruck(id);
        }
    });
    card.find('.sell-truck-btn').on('click', function() {
        if ($(this).prop('disabled')) return;
        if (truckSellPriceByModel(truck.model) == null) return;
        openSellConfirmModal(truck);
    });
}

/** Fleet tab: take out, sell, repairs — ordered by store model then truck id. */
function populateFleetService() {
    const root = $('#fleetServiceGrid');
    root.empty();

    if (!playerData || !playerData.trucks || playerData.trucks.length === 0) {
        root.html('<p class="empty-message">No trucks in your fleet yet. Visit the store to purchase one!</p>');
        return;
    }

    const orderByModel = new Map();
    (availableTrucks || []).forEach((def, idx) => {
        orderByModel.set(truckModelKey(def.model), idx);
    });

    const sortedFleet = [...playerData.trucks].sort((a, b) => {
        const aModel = truckModelKey(a.model);
        const bModel = truckModelKey(b.model);
        const ai = orderByModel.has(aModel) ? orderByModel.get(aModel) : 9999;
        const bi = orderByModel.has(bModel) ? orderByModel.get(bModel) : 9999;
        if (ai !== bi) return ai - bi;
        return (Number(a.id) || 0) - (Number(b.id) || 0);
    });

    sortedFleet.forEach(truck => {
        const m = computeTruckUiMetrics(truck);
        const heading = truckDisplayName(truck);
        const plateText = escapeHtml(truck.plate);
        const isActive = Number(activeSpawnedTruckId) === Number(truck.id);
        const actionClass = isActive ? 'return-btn' : 'spawn';
        const actionLabel = isActive ? 'Return' : 'Take Out';
        const sellPrice = truckSellPriceByModel(truck.model);
        const sellDisabled = isActive || sellPrice === null;
        let sellTitle = '';
        if (isActive) sellTitle = 'Return the truck before selling';
        else if (sellPrice === null) sellTitle = 'Model not in store list — cannot sell';
        const serviceLocked = isActive;
        const engDis = serviceLocked || !m.needsEngineRepair;
        const bodDis = serviceLocked || !m.needsBodyRepair;
        const card = $(`
            <div class="owned-truck fleet-service-card">
                <div class="truck-info fleet-truck-info">
                    <div class="truck-title-row">
                        <h3>${escapeHtml(heading)}</h3>
                        <button type="button" class="rename-truck-btn rename-truck-btn--compact" title="Rename truck" data-plate="${plateText}">✎</button>
                    </div>
                    <div class="fleet-plate-line">Plate: ${plateText}</div>
                    <div class="fleet-fuel-line">Fuel <span class="fleet-fuel-pct ${m.fuelClass}">${m.fuelPercent.toFixed(0)}%</span></div>
                    <div class="fleet-actions-takeout-sell">
                        <button type="button" class="${actionClass} spawn-btn fleet-btn-compact" data-id="${truck.id}">${actionLabel}</button>
                        <button type="button" class="sell-truck-btn fleet-btn-compact"${sellDisabled ? ' disabled' : ''} data-id="${truck.id}" title="${escapeHtml(sellTitle)}">Sell</button>
                    </div>
                </div>
                <div class="truck-actions fleet-service-actions">
                    <div class="fleet-actions-service">
                        <button type="button" class="repair-engine-btn action-priced fleet-service-stat-btn" data-plate="${truck.plate}" ${engDis ? 'disabled' : ''}><span class="fleet-btn-pct ${m.engineClass}">${m.enginePercent.toFixed(0)}%</span><span class="fleet-btn-desc">${m.engineBtnLabel}</span></button>
                        <button type="button" class="repair-btn action-priced fleet-service-stat-btn" data-plate="${truck.plate}" ${bodDis ? 'disabled' : ''}><span class="fleet-btn-pct ${m.bodyClass}">${m.bodyPercent.toFixed(0)}%</span><span class="fleet-btn-desc">${m.bodyBtnLabel}</span></button>
                    </div>
                </div>
            </div>
        `);
        wireFleetRepairButtons(card, m, serviceLocked);
        wireFleetSpawnAndSell(card, truck);
        card.find('.rename-truck-btn').on('click', function() {
            openRenameModal(truck);
        });
        root.append(card);
    });
}

// Spawn Truck (mods loaded server-side — do not put JSON in HTML attributes; it breaks clicks)
function spawnTruck(id) {
    pendingSpawnTruckId = id;
    $.post('https://aq-trucking/spawnTruck', JSON.stringify({
        id: id
    }));
}

function returnTruck() {
    $.post('https://aq-trucking/returnTruck', JSON.stringify({}));
}

// Repair body (cosmetic)
function repairTruck(plate) {
    $.post('https://aq-trucking/repairTruck', JSON.stringify({
        plate: plate
    }));
}

// Repair engine (vehicle health)
function repairEngine(plate) {
    $.post('https://aq-trucking/repairEngine', JSON.stringify({
        plate: plate
    }));
}

// Populate Jobs List
function populateJobsList() {
    const container = $('#jobsList');
    container.empty();
    
    let filteredJobs = [...deliveries];
    
    // Apply category filter
    const categoryFilter = $('#categoryFilter').val();
    if (categoryFilter !== 'all') {
        filteredJobs = filteredJobs.filter(job => job.category === categoryFilter);
    }
    
    // Apply sorting
    const sortBy = $('#sortBy').val();
    if (sortBy === 'payment') {
        filteredJobs.sort((a, b) => b.payment - a.payment);
    } else if (sortBy === 'distance') {
        filteredJobs.sort((a, b) => a.distance - b.distance);
    }
    
    filteredJobs.forEach(job => {
        const card = $(`
            <div class="job-card">
                <div class="job-info">
                    <h3>${job.name}</h3>
                    <div class="description">${job.description}</div>
                    <div class="job-details">
                        <div class="detail">
                            <span class="label">Payment</span>
                            <span class="value" style="color: #4ecca3;">$${job.payment.toLocaleString()}</span>
                        </div>
                        <div class="detail">
                            <span class="label">Distance</span>
                            <span class="value">${job.distance} km</span>
                        </div>
                        <div class="detail">
                            <span class="label">Cargo</span>
                            <span class="value">${job.category}</span>
                        </div>
                    </div>
                </div>
                <div class="job-actions">
                    <button class="start-delivery-btn" data-job-id="${job.id}">Start Delivery</button>
                </div>
            </div>
        `);
        
        // Add click handler
        card.find('.start-delivery-btn').on('click', function() {
            startDelivery($(this).data('job-id'));
        });
        
        container.append(card);
    });
}

// Start Delivery
function startDelivery(jobId) {
    $.post('https://aq-trucking/startDelivery', JSON.stringify({
        jobId: jobId
    }));
}

// Filter/Sort change handlers
$('#categoryFilter, #sortBy').on('change', function() {
    populateJobsList();
});

// ESC key to close
document.addEventListener('keydown', function(event) {
    if (event.key === 'Escape' && !$('#renameModal').hasClass('hidden')) {
        event.preventDefault();
        closeRenameModal();
        return;
    }
    if (event.key === 'Escape') {
        closeUI();
    }
});

$('#renameCancelBtn').on('click', function() {
    closeRenameModal();
});

$('#renameSaveBtn').on('click', function() {
    commitRenameFromModal(false);
});

$('#renameResetBtn').on('click', function() {
    commitRenameFromModal(true);
});

$('#renameTruckInput').on('keydown', function(event) {
    if (event.key === 'Enter') {
        event.preventDefault();
        commitRenameFromModal(false);
    } else if (event.key === 'Escape') {
        event.preventDefault();
        closeRenameModal();
    }
});