-- The camp, its page, the map and the wind panel. The server decides everything that matters.
Hunt = { animals = {}, rifle = false, licence = 0 } -- animals[ped] = what this player's game knows about it (client/animals.lua)
local page, npc, camper, zone, npcTarget = false, nil, nil, nil, false
local areaBlip, panelOn = nil, false
local CAMP = vector3(Camp.npc.x, Camp.npc.y, Camp.npc.z)
local labels = LocaleTable()

function Hunt.notify(key, kind, ...) exports['rsg-core']:Notify({ description = L(key, ...), type = kind, icon = 'info' }) end
local notify = Hunt.notify

function Hunt.help(key)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(L(key))
    EndTextCommandDisplayHelp(0, false, true, -1)
end

function Hunt.loadModel(model)
    if not IsModelInCdimage(model) then return false end
    RequestModel(model)
    local till = GetGameTimer() + 5000
    while not HasModelLoaded(model) and GetGameTimer() < till do Wait(20) end
    return HasModelLoaded(model)
end

function Hunt.loadDict(dict)
    RequestAnimDict(dict)
    local till = GetGameTimer() + 2000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < till do Wait(20) end
    return HasAnimDictLoaded(dict)
end

function Hunt.useTarget() return Config.UseTarget and GetResourceState('rsg-target') == 'started' end

local function blip(b, cfg, key)
    SetBlipSprite(b, cfg.sprite)
    SetBlipColour(b, cfg.colour)
    SetBlipScale(b, cfg.scale)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(L(key))
    EndTextCommandSetBlipName(b)
end

---------------------------------------------------------------- the page
local function close()
    if not page then return end
    page = false
    SetNuiFocusKeepInput(false)
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

local function show(res)
    if type(res) ~= 'table' or not res.ok then return notify(type(res) == 'table' and res.err or 'err_generic', 'error') end
    Hunt.setLicence(res.licence)
    SendNUIMessage({ action = 'page', data = res, labels = labels })
    if page then return end
    page = true
    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(true) -- keeps push-to-talk working; every other control is off meanwhile
    CreateThread(function()
        while page do
            DisableAllControlActions(0)
            EnableControlAction(0, 249, true)
            if IsEntityDead(PlayerPedId()) or #(GetEntityCoords(PlayerPedId()) - CAMP) > Config.Distance + 4.0 then close() end
            Wait(0)
        end
    end)
end

local function open() if not page then show(Callback.await('open')) end end

RegisterNUICallback('close', function(_, cb) cb({}) close() end)
for _, name in ipairs({ 'licence', 'buy', 'sell' }) do
    RegisterNUICallback(name, function(data, cb)
        cb({})
        if page then CreateThread(function()
            local res = Callback.await(name, type(data) == 'table' and data.index or nil, type(data) == 'table' and data.count or nil)
            if page then show(res) end
            SendNUIMessage({ action = 'idle' })
        end) end
    end)
end

---------------------------------------------------------------- the licence
function Hunt.setLicence(left) Hunt.licence = GetGameTimer() + (tonumber(left) or 0) * 1000 end
function Hunt.licensed() return Hunt.licence > GetGameTimer() end
RegisterNetEvent('rsg-hunting:client:licence', Hunt.setLicence)

CreateThread(function()
    while true do
        local res = exports['rsg-core']:GetPlayerData() and Callback.await('licenceLeft')
        if res and res.ok then Hunt.setLicence(res.left) end
        Wait(res and 300000 or 5000)
    end
end)

---------------------------------------------------------------- the camp
local function targetOptions()
    return { { name = 'hunting_camp', label = L('target_camp'), icon = 'fa-solid fa-paw', distance = Config.Distance, onSelect = function() CreateThread(open) end } }
end

local function ground(x, y, z)
    local ok, g = GetGroundZFor_3dCoord(x, y, z + 2.0, false)
    return ok and math.abs(g - z) < 4.0 and g or z
end

local function removeCamp()
    if npc then
        if npcTarget and GetResourceState('rsg-target') == 'started' then exports['rsg-target']:removeLocalEntity(npc, { 'hunting_camp' }) end
        if DoesEntityExist(npc) then DeleteEntity(npc) end
    end
    if camper and DoesEntityExist(camper) then DeleteEntity(camper) end
    npc, camper, npcTarget = nil, nil, false
end

local function makeCamp()
    local at = Camp.npc
    if not npc then
        for _, name in ipairs({ Config.Npc.Model, Config.Npc.Fallback }) do
            local model = joaat(name)
            if Hunt.loadModel(model) then
                local ped = CreatePed(26, model, at.x, at.y, ground(at.x, at.y, at.z), at.w, false, false)
                SetModelAsNoLongerNeeded(model)
                if ped ~= 0 then
                    npc = ped
                    SetEntityAsMissionEntity(ped, true, true)
                    SetBlockingOfNonTemporaryEvents(ped, true)
                    SetEntityInvincible(ped, true)
                    SetPedCanRagdoll(ped, false)
                    FreezeEntityPosition(ped, true)
                    if Config.Npc.Scenario then TaskStartScenarioInPlace(ped, Config.Npc.Scenario, 0, true) end
                    break
                end
            end
        end
    end
    if Config.Camper and not camper then
        local c = Camp.camper
        local model = joaat(c.model)
        if Hunt.loadModel(model) then
            local veh = CreateVehicle(model, c.at.x, c.at.y, c.at.z, c.at.w, false, false)
            SetModelAsNoLongerNeeded(model)
            if veh ~= 0 then
                camper = veh
                SetEntityAsMissionEntity(veh, true, true)
                SetVehicleOnGroundProperly(veh)
                SetVehicleDoorsLocked(veh, 2)
                SetEntityInvincible(veh, true)
                FreezeEntityPosition(veh, true)
            end
        end
    end
end

CreateThread(function()
    if Config.Blip then
        local b = AddBlipForCoord(CAMP.x, CAMP.y, CAMP.z)
        SetBlipAsShortRange(b, true)
        blip(b, Config.Blip, 'blip_camp')
    end
    while true do
        local gap = #(GetEntityCoords(PlayerPedId()) - CAMP)
        if gap < Config.Npc.Range then
            if npc and not DoesEntityExist(npc) then npc, npcTarget = nil, false end
            if camper and not DoesEntityExist(camper) then camper = nil end
            makeCamp()
            if npc and not npcTarget and Hunt.useTarget() then
                npcTarget = true
                exports['rsg-target']:addLocalEntity(npc, targetOptions())
            elseif not npc and not zone and Hunt.useTarget() then
                zone = exports['rsg-target']:addSphereZone({ coords = CAMP + vector3(0.0, 0.0, 1.0), radius = 1.3, name = 'rsg-hunting:camp', options = targetOptions() })
            end
        elseif gap > Config.Npc.Range + 20.0 and (npc or camper) then
            removeCamp()
        end
        Wait(1000)
    end
end)

-- A restarted rsg-target has forgotten everything; the loop above adds it again.
AddEventHandler('onClientResourceStart', function(res)
    if res == 'rsg-target' then zone, npcTarget = nil, false end
end)

CreateThread(function()
    while true do
        local wait = 1000
        if not Hunt.useTarget() and not page then
            local gap = #(GetEntityCoords(PlayerPedId()) - CAMP)
            if gap < 15.0 then
                wait = 0
                if gap < Config.Distance and not IsPedInAnyVehicle(PlayerPedId(), false) then
                    Hunt.help('prompt_camp')
                    if IsControlJustPressed(0, 38) then open() end
                end
            end
        end
        Wait(wait)
    end
end)

---------------------------------------------------------------- the wind panel and the hunting ground on the map
-- True while a hunting weapon is in hand.
local function rifleInHand()
    if GetResourceState('rsg-inventory') ~= 'started' then return false end
    local ok, w = pcall(function() return exports['rsg-inventory']:GetCurrentWeapon() end)
    return ok and w ~= nil and Config.Weapons[w.name] == true
end

local function setArea(on)
    if on and not areaBlip and Config.AreaBlip then
        areaBlip = AddBlipForRadius(Camp.centre.x, Camp.centre.y, Camp.centre.z, Camp.radius)
        SetBlipColour(areaBlip, Config.AreaBlip.colour)
        SetBlipAlpha(areaBlip, Config.AreaBlip.alpha)
    elseif not on and areaBlip then
        RemoveBlip(areaBlip)
        areaBlip = nil
    end
end

CreateThread(function()
    while true do
        local ped = PlayerPedId()
        Hunt.rifle = rifleInHand() and not IsEntityDead(ped)
        setArea(Hunt.rifle)
        local on = Hunt.rifle and not page and not IsPauseMenuActive() and not IsPedInAnyVehicle(ped, false)
        if on then
            local w = GetWindDirection()
            local speed = GetWindSpeed()
            local still = speed < 0.3 or (math.abs(w.x) < 0.01 and math.abs(w.y) < 0.01)
            -- The arrow shows where the scent goes, seen from the camera: up is straight ahead.
            local angle = not still and (GetGameplayCamRot(2).z - GetHeadingFromVector_2d(w.x, w.y)) % 360.0 or nil
            local a = Hunt.nearest and Hunt.nearest()
            SendNUIMessage({ action = 'panel', position = Config.Panel, angle = angle, speed = math.floor(speed * 10) / 10, licence = Hunt.licensed(),
                level = a and math.min(1.0, a.level) or nil, spooked = a and a.spooked or false, why = a and a.why or nil, kind = a and a.kind or nil, labels = not panelOn and labels or nil })
        elseif panelOn then
            SendNUIMessage({ action = 'hide' })
        end
        panelOn = on
        Wait(on and 200 or 700)
    end
end)

-- For the police: where somebody hunts without a licence.
RegisterNetEvent('rsg-hunting:client:report', function(pos)
    if not Config.Poaching then return end
    local b = AddBlipForCoord(pos.x, pos.y, pos.z)
    blip(b, { sprite = 161, colour = 47, scale = 1.0 }, 'blip_poach')
    SetTimeout(Config.Poaching.blipSeconds * 1000, function() if DoesBlipExist(b) then RemoveBlip(b) end end)
end)

AddEventHandler('rsg-core:client:dataChanged', function(data)
    if data then return end
    Hunt.licence = 0
    close()
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    close()
    setArea(false)
    if zone and GetResourceState('rsg-target') == 'started' then exports['rsg-target']:removeZone(zone) end
    removeCamp()
end)

exports('IsHunting', function() return Hunt.rifle end)
