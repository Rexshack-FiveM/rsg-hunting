-- The animals near this player: what they notice of this player, how they react, wounds, kills and skinning.
-- Every player's game only looks after its own player, and takes over an animal when that animal reacts to them.
local animals = Hunt.animals
local kinds, models = {}, {}
for kind, a in pairs(Config.Animals) do
    kinds[joaat(a.model) & 0xFFFFFFFF] = kind
    models[#models + 1] = a.model
end

-- The bones as the game's own hunting groups them.
local PARTS = {}
for part, list in pairs({
    head = { 31086, 65079 }, neck = { 39317, 24532 }, heart = { 45509, 40269, 24818, 24816, 64729, 10706 },
    legs = { 61163, 26610, 4089, 18905, 37709, 36029, 28252, 58866, 64016, 57005, 7966, 6286, 63931, 14201, 2108, 7531, 2718, 65245, 36864, 52301, 20781, 45631, 38142, 35502 },
    rear = { 11816, 58271, 51826, 839, 840, 841, 842, 843 },
}) do for _, bone in ipairs(list) do PARTS[bone] = part end end
local RANK = { heart = 4, head = 4, neck = 4, torso = 3, legs = 2, rear = 1 }

local S = Config.Senses
local skinning = false

local function control(ped)
    if NetworkHasControlOfEntity(ped) then return true end
    NetworkRequestControlOfEntity(ped)
    return false
end

---------------------------------------------------------------- making an animal
RegisterNetEvent('rsg-hunting:client:spawn', function(id, kind, at)
    local cfg = Config.Animals[kind]
    local model = cfg and joaat(cfg.model)
    if not cfg or not Hunt.loadModel(model) then return end
    local ok, z = GetGroundZFor_3dCoord(at.x, at.y, at.z + 5.0, false)
    local ped = CreatePed(28, model, at.x, at.y, ok and math.abs(z - at.z) < 12.0 and z or at.z, math.random(0, 359) + 0.0, true, true)
    SetModelAsNoLongerNeeded(model)
    if ped == 0 then return end
    SetEntityAsMissionEntity(ped, true, true)
    SetEntityLoadCollisionFlag(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    TaskWanderStandard(ped, 10.0, 10)
    local till = GetGameTimer() + 3000
    while DoesEntityExist(ped) and not NetworkGetEntityIsNetworked(ped) and GetGameTimer() < till do Wait(50) end
    if not DoesEntityExist(ped) or not NetworkGetEntityIsNetworked(ped) then
        if DoesEntityExist(ped) then DeleteEntity(ped) end
        return
    end
    TriggerServerEvent('rsg-hunting:server:spawned', id, NetworkGetNetworkIdFromEntity(ped))
end)

---------------------------------------------------------------- which animals are near
local function scan()
    local pos, now, seen = GetEntityCoords(PlayerPedId()), GetGameTimer(), {}
    for _, ped in ipairs(GetGamePool('CPed')) do
        local kind = kinds[GetEntityModel(ped) & 0xFFFFFFFF]
        if kind and not IsPedAPlayer(ped) and NetworkGetEntityIsNetworked(ped) and #(GetEntityCoords(ped) - pos) < 350.0 then
            local net = NetworkGetNetworkIdFromEntity(ped)
            seen[ped] = true
            local a = animals[ped]
            if not a or a.net ~= net then
                a = { ped = ped, net = net, kind = kind, level = 0.0, hits = 0, health = GetEntityHealth(ped), grazeAt = now + math.random(5000, 15000) }
                a.dead = IsPedDeadOrDying(ped, true)
                animals[ped] = a
            end
            if not a.hunt then
                a.hunt = Entity(ped).state.hunt
                if a.hunt and Hunt.newTrail then Hunt.newTrail(a) end
            end
        end
    end
    for ped in pairs(animals) do if not seen[ped] then animals[ped] = nil end end
end

-- The animal the panel is about: the most alarmed one close by.
function Hunt.nearest()
    local pos, best, score = GetEntityCoords(PlayerPedId()), nil, nil
    for ped, a in pairs(animals) do
        if a.hunt and not a.dead and DoesEntityExist(ped) then
            local gap = #(GetEntityCoords(ped) - pos)
            local s = a.level * 100.0 - gap * 0.2
            if gap < 130.0 and (not score or s > score) then best, score = a, s end
        end
    end
    return best
end

---------------------------------------------------------------- senses
local function noise(me)
    if IsPedInAnyVehicle(me, false) then return S.vehicle end
    if IsPedSprinting(me) then return S.sprint end
    if IsPedRunning(me) then return S.run end
    if GetPedStealthMovement(me) then return GetEntitySpeed(me) > 0.3 and S.sneak or 0.0 end
    return IsPedWalking(me) and S.walk or 2.0
end

-- How much an animal notices in one look (four a second) and through what.
local function sense(a, me, pos, loud, wind, windy)
    local at = GetEntityCoords(a.ped)
    local gap = #(at - pos)
    if gap > 130.0 then return 0.0 end
    local sneaking = GetPedStealthMovement(me)
    if gap < (sneaking and S.closeSneak or S.close) then return 1.0, 'heard' end
    local rate, why = 0.0, nil
    if gap < loud then rate, why = 0.08 + 0.3 * (1.0 - gap / loud), 'heard' end
    local dx, dy = at.x - pos.x, at.y - pos.y
    local flat = math.max(0.1, math.sqrt(dx * dx + dy * dy))
    -- Down the wind from the hunter: it smells them.
    if windy and gap < S.scent and (wind.x * dx + wind.y * dy) / flat > 0.8 then
        rate = rate + 0.15
        why = why or 'smelled'
    end
    local reach = sneaking and S.sightSneak or S.sight
    if gap < reach then
        local f = GetEntityForwardVector(a.ped)
        if (f.x * -dx + f.y * -dy) / flat > 0.4 and HasEntityClearLosToEntity(a.ped, me, 17) then
            rate = rate + 0.06 + 0.2 * (1.0 - gap / reach)
            why = 'saw'
        end
    end
    return rate, why
end

local function react(a, me)
    if not control(a.ped) then return false end -- tried again at the next look
    ClearPedTasks(a.ped)
    SetBlockingOfNonTemporaryEvents(a.ped, true)
    a.spooked, a.spookedAt, a.busy = true, GetGameTimer(), nil
    if Config.Animals[a.kind].attacks then
        SetPedFleeAttributes(a.ped, 0, false)
        SetPedCombatAttributes(a.ped, 46, true) -- fights whatever the other side carries
        SetPedCombatAttributes(a.ped, 5, true)
        TaskCombatPed(a.ped, me, 0, 16)
        if not a.warned then a.warned = true Hunt.notify('lion_warn', 'warn') end
    else
        TaskSmartFleePed(a.ped, me, 500.0, -1, false, false)
    end
    return true
end

-- What a calm animal does between two scares.
local function calm(a, now)
    if now < a.grazeAt or (a.busy and now < a.busy) or not NetworkHasControlOfEntity(a.ped) then return end
    a.grazeAt, a.busy = now + math.random(20000, 45000), nil
    if math.random() < 0.5 then TaskStartScenarioInPlace(a.ped, Config.Animals[a.kind].graze, 0, true)
    else ClearPedTasks(a.ped) TaskWanderStandard(a.ped, 10.0, 10) end
end

local function think(now)
    local me = PlayerPedId()
    if IsEntityDead(me) then return end
    local pos, loud = GetEntityCoords(me), noise(me)
    local wind = GetWindDirection()
    local len = math.sqrt(wind.x * wind.x + wind.y * wind.y)
    local windy = len > 0.01 and GetWindSpeed() >= 0.3
    if windy then wind = vector2(wind.x / len, wind.y / len) end
    for ped, a in pairs(animals) do
        if a.hunt and not a.dead and DoesEntityExist(ped) then
            if a.spooked then
                local gap = #(GetEntityCoords(ped) - pos)
                if now - a.spookedAt > S.calmAfter * 1000 and not a.bleeding and (gap > 90.0 or not Config.Animals[a.kind].attacks) then
                    a.spooked, a.level, a.why, a.grazeAt = false, 0.0, nil, now
                elseif Config.Animals[a.kind].attacks and gap < 60.0 and NetworkHasControlOfEntity(ped) and not IsPedInCombat(ped, me) then
                    TaskCombatPed(ped, me, 0, 16)
                end
            else
                local rate, why = sense(a, me, pos, loud, wind, windy)
                if rate > 0.0 then a.level, a.why = math.min(1.0, a.level + rate), why or a.why
                elseif a.level < 1.0 then a.level = math.max(0.0, a.level - 0.02) end -- a shot sets it to 1 by itself
                if a.level >= 1.0 then react(a, me) else calm(a, now) end
            end
        end
    end
end

-- A shot scares everything in earshot.
local function shot(me)
    local pos = GetEntityCoords(me)
    local range = IsPedCurrentWeaponSilenced(me) and S.shotSilenced or S.shot
    for ped, a in pairs(animals) do
        if a.hunt and not a.dead and not a.spooked and DoesEntityExist(ped) and #(GetEntityCoords(ped) - pos) < range then a.level, a.why = 1.0, 'heard' end
    end
end

---------------------------------------------------------------- hits and kills
local function report(a)
    CreateThread(function()
        for _ = 1, 5 do
            local res = Callback.await('killed', a.net, a.part, a.hits)
            if res and res.ok then return Hunt.notify('killed', 'success', L('kind_' .. res.kind), L('quality_' .. res.quality)) end
            Wait(700) -- the server may not have heard of it yet
        end
    end)
end

local function wounds(me, now)
    for ped, a in pairs(animals) do
        if not a.dead and DoesEntityExist(ped) then
            local health, over = GetEntityHealth(ped), IsPedDeadOrDying(ped, true)
            if (health < a.health or over) and HasEntityBeenDamagedByEntity(ped, me, true) then
                local ok, bone = GetPedLastDamageBone(ped)
                local part = ok and PARTS[bone] or 'torso'
                a.hits = a.hits + 1
                if not a.part or RANK[part] > RANK[a.part] then a.part = part end -- the best shot counts, more shots cost quality
                ClearEntityLastDamageEntity(ped)
                if a.hunt and not over then
                    a.bleeding = Config.Bleed[RANK[part] >= 3 and 'vital' or 'other']
                    a.level, a.why = 1.0, 'heard'
                    a.spooked = false -- reacts at once, also when it was running already
                end
            end
            a.health = health
            if over then
                a.dead = true
                if a.hits > 0 then report(a) end
            elseif a.bleeding and now >= (a.bleedAt or 0) then
                a.bleedAt = now + 1000
                if control(ped) then
                    a.health = math.max(0, health - a.bleeding)
                    SetEntityHealth(ped, a.health)
                end
            end
        end
    end
end

CreateThread(function()
    local scanAt, thinkAt, ammo = 0, 0, 0
    while true do
        local now = GetGameTimer()
        if now >= scanAt then scanAt = now + 1000 scan() end
        if next(animals) then
            local me = PlayerPedId()
            local left = GetAmmoInPedWeapon(me, GetSelectedPedWeapon(me))
            if left < ammo and IsPedArmed(me, 4) then shot(me) end
            ammo = left
            wounds(me, now)
            if now >= thinkAt then thinkAt = now + 250 think(now) end
            Wait(50)
        else
            Wait(500)
        end
    end
end)

---------------------------------------------------------------- the elk call
RegisterNetEvent('rsg-hunting:client:call', function()
    local me = PlayerPedId()
    local bank, till = false, GetGameTimer() + 1500
    repeat
        bank = RequestMissionAudioBank('SCRIPT\\HUNTING_2_ELK_CALLS', false, -1)
        if not bank then Wait(50) end
    until bank or GetGameTimer() > till
    if Hunt.loadDict('mp_player_inteat@burger') then TaskPlayAnim(me, 'mp_player_inteat@burger', 'mp_player_int_eat_burger', 4.0, -4.0, 2500, 49, 0.0, false, false, false) end
    PlaySoundFromEntity(-1, 'PLAYER_CALLS_ELK_MASTER', me, 0, true, 0)
end)

RegisterNetEvent('rsg-hunting:client:lured', function(net, pos)
    if not NetworkDoesNetworkIdExist(net) then return end
    local ped = NetworkGetEntityFromNetworkId(net)
    local a = animals[ped]
    if not a or a.dead or a.spooked or not control(ped) then return end
    a.busy = GetGameTimer() + 60000
    a.grazeAt = a.busy
    ClearPedTasks(ped)
    TaskFollowNavMeshToCoord(ped, pos.x + math.random(-15, 15), pos.y + math.random(-15, 15), pos.z, 1.0, 60000, 12.0, 0, 0.0)
    PlaySoundFromEntity(-1, 'ELK_BREY_MASTER', ped, 0, true, 0)
end)

---------------------------------------------------------------- skinning
local function carcass(ped)
    return not skinning and ped and ped ~= 0 and DoesEntityExist(ped) and NetworkGetEntityIsNetworked(ped) and IsPedDeadOrDying(ped, true)
        and not IsPedAPlayer(ped) and kinds[GetEntityModel(ped) & 0xFFFFFFFF] ~= nil
end

local function skin(ped)
    if not carcass(ped) then return end
    local me, net = PlayerPedId(), NetworkGetNetworkIdFromEntity(ped)
    if IsPedInAnyVehicle(me, false) or IsEntityDead(me) then return end
    skinning = true
    local res = Callback.await('skinBegin', net)
    if not res or not res.ok then
        skinning = false
        return Hunt.notify(res and res.err or 'err_generic', 'error')
    end
    TaskTurnPedToFaceEntity(me, ped, 600)
    Wait(600)
    local dict, length = 'amb@medic@standing@tendtodead@idle_a', Config.SkinSeconds * 1000
    if Hunt.loadDict(dict) then TaskPlayAnim(me, dict, 'idle_a', 4.0, -4.0, -1, 1, 0.0, false, false, false) end
    local start, ok = GetGameTimer(), true
    SendNUIMessage({ action = 'progress', label = L('skinning'), time = length })
    while GetGameTimer() - start < length do
        Wait(0)
        DisableControlAction(0, 24, true)
        DisableControlAction(0, 25, true)
        for _, c in ipairs({ 30, 31, 32, 33, 34, 35 }) do DisableControlAction(0, c, true) end
        if IsControlJustPressed(0, 73) or IsDisabledControlJustPressed(0, 73) or IsEntityDead(me) or IsPedRagdoll(me) or not DoesEntityExist(ped)
            or #(GetEntityCoords(me) - GetEntityCoords(ped)) > Config.SkinReach + 2.0 then ok = false break end
    end
    SendNUIMessage({ action = 'progress' })
    StopAnimTask(me, dict, 'idle_a', 2.0)
    RemoveAnimDict(dict)
    if ok then
        res = Callback.await('skinEnd', net)
        if not res or not res.ok then Hunt.notify(res and res.err or 'err_generic', 'error') end
    end
    skinning = false
end

local added = false
local function addTargets()
    if added or not Hunt.useTarget() then return end
    added = true
    exports['rsg-target']:addModel(models, { { name = 'hunting_skin', label = L('target_skin'), icon = 'fa-solid fa-paw', distance = Config.SkinReach,
        canInteract = function(ped) return carcass(ped) end, onSelect = function(d) CreateThread(function() skin(d.entity) end) end } })
end
AddEventHandler('onClientResourceStart', function(res) if res == 'rsg-target' then added = false end end)

CreateThread(function()
    while true do
        addTargets()
        local wait = 1000
        if not Hunt.useTarget() and not skinning then
            local me = PlayerPedId()
            local pos = GetEntityCoords(me)
            for ped, a in pairs(animals) do
                if a.dead and carcass(ped) and #(GetEntityCoords(ped) - pos) < Config.SkinReach and not IsPedInAnyVehicle(me, false) then
                    wait = 0
                    Hunt.help('prompt_skin')
                    if IsControlJustPressed(0, 38) then CreateThread(function() skin(ped) end) end
                    break
                end
            end
        end
        Wait(wait)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if added and GetResourceState('rsg-target') == 'started' then exports['rsg-target']:removeModel(models, { 'hunting_skin' }) end
    ReleaseNamedScriptAudioBank('SCRIPT\\HUNTING_2_ELK_CALLS')
end)
