-- The camp: the licence, the shop and selling the catch. The server decides every price and checks every request.
Hunt = { core = exports['rsg-core'], inv = exports['rsg-inventory'], people = {} } -- people[src] = { cid, licence, animals, perfect, earned }
local core, inv, people = Hunt.core, Hunt.inv, Hunt.people
local busy = {}
local ready = false
local CAMP = vector3(Camp.npc.x, Camp.npc.y, Camp.npc.z)

function Hunt.fail(err) return { ok = false, err = err } end
local fail = Hunt.fail
function Hunt.notify(src, key, kind, icon, ...) core:Notify(src, { description = L(key, ...), type = kind, icon = icon or 'info' }) end
function Hunt.log(on, event, src, title, level, fields)
    if on then core:Log('hunting', event, { src = src, title = title, level = level, fields = fields }) end
end

-- Where the player is, when they are on their feet in the normal world. Otherwise nil.
function Hunt.pos(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or core:IsDead(src) ~= false or GetPlayerRoutingBucket(src) ~= 0 or GetVehiclePedIsIn(ped, false) ~= 0 then return end
    return GetEntityCoords(ped), ped
end

local function atCamp(src)
    local pos = Hunt.pos(src)
    return pos ~= nil and #(vector2(pos.x, pos.y) - vector2(CAMP.x, CAMP.y)) <= Config.Distance + 2.0 and math.abs(pos.z - CAMP.z) < 6.0
end

function Hunt.licensed(src)
    local p = people[src]
    return p ~= nil and p.licence > os.time()
end

-- Never throws: honest hunting and poaching both count in rsg-reputation when it runs.
function Hunt.reputation(src, track, points, reason)
    if not Config.Reputation or (points or 0) == 0 or GetResourceState('rsg-reputation') ~= 'started' then return end
    CreateThread(function()
        local ok, err = pcall(function() exports['rsg-reputation']:Add(src, track, points, reason) end)
        if not ok then print(('^1[rsg-hunting] reputation failed: %s^0'):format(err)) end
    end)
end

-- One request at a time for each player, and an error never leaves the player stuck.
function Hunt.guarded(name, fn)
    Callback.register(name, function(src, ...)
        if busy[src] or not people[src] then return fail('err_generic') end
        busy[src] = true
        local ok, res = pcall(fn, src, ...)
        busy[src] = nil
        if not ok then print(('^1[rsg-hunting] %s failed: %s^0'):format(name, res)) return fail('err_generic') end
        return res
    end)
end

---------------------------------------------------------------- players
local function load(src)
    local cid = core:GetCitizenId(src)
    if not cid then return end
    MySQL.insert.await('INSERT IGNORE INTO rsg_hunting (citizenid) VALUES (?)', { cid })
    local row = MySQL.single.await('SELECT licence_until, animals, perfect, earned FROM rsg_hunting WHERE citizenid = ?', { cid })
    if core:GetCitizenId(src) ~= cid then return end -- left or changed character meanwhile
    people[src] = { cid = cid, licence = tonumber(row and row.licence_until) or 0, animals = tonumber(row and row.animals) or 0,
        perfect = tonumber(row and row.perfect) or 0, earned = tonumber(row and row.earned) or 0 }
    TriggerClientEvent('rsg-hunting:client:licence', src, math.max(0, people[src].licence - os.time()))
end

function Hunt.save(src)
    local p = people[src]
    if p then MySQL.update('UPDATE rsg_hunting SET licence_until = ?, animals = ?, perfect = ?, earned = ? WHERE citizenid = ?', { p.licence, p.animals, p.perfect, p.earned, p.cid }) end
end

---------------------------------------------------------------- what the page shows
-- The pelts and the meat the player carries, with what each stack is worth.
local function catch(src)
    local list, sum = {}, 0
    local names = {}
    for name in pairs(Config.Prices) do names[#names + 1] = name end
    table.sort(names)
    local found = inv:Search(src, 'slots', names) or {}
    for _, name in ipairs(names) do
        for _, s in ipairs(found[name] or {}) do
            local quality = name:sub(1, 5) == 'pelt_' and (s.metadata and Config.Quality[s.metadata.quality] and s.metadata.quality or 'poor') or nil
            local worth = Config.Prices[name] * s.count * (quality and Config.Quality[quality] or 1)
            sum = sum + worth
            list[#list + 1] = { name = name, slot = s.slot, count = s.count, quality = quality, worth = worth }
        end
    end
    return list, sum
end

local function pay(sum) return sum > 0 and math.max(1, math.floor(Economy.Price('fare', math.floor(sum)))) or 0 end
local function licencePrice() return math.floor(Economy.Price('service', Config.Licence.price)) end
local function shopPrice(s) return math.floor(Economy.Price('shop', s.price, s.item)) end

-- How many the weapons plant has for the camp, or nil when it does not make this (or is not running).
local function plantStock(item)
    if not Config.UsePlant or GetResourceState('rsg-weaponplant') ~= 'started' then return end
    local ok, n = pcall(function() return exports['rsg-weaponplant']:Stock('hunting', item) end)
    return ok and n or nil
end

-- Things of the weapons plant are sold one at a time.
local function maxPacks(s, stock) return (s.count or 1) > 1 and not stock and Config.MaxPacks or 1 end

local function view(src)
    local p, shop = people[src], {}
    for i, s in ipairs(Config.Shop) do
        local stock = plantStock(s.item)
        shop[i] = { item = s.item, count = s.count or 1, price = shopPrice(s), licence = s.licence == true, stock = stock, max = maxPacks(s, stock) }
    end
    local list, sum = catch(src)
    for _, c in ipairs(list) do c.worth = nil end
    return { ok = true, cash = core:GetMoney(src, 'cash') or 0, licence = math.max(0, p.licence - os.time()), licencePrice = licencePrice(), days = Config.Licence.days,
        shop = shop, catch = list, total = pay(sum), animals = p.animals, perfect = p.perfect, earned = p.earned }
end

Hunt.guarded('open', function(src)
    if not atCamp(src) then return fail('err_far') end
    return view(src)
end)

Hunt.guarded('licence', function(src)
    if not atCamp(src) then return fail('err_far') end
    local p, now, price = people[src], os.time(), licencePrice()
    local till = math.max(p.licence, now) + Config.Licence.days * 86400
    if till > now + Config.Licence.maxDays * 86400 then return fail('err_licence_max') end
    if not core:RemoveMoney(src, 'cash', price, 'service:hunting_licence') then return fail('err_money') end
    Economy.Collect(price, 'service:hunting_licence')
    p.licence = till
    Hunt.save(src)
    TriggerClientEvent('rsg-hunting:client:licence', src, till - now)
    Hunt.notify(src, 'licence_bought', 'success', nil, math.ceil((till - now) / 86400))
    Hunt.log(Config.LogLicence, 'licence', src, 'Hunting licence bought', 'info', { { name = 'Paid', value = '$' .. price }, { name = 'Days', value = tostring(math.ceil((till - now) / 86400)) } })
    return view(src)
end)

Hunt.guarded('buy', function(src, i, packs)
    local s = Config.Shop[math.tointeger(i) or 0]
    if not s or not atCamp(src) then return fail('err_far') end
    if s.licence and not Hunt.licensed(src) then return fail('err_licence') end
    local stock = plantStock(s.item)
    packs = packs == nil and 1 or math.tointeger(packs)
    if not packs or packs < 1 or packs > maxPacks(s, stock) then return fail('err_generic') end
    local count, price = (s.count or 1) * packs, shopPrice(s) * packs
    if not inv:CanCarryItem(src, s.item, count) then return fail('err_space') end
    if stock then -- the weapons plant takes the money, hands it over and registers it
        local ok, why = exports['rsg-weaponplant']:Sell('hunting', src, s.item, price, 'cash')
        if not ok then return fail(why == 'stock' and 'err_stock' or why == 'space' and 'err_space' or 'err_money') end
        Hunt.notify(src, 'bought', 'success', 'money', L('item_' .. s.item), price)
        Hunt.log(Config.LogSales, 'purchase', src, 'Bought at the hunting camp', 'info', { { name = 'Item', value = s.item }, { name = 'Paid', value = '$' .. price } })
        return view(src)
    end
    if not core:RemoveMoney(src, 'cash', price, 'shop:hunting') then return fail('err_money') end
    if not inv:AddItem(src, s.item, count) then
        core:AddMoney(src, 'cash', price, 'refund:hunting')
        return fail('err_space')
    end
    Economy.Collect(price, 'shop:hunting')
    Economy.Demand(s.item, count)
    Hunt.notify(src, 'bought', 'success', 'money', L('item_' .. s.item) .. (count > 1 and ' ×' .. count or ''), price)
    Hunt.log(Config.LogSales, 'purchase', src, 'Bought at the hunting camp', 'info', { { name = 'Item', value = ('%dx %s'):format(count, s.item) }, { name = 'Paid', value = '$' .. price } })
    return view(src)
end)

Hunt.guarded('sell', function(src)
    if not atCamp(src) then return fail('err_far') end
    if not Hunt.licensed(src) then return fail('err_licence') end
    local sum, sold = 0, 0
    -- Only what really left the inventory is paid for.
    for _, c in ipairs((catch(src))) do
        if inv:RemoveItem(src, c.name, c.count, nil, c.slot) then sum, sold = sum + c.worth, sold + c.count end
    end
    if sold == 0 then return fail('err_nothing') end
    local total, p = pay(sum), people[src]
    if not core:AddMoney(src, Config.PayTo, total, 'job:hunting') then
        print(('^1[rsg-hunting] could not pay $%d to %s for %d items^0'):format(total, p.cid, sold))
        return fail('err_generic')
    end
    p.earned = p.earned + total
    Hunt.save(src)
    Hunt.notify(src, 'sold', 'success', 'money', total)
    Hunt.log(Config.LogSales, 'sale', src, 'Catch sold', 'success', { { name = 'Items', value = tostring(sold) }, { name = 'Paid', value = '$' .. total } })
    return view(src)
end)

Callback.register('licenceLeft', function(src)
    if not ready or not people[src] then return false end
    return { ok = true, left = math.max(0, people[src].licence - os.time()) }
end)

---------------------------------------------------------------- start and stop
local function items()
    for _ = 1, 60 do
        if GetResourceState('rsg-inventory') == 'started' then
            local ok, have = pcall(function() return inv:Items() end)
            if ok and type(have) == 'table' and next(have) then
                for name, def in pairs(Config.Items) do
                    if not have[name] then
                        local added, err = inv:AddItemDefinition(name, def)
                        if not added then print(('^1[rsg-hunting] item %s was not added: %s^0'):format(name, tostring(err))) end
                    end
                end
                inv:CreateUsableItem('elk_call', function(src) Hunt.call(src) end)
                return
            end
        end
        Wait(1000)
    end
    print('^1[rsg-hunting] rsg-inventory did not start: the hunting items were not added^0')
end

MySQL.ready(function()
    if Config.AutoDatabase then
        MySQL.query.await([[CREATE TABLE IF NOT EXISTS rsg_hunting (citizenid VARCHAR(20) NOT NULL PRIMARY KEY, licence_until INT UNSIGNED NOT NULL DEFAULT 0,
            animals INT UNSIGNED NOT NULL DEFAULT 0, perfect INT UNSIGNED NOT NULL DEFAULT 0, earned INT UNSIGNED NOT NULL DEFAULT 0)]])
    end
    ready = true
    for _, id in ipairs(GetPlayers()) do load(tonumber(id)) end
    items()
end)
-- A restarted rsg-inventory has forgotten the usable item.
AddEventHandler('onResourceStart', function(res)
    if res == 'rsg-inventory' and ready then CreateThread(items) end
end)

AddEventHandler('rsg-core:server:playerLoaded', function(src) if ready then load(src) end end)
local function gone(src)
    people[src], busy[src] = nil, nil
    Hunt.forget(src)
end
AddEventHandler('rsg-core:server:playerUnloaded', gone)
AddEventHandler('playerDropped', function() gone(source) end)
AddEventHandler('rsg-core:server:characterDeleted', function(cid)
    if type(cid) == 'string' then MySQL.update('DELETE FROM rsg_hunting WHERE citizenid = ?', { cid }) end
end)

exports('HasLicence', function(src) return Hunt.licensed(tonumber(src)) end)
