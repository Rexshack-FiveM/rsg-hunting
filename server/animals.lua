-- The animals. The server decides when, where and which animal appears, and what a dead one gives. A player's game makes and moves it.
local core, inv, people = Hunt.core, Hunt.inv, Hunt.people
local fail, notify = Hunt.fail, Hunt.notify
local animals = {}   -- [network id] = { kind, ent, wild, from, killer, quality, reported, busy, diedAt }
local pending = {}   -- [src] = the animal this player's game was asked to make
local nextAt, armed, calledAt, reportedAt, wildAt = {}, {}, {}, {}, {} -- wildAt is kept per character
local nextId = 0

local kinds, byModel, weights = {}, {}, 0
for kind, a in pairs(Config.Animals) do
    kinds[#kinds + 1] = kind
    byModel[joaat(a.model) & 0xFFFFFFFF] = kind
    weights = weights + a.chance
end
table.sort(kinds)

local function flat(a, b) return #(vector2(a.x, a.y) - vector2(b.x, b.y)) end
local function kindOf(ent) return byModel[GetEntityModel(ent) & 0xFFFFFFFF] end
local function dead(ent) return GetEntityHealth(ent) <= 0 or (GetPedCauseOfDeath(ent) or 0) ~= 0 end
local function entityOf(net)
    net = math.tointeger(net)
    if not net or net <= 0 then return end
    local ent = NetworkGetEntityFromNetworkId(net)
    if ent and ent ~= 0 and DoesEntityExist(ent) and GetEntityType(ent) == 1 then return ent, net end
end
local function living(kind)
    local n = 0
    for _, a in pairs(animals) do
        if not a.wild and not a.diedAt and (not kind or a.kind == kind) then n = n + 1 end
    end
    for _, p in pairs(pending) do if not kind or p.kind == kind then n = n + 1 end end
    return n
end

---------------------------------------------------------------- making animals
local function pickKind()
    local n = math.random() * weights
    for _, kind in ipairs(kinds) do
        n = n - Config.Animals[kind].chance
        if n < 0 then return living(kind) < Config.Animals[kind].max and kind or nil end
    end
end

-- A place at the right distance with no other player or animal close to it.
local function pickPlace(pos)
    local S, free = Config.Spawn, {}
    local others = {}
    for id in pairs(people) do
        local ped = GetPlayerPed(id)
        if ped and ped ~= 0 then others[#others + 1] = GetEntityCoords(ped) end
    end
    for _, at in ipairs(Places) do
        local gap = flat(pos, at)
        if gap >= S.min and gap <= S.max then
            local clear = true
            for _, o in ipairs(others) do if flat(o, at) < S.clear then clear = false break end end
            for _, a in pairs(animals) do if clear and DoesEntityExist(a.ent) and flat(GetEntityCoords(a.ent), at) < 30.0 then clear = false end end
            if clear then free[#free + 1] = at end
        end
    end
    return free[math.random(math.max(1, #free))]
end

-- Asks the player's game to make the animal. rsg-anticheat blocks mountain lions, so it is told about this one first.
local function order(src, kind, at, pos)
    local a = Config.Animals[kind]
    if GetResourceState('rsg-anticheat') == 'started' then
        local ok, known = pcall(function() return exports['rsg-anticheat']:PermitModel(src, a.model, at, 40.0, 20) end)
        -- Without the permit (an older rsg-anticheat) a mountain lion would ban the hunter, so it stays away.
        if not (ok and known) and kind == 'mtlion' then return false end
    end
    nextId = nextId + 1
    -- The tracks start near the hunter, on the way to the animal.
    local gap = math.max(1.0, flat(pos, at))
    local part = math.min(0.6, math.random(28, 42) / gap)
    local from = vector3(pos.x + (at.x - pos.x) * part + math.random(-8, 8), pos.y + (at.y - pos.y) * part + math.random(-8, 8), pos.z + (at.z - pos.z) * part)
    pending[src] = { id = nextId, kind = kind, at = at, from = from, till = os.time() + 20 }
    TriggerClientEvent('rsg-hunting:client:spawn', src, nextId, kind, at)
    return true
end

RegisterNetEvent('rsg-hunting:server:spawned', function(id, netId)
    local src = source
    local p = pending[src]
    if not p or p.id ~= id or p.used or os.time() > p.till then return end
    p.used = true
    CreateThread(function()
        local ent, net
        for _ = 1, 30 do
            ent, net = entityOf(netId)
            if ent then break end
            Wait(100)
        end
        if pending[src] == p then pending[src] = nil end
        if not ent or animals[net] or kindOf(ent) ~= p.kind or NetworkGetEntityOwner(ent) ~= src or flat(GetEntityCoords(ent), p.at) > 40.0 then return end
        animals[net] = { kind = p.kind, ent = ent }
        Entity(ent).state:set('hunt', { kind = p.kind, from = { x = p.from.x, y = p.from.y, z = p.from.z } }, true)
        if GetPlayerName(src) then notify(src, 'tracks', 'info', nil, L('kind_' .. p.kind)) end
    end)
end)

local function carriesWeapon(src)
    for name in pairs(Config.Weapons) do if (inv:GetItemCount(src, name) or 0) > 0 then return true end end
    return false
end

local function hunter(src, now)
    local pos = Hunt.pos(src)
    if not pos then return end
    local w = inv:GetCurrentWeapon(src)
    if w then armed[src] = { name = w.name, at = now } end
    if pending[src] then
        if now > pending[src].till then pending[src] = nil end
        return
    end
    if now < (nextAt[src] or 0) then return end
    local S, ground = Config.Spawn, false
    for _, at in ipairs(Places) do if flat(pos, at) <= S.near then ground = true break end end
    if not ground or not carriesWeapon(src) then return end
    nextAt[src] = now + math.random(S.every[1], S.every[2])
    local around = 0
    for _, a in pairs(animals) do
        if not a.wild and not a.diedAt and DoesEntityExist(a.ent) and flat(GetEntityCoords(a.ent), pos) < 250.0 then around = around + 1 end
    end
    if around >= S.around or living() >= S.total then return end
    local kind, at = pickKind(), pickPlace(pos)
    if kind and at then order(src, kind, at, pos) end
end

-- Takes away what nobody is near, and dead animals after a while.
local function clean(net, a, now, places)
    if not DoesEntityExist(a.ent) or NetworkGetNetworkIdFromEntity(a.ent) ~= net then animals[net] = nil return end
    if not a.diedAt and dead(a.ent) then a.diedAt = now end
    if a.wild then return end -- the game looks after its own
    local pos, close = GetEntityCoords(a.ent), false
    for _, p in ipairs(places) do if flat(p, pos) < Config.Spawn.far then close = true break end end
    if not close or (a.diedAt and now - a.diedAt > Config.Spawn.carcass) then
        animals[net] = nil
        DeleteEntity(a.ent)
    end
end

CreateThread(function()
    while true do
        Wait(3000)
        local now, list, places = os.time(), {}, {}
        for src in pairs(people) do list[#list + 1] = src end
        if GetResourceState('rsg-inventory') == 'started' then
            for _, src in ipairs(list) do
                local ok, err = pcall(hunter, src, now)
                if not ok then print(('^1[rsg-hunting] %s^0'):format(err)) end
            end
        end
        for _, src in ipairs(list) do
            local ped = GetPlayerPed(src)
            if ped and ped ~= 0 then places[#places + 1] = GetEntityCoords(ped) end
        end
        local nets = {}
        for net in pairs(animals) do nets[#nets + 1] = net end
        for _, net in ipairs(nets) do
            local ok, err = pcall(clean, net, animals[net], now, places)
            if not ok then print(('^1[rsg-hunting] %s^0'):format(err)) end
        end
    end
end)

---------------------------------------------------------------- kills
-- The animal behind a network id. An animal of the game itself is taken in once it is dead.
local function animalOf(net)
    local ent
    ent, net = entityOf(net)
    if not ent then return end
    local a = animals[net]
    if a and a.ent == ent then return a, net end
    if not Config.Wild.enabled or not dead(ent) then return end
    local kind, population = kindOf(ent), GetEntityPopulationType(ent)
    if not kind or population < 1 or population > 5 then return end
    a = { kind = kind, ent = ent, wild = true, diedAt = os.time() }
    animals[net] = a
    return a, net
end

-- Somebody reports the poacher. The police get the place, not the name.
local function poached(src, a)
    if a.reported or Hunt.licensed(src) then return end
    a.reported = true
    local cfg, now = Config.Poaching, os.time()
    if not cfg or now - (reportedAt[src] or 0) < cfg.cooldown then return end
    reportedAt[src] = now
    notify(src, 'poach_warn', 'warn')
    core:NotifyJob(cfg.job, { description = L('poach_alert', L('kind_' .. a.kind)), type = 'warn', icon = 'shield' })
    local pos = GetEntityCoords(a.ent)
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        local job = core:GetJob(id)
        if job and job.name == cfg.job then TriggerClientEvent('rsg-hunting:client:report', id, pos) end
    end
    Hunt.log(Config.LogPoaching, 'poaching', src, 'Hunting without a licence', 'warn', { { name = 'Animal', value = a.kind },
        { name = 'Place', value = ('%.0f, %.0f'):format(pos.x, pos.y) } })
end

local VITAL = { heart = true, head = true, neck = true }
-- Where it was hit and how often is only known to the shooter's game. It decides no more than the quality of one hide.
local function qualityOf(part, hits, weapon)
    if not Config.Weapons[weapon or ''] then return 'poor' end
    local points = VITAL[part] and 3 or part == 'torso' and 2 or 1
    if hits > 1 then points = points - 1 end
    if hits > 3 then points = points - 1 end
    return points >= 3 and 'perfect' or points == 2 and 'good' or 'poor'
end

Hunt.guarded('killed', function(src, net, part, hits)
    local a = animalOf(net)
    local ped = GetPlayerPed(src)
    if not a or a.killer or not dead(a.ent) or not ped or ped == 0 or #(GetEntityCoords(ped) - GetEntityCoords(a.ent)) > 450.0 then return false end
    hits = math.max(1, math.min(50, math.tointeger(hits) or 1))
    local w, last = inv:GetCurrentWeapon(src), armed[src]
    local weapon = w and w.name or last and os.time() - last.at < 90 and last.name or nil
    a.killer, a.diedAt = people[src].cid, a.diedAt or os.time()
    a.quality = qualityOf(type(part) == 'string' and part or '', hits, weapon)
    if weapon then poached(src, a) end -- not for an animal that ran under a car
    return { ok = true, kind = a.kind, quality = a.quality }
end)

---------------------------------------------------------------- skinning
local function reach(src, net)
    local pos = Hunt.pos(src)
    if not pos then return nil, 'err_generic' end
    local a, id = animalOf(net)
    if not a or not dead(a.ent) then return nil, 'err_taken' end
    if #(pos - GetEntityCoords(a.ent)) > Config.SkinReach + 2.5 then return nil, 'err_far' end
    if (inv:GetItemCount(src, Config.Knife) or 0) < 1 then return nil, 'err_knife' end
    if a.wild then
        local w = wildAt[people[src].cid]
        if w and os.time() - w.since < 3600 and w.n >= Config.Wild.perHour then return nil, 'err_wild' end
    end
    return a, id
end

local function peltData(a)
    local quality = a.quality or 'poor'
    return { quality = quality, label = ('%s (%s)'):format(L('item_' .. Config.Animals[a.kind].pelt), L('quality_' .. quality)) }
end

Hunt.guarded('skinBegin', function(src, net)
    local a, err = reach(src, net)
    if not a then return fail(err) end
    if a.busy and a.busy.src ~= src and GetGameTimer() - a.busy.at < Config.SkinSeconds * 1000 + 3000 then return fail('err_busy') end
    if not inv:CanCarryItem(src, Config.Animals[a.kind].pelt, 1, peltData(a)) then return fail('err_space') end
    a.busy = { src = src, at = GetGameTimer() }
    return { ok = true }
end)

Hunt.guarded('skinEnd', function(src, net)
    local a, id = reach(src, net)
    if not a then return fail(id) end
    if not a.busy or a.busy.src ~= src or GetGameTimer() - a.busy.at < Config.SkinSeconds * 1000 - 500 then return fail('err_generic') end
    local cfg, data, p = Config.Animals[a.kind], peltData(a), people[src]
    if not inv:AddItem(src, cfg.pelt, 1, data) then a.busy = nil return fail('err_space') end
    animals[id] = nil -- the hide is off: nobody can skin this one again
    local want = math.max(1, math.floor(cfg.meat * (data.quality == 'poor' and Config.PoorMeat or 1)))
    local got = 0
    while got < want and inv:AddItem(src, cfg.meatItem, 1) do got = got + 1 end
    poached(src, a)
    DeleteEntity(a.ent)
    if a.wild then
        local w = wildAt[p.cid]
        if not w or os.time() - w.since >= 3600 then w = { since = os.time(), n = 0 } wildAt[p.cid] = w end
        w.n = w.n + 1
    end
    p.animals = p.animals + 1
    if data.quality == 'perfect' then p.perfect = p.perfect + 1 end
    Hunt.save(src)
    notify(src, 'skinned', 'success', nil, data.label, got)
    if got < want then notify(src, 'skin_full', 'warn') end
    local R = Config.Reputation
    if R and Hunt.licensed(src) then
        Hunt.reputation(src, 'citizen', R.skin + (data.quality == 'perfect' and R.perfect or 0), 'job_hunting')
    elseif R then
        Hunt.reputation(src, 'citizen', R.poachCitizen, 'crime_poaching')
        Hunt.reputation(src, 'street', R.poachStreet, 'crime_poaching')
    end
    return { ok = true }
end)

---------------------------------------------------------------- the elk call
function Hunt.call(src)
    local pos = people[src] and Hunt.pos(src)
    if not pos then return end
    local now = os.time()
    if now - (calledAt[src] or 0) < Config.Call.cooldown then return notify(src, 'call_wait', 'warn') end
    calledAt[src] = now
    TriggerClientEvent('rsg-hunting:client:call', src)
    notify(src, 'called', 'info')
    for net, a in pairs(animals) do
        if a.kind == 'deer' and not a.wild and not a.diedAt and DoesEntityExist(a.ent) and flat(GetEntityCoords(a.ent), pos) <= Config.Call.range
            and math.random() < Config.Call.chance then
            local owner = NetworkGetEntityOwner(a.ent)
            if owner and owner > 0 then SetTimeout(math.random(2000, 5000), function() TriggerClientEvent('rsg-hunting:client:lured', owner, net, pos) end) end
        end
    end
end

function Hunt.forget(src)
    pending[src], nextAt[src], armed[src], calledAt[src], reportedAt[src] = nil, nil, nil, nil, nil
end

if Config.TestCommand then
    RegisterCommand(Config.TestCommand, function(src, args)
        if src == 0 or not IsPlayerAceAllowed(src, 'rsg.admin') then return end
        local kind = Config.Animals[args[1] or 'deer'] and (args[1] or 'deer')
        local pos, ped = Hunt.pos(src)
        if not kind or not pos or not people[src] then return notify(src, 'err_generic', 'error') end
        local h = math.rad(GetEntityHeading(ped))
        if not order(src, kind, vector3(pos.x - math.sin(h) * 40.0, pos.y + math.cos(h) * 40.0, pos.z), pos) then notify(src, 'err_generic', 'error') end
    end, false)
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, a in pairs(animals) do if not a.wild and DoesEntityExist(a.ent) then DeleteEntity(a.ent) end end
end)
