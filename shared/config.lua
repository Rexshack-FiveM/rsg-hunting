Config = {}

Config.AutoDatabase = true   -- create the table on start (sql/rsg-hunting.sql stays available for a manual import)
Config.UseTarget = true      -- rsg-target for the hunter and the animals; without it a marker and the E key are used
Config.Distance = 3.0        -- metres from the hunter at the camp
Config.Npc = { Model = 'ig_hunter', Fallback = 'a_m_m_hillbilly_01', Scenario = 'WORLD_HUMAN_SMOKING', Range = 60.0 }
Config.Camper = true         -- the parked camper at the camp, seen by each player for themselves
Config.Blip = { sprite = 141, colour = 47, scale = 0.8 }  -- the camp (false for none)
Config.AreaBlip = { colour = 47, alpha = 60 }             -- the hunting ground, only drawn while carrying a rifle (false for none)

-- The licence. Days are real days. Renewing early adds to what is left.
Config.Licence = { price = 500, days = 7, maxDays = 28 }

-- The rifle comes from the weapons plant when rsg-weaponplant runs: it can be sold out, and the plant gets the money. false: always for sale.
Config.UsePlant = true

-- Sold by the hunter. licence = true: only with a valid licence.
Config.MaxPacks = 20 -- things sold in packs (count above 1): how many packs a player can buy at once
Config.Shop = {
    { item = 'weapon_huntingrifle', price = 2500, licence = true },
    { item = 'ammo_rifle', price = 60, count = 10, licence = true },
    { item = 'weapon_knife', price = 200 },
    { item = 'elk_call', price = 75 },
}

Config.Weapons = { weapon_huntingrifle = true } -- hunting weapons. Anything else always leaves a poor hide
Config.Knife = 'weapon_knife'                    -- needed to skin an animal (it is not used up)

-- The animals. chance is a weight, meat the number of portions, max how many may be alive at once in the whole hunting ground.
-- attacks: goes for the hunter instead of running away.
Config.Animals = {
    deer   = { model = 'a_c_deer',   chance = 45, max = 20, meat = 6, pelt = 'pelt_deer',   meatItem = 'meat_deer',   graze = 'WORLD_DEER_GRAZING' },
    boar   = { model = 'a_c_boar',   chance = 27, max = 12, meat = 4, pelt = 'pelt_boar',   meatItem = 'meat_boar',   graze = 'WORLD_BOAR_GRAZING' },
    coyote = { model = 'a_c_coyote', chance = 20, max = 10, meat = 1, pelt = 'pelt_coyote', meatItem = 'meat_coyote', graze = 'WORLD_COYOTE_WANDER' },
    mtlion = { model = 'a_c_mtlion', chance = 8,  max = 2,  meat = 3, pelt = 'pelt_mtlion', meatItem = 'meat_mtlion', graze = 'WORLD_MOUNTAIN_LION_WANDER', attacks = true },
}

-- What the hunter pays, before the quality of the hide. rsg-economy's fare multiplier is applied on top.
Config.Prices = {
    pelt_deer = 55, pelt_boar = 45, pelt_coyote = 40, pelt_mtlion = 130,
    meat_deer = 8, meat_boar = 7, meat_coyote = 4, meat_mtlion = 7,
}
Config.Quality = { perfect = 1.5, good = 1.0, poor = 0.5 } -- times the price of the hide
Config.PoorMeat = 0.5        -- a badly shot animal gives this part of its meat
Config.PayTo = 'cash'        -- 'cash' or 'bank'

-- Item definitions, added to rsg-inventory when they are missing. Weights in grams.
Config.Items = {
    weapon_huntingrifle = { label = 'Hunting rifle', weight = 6500, stack = 1, description = 'A bolt-action rifle with a scope. For hunting.', weapon = { hash = 'WEAPON_SNIPERRIFLE', ammo = 'ammo_rifle', clip = 5, wear = 0.2 } },
    ammo_rifle  = { label = '7.62 mm rounds', weight = 25, stack = 100, description = 'Rifle ammunition.' },
    elk_call    = { label = 'Elk call', weight = 100, stack = 1, description = 'Blow it and wait. Elk nearby may come and look.', close = true },
    pelt_deer   = { label = 'Elk pelt', weight = 4000, stack = 5 },
    pelt_boar   = { label = 'Boar hide', weight = 3500, stack = 5 },
    pelt_coyote = { label = 'Coyote pelt', weight = 1200, stack = 10 },
    pelt_mtlion = { label = 'Mountain lion pelt', weight = 4500, stack = 5 },
    meat_deer   = { label = 'Venison', weight = 1000, stack = 20 },
    meat_boar   = { label = 'Boar meat', weight = 1000, stack = 20 },
    meat_coyote = { label = 'Coyote meat', weight = 1000, stack = 20 },
    meat_mtlion = { label = 'Mountain lion meat', weight = 1000, stack = 20 },
}

-- When animals appear. They come for players who carry a hunting weapon on foot in the hunting ground.
Config.Spawn = {
    near = 220.0,            -- metres from one of the places in shared/locations.lua that count as hunting ground
    min = 80.0, max = 190.0, -- metres from the hunter
    clear = 60.0,            -- no other player this close to the place
    around = 3,              -- living animals within 250 m of the hunter before no more come
    total = 40,              -- living animals in the whole hunting ground
    every = { 35, 75 },      -- seconds between two animals for the same hunter
    far = 320.0,             -- an animal with no player this close is taken away
    carcass = 900,           -- seconds a dead animal stays
}
Config.Wild = { enabled = true, perHour = 8 } -- animals the game itself puts in the world can be skinned too; each hunter this many an hour

-- What animals notice, in metres. The scent and close distances are those of the game's own hunting.
Config.Senses = {
    close = 8.25,            -- always noticed, unless sneaking
    closeSneak = 4.0,
    vehicle = 70.0, sprint = 45.0, run = 30.0, walk = 15.0, sneak = 5.0, -- how far you are heard
    scent = 40.0,            -- how far down the wind you are smelled
    sight = 45.0, sightSneak = 18.0,
    shot = 160.0, shotSilenced = 50.0,
    calmAfter = 45,          -- seconds before an animal that got away calms down
}
Config.Bleed = { vital = 8, other = 3 } -- health a wounded animal loses each second

Config.Call = { cooldown = 25, range = 180.0, chance = 0.8 } -- the elk call

Config.Tracks = true         -- show the tracks of animals on the ground while the rifle is in hand
Config.TrackRange = 22.0
Config.Panel = 'right'       -- the wind panel: 'right', 'left' or 'top'

Config.SkinSeconds = 8
Config.SkinReach = 3.0

-- Hunting without a licence.
Config.Poaching = { job = 'police', cooldown = 120, blipSeconds = 120 } -- cooldown: seconds between two reports about the same player. false: nobody is told

-- Reputation (needs rsg-reputation; its daily limits apply). false for none.
Config.Reputation = { skin = 1, perfect = 1, poachCitizen = -2, poachStreet = 1 }

Config.TestCommand = 'hunttest' -- staff (rsg.admin): /hunttest [deer|boar|coyote|mtlion] puts an animal 40 m ahead (false for none)

-- Discord log (rsg-core webhook channel "hunting").
Config.LogLicence = true
Config.LogSales = true
Config.LogPoaching = true
