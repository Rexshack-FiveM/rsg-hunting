-- Tracks on the ground: from where the animal came, and every few metres it walks. A wounded animal leaves larger, darker marks.
local MAX, STEP = 70, 4.0
local shown = {}

local function add(a, x, y, z, dir, blood)
    local t = a.trail
    t[#t + 1] = { x = x, y = y, z = z, dir = dir, blood = blood }
    if #t > MAX then table.remove(t, 1) end
end

local function heading(dx, dy) return math.deg(math.atan(-dx, dy)) end

-- The way the animal took before this player saw it.
function Hunt.newTrail(a)
    a.trail = {}
    local from, to = a.hunt.from, GetEntityCoords(a.ped)
    if not from then return end
    local dx, dy, dz = to.x - from.x, to.y - from.y, to.z - from.z
    local len = math.sqrt(dx * dx + dy * dy)
    if len < STEP or len > 260.0 then return end
    local n, dir = math.min(MAX - 20, math.floor(len / STEP)), heading(dx, dy)
    for i = 0, n do
        local f = i / n
        local side = math.sin(i * 0.45 + a.net) * 3.0 * math.sin(f * math.pi) -- not a ruler-straight line
        add(a, from.x + dx * f - dy / len * side, from.y + dy * f + dx / len * side, from.z + dz * f, dir, false)
    end
end

-- Finds the ground under a mark once, when the player is close enough for it to be loaded.
local function settle(p)
    if p.ground then return true end
    local ok, z = GetGroundZFor_3dCoord(p.x, p.y, p.z + 40.0, false)
    if not ok then return false end
    p.z, p.ground = z, true
    return true
end

CreateThread(function()
    while Config.Tracks do
        local list = {}
        if next(Hunt.animals) then
            local pos = GetEntityCoords(PlayerPedId())
            for ped, a in pairs(Hunt.animals) do
                if a.trail and DoesEntityExist(ped) then
                    if not a.dead then
                        local c, last = GetEntityCoords(ped), a.trail[#a.trail]
                        local dx, dy = last and c.x - last.x or 0.0, last and c.y - last.y or STEP
                        if not last or dx * dx + dy * dy >= STEP * STEP then add(a, c.x, c.y, c.z, heading(dx, dy), a.bleeding ~= nil) end
                    end
                    if Hunt.rifle then
                        for _, p in ipairs(a.trail) do
                            local dx, dy = p.x - pos.x, p.y - pos.y
                            if dx * dx + dy * dy < Config.TrackRange * Config.TrackRange and settle(p) and math.abs(p.z - pos.z) < 20.0 then list[#list + 1] = p end
                        end
                    end
                end
            end
        end
        shown = list
        Wait(500)
    end
end)

CreateThread(function()
    while Config.Tracks do
        if #shown == 0 then
            Wait(300)
        else
            for _, p in ipairs(shown) do
                local size = p.blood and 0.45 or 0.28
                -- A flat arrow (20: chevron) that points the way the animal went.
                if p.blood then DrawMarker(20, p.x, p.y, p.z + 0.06, 0.0, 0.0, 0.0, -90.0, 0.0, p.dir, size, size, size, 184, 72, 0, 210, false, false, 2, false, nil, nil, false)
                else DrawMarker(20, p.x, p.y, p.z + 0.06, 0.0, 0.0, 0.0, -90.0, 0.0, p.dir, size, size, size, 235, 225, 200, 130, false, false, 2, false, nil, nil, false) end
            end
            Wait(0)
        end
    end
end)
