# rsg-hunting documentation

> **For FiveM for GTA V Enhanced only.** Nothing here has been tested in game.

## Overview
The server decides when, where and which animal appears, what a carcass gives, and every price. A player's game makes the animal, moves it and works out what it notices.

## Requirements
rsg-core, rsg-inventory, oxmysql. Optional: rsg-target (without it a prompt and the E key), rsg-economy, rsg-reputation, rsg-anticheat (1.4.0 for mountain lions), rsg-police (the message goes to everybody working the job `police`).

## Animals
| Kind | Chance | At once | Hide | Meat (1 kg portions) |
|---|---|---|---|---|
| `deer` (elk) | 45 | 20 | $55 | 6 at $8 |
| `boar` | 27 | 12 | $45 | 4 at $7 |
| `coyote` | 20 | 10 | $40 | 1 at $4 |
| `mtlion` | 8 | 2 | $130 | 3 at $7 |

- They come for players who are on foot, carry a weapon from `Config.Weapons` and are near one of the places in `shared/locations.lua`: every 35 to 75 seconds while fewer than 3 are within 250 m, 80 to 190 m away, and never within 60 m of another player.
- An animal with no player within 320 m is taken away. A carcass stays 15 minutes.
- Animals the game itself puts in the world (`Config.Wild`) can be skinned too, 8 an hour for each character. They behave as the game makes them: no tracks and no panel. The game's own mountain lions stay blocked by rsg-anticheat.

## Senses
Checked four times a second against each player (`Config.Senses`, metres). Alarm builds up, and falls again when nothing is noticed.
- Always noticed within 8.25 m (4 m sneaking).
- Heard: walking 15, running 30, sprinting 45, sneaking 5, in a vehicle 70, a shot 160 (50 with a suppressor).
- Smelled: up to 40 m down the wind. No scent without wind. The wind comes from the game's weather.
- Seen: 45 m in front of it with a clear view (18 m sneaking).

A scared animal flees and calms down after `calmAfter` seconds. A mountain lion attacks instead.

## Quality
3 points for a heart, head or neck hit, 2 for the body, 1 for legs and rear. The best hit counts. Minus 1 for a second hit and minus 1 more from the fourth. 3 is perfect (1.5 times the hide price), 2 good (1), 1 or less poor (0.5, and half the meat). Any other weapon than those in `Config.Weapons` is always poor.

The hit area and the number of hits are only known to the shooter's game, so a cheater could claim perfect hides. That is worth at most half a hide more for each animal; the server itself checks that the animal is real, dead, close and not taken yet, and how fast animals appear.

## Money
With the default settings an animal shot perfectly is worth about $110 on average. Sales use rsg-economy's `fare` multiplier (`job:hunting`), the camp's shop the `shop` multiplier and tax (`shop:hunting`), and the licence the `service` multiplier and tax (`service:hunting_licence`).

## Items
Added to rsg-inventory when they are missing (`Config.Items`), or with `rsg-inventory/sql/add-hunting.sql`.
| Item | Weight |
|---|---|
| `weapon_huntingrifle` (the game's sniper rifle with scope) | 6500 g |
| `ammo_rifle` | 25 g |
| `elk_call` | 100 g |
| `pelt_deer`, `pelt_boar`, `pelt_coyote`, `pelt_mtlion` | 4000, 3500, 1200, 4500 g |
| `meat_deer`, `meat_boar`, `meat_coyote`, `meat_mtlion` | 1000 g each |

The quality of a hide is in its metadata (`quality`), so hides of different quality do not stack. Images: put `<item>.webp` in `rsg-inventory/html/images`.

## Mountain lions and rsg-anticheat
`a_c_mtlion` stays in `BlockedModels`. Just before the server orders one, it calls `exports['rsg-anticheat']:PermitModel(src, 'a_c_mtlion', coords, 40.0, 20)`: that player may make one, once, at that place, within 20 seconds. Any other mountain lion made by a player's game is still an instant ban.

## Reputation
`Config.Reputation`: 1 Citizen point for an animal skinned with a licence and 1 more for a perfect hide (`job_hunting`). Without a licence: 2 Citizen points off and 1 Street point (`crime_poaching`).

## Exports
- Server: `HasLicence(src)` is true with a valid licence.
- Client: `IsHunting()` is true while a hunting weapon is in hand.

## Database
`rsg_hunting`: `citizenid`, `licence_until` (unix time), `animals`, `perfect`, `earned`. The row goes with a deleted character.

## Commands
`/hunttest [deer|boar|coyote|mtlion]` (`rsg.admin`): an animal 40 m ahead. `Config.TestCommand = false` removes it.

## Discord log
Channel `hunting`: `set rsg_webhook_hunting "<url>"`. Events: `licence`, `purchase`, `sale`, `poaching`. Switches: `Config.LogLicence`, `Config.LogSales`, `Config.LogPoaching`.

## To check in game
The spot of the hunter next to the camper, the direction of the track arrows, the sound of the elk call, how fast animals notice you, and whether a mountain lion is a fair fight.

## 1.1.0: weapons plant
When rsg-weaponplant runs, the rifle comes from the weapons plant: it can be sold out, the plant gets the money, and the serial number is registered. While nobody owns the plant, or it brings nothing for a week, the state supplies a few a day. `Config.UsePlant = false` keeps the rifle always for sale.

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store

## 1.1.1: fixes
- The wind panel knows your licence as soon as a character is loaded. After changing character it could say "no licence" for up to five minutes.

## 1.2.0: several packs at once
Rifle rounds have a − and + at the camp, so several packs can be bought in one go. The line shows the number of rounds and the total price. `Config.MaxPacks` (20) is the most packs in one purchase. The rifle, the knife and the elk call are still bought one at a time.
