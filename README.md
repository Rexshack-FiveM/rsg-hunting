# rsg-hunting

> **For FiveM for GTA V Enhanced only.** Not tested on a live server.

Hunting for everybody: buy a licence and a rifle, stalk elk, wild boar, coyotes and mountain lions, skin them and sell the catch. No job is needed. Built from the game's own hunting (the script `hunting_ambient`): the same camp, places, animals, scent and hit areas.

## How to hunt
1. Go to the **hunting camp** (paw on the map, north-west, by the camper). The hunter sells a licence ($500 for 7 days), a hunting rifle ($2500), rounds, a knife and an elk call.
2. Walk into the marked woods with the rifle. An animal comes every now and then, and you are told when there are fresh tracks nearby.
3. Follow the arrows on the ground. Sneak, and look at the panel: the arrow shows where the wind carries your scent, the bar how alarmed the animal is. It can hear, smell and see you.
4. The **elk call** draws elk towards you. Use it, stay low and wait.
5. One shot in the heart, head or neck leaves a **perfect** hide (1.5 times the price). More shots or a bad hit make it good or poor. A wounded animal bleeds and leaves larger, orange marks.
6. Skin the animal with a knife (hold the target key, or E without rsg-target) and sell everything at the camp.

A **mountain lion** does not run. It comes for you.

## Without a licence
Shooting or skinning an animal without a licence is poaching. The police get a message and the place on their map, it costs Citizen reputation, and the hunter does not buy from you or sell you a rifle.

## Install
1. Requires rsg-core (2.18.2 for the Discord channel), rsg-inventory and oxmysql. Add `ensure rsg-hunting` to server.cfg after them.
2. **Mountain lions need rsg-anticheat 1.4.0.** It still blocks them everywhere else and lets through only the ones this resource orders. With an older rsg-anticheat they do not appear. Without rsg-anticheat they appear as normal.
3. The table and the items are made by themselves.

To try it as staff: `/hunttest deer` (or `boar`, `coyote`, `mtlion`) puts an animal 40 m in front of you.

Settings: `shared/config.lua`. Language: `setr rsg_locale "en"` (en, de, el, es, fr, ja, nl, pl, pt-br, ro).

See DOCS.md for details.

## Discord log
Uses the shared webhook system of rsg-core, channel `hunting`. Set `set rsg_webhook_hunting "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Nothing is sent until a webhook is set.
Logged: licences (`Config.LogLicence`), purchases and sales (`Config.LogSales`) and poaching (`Config.LogPoaching`).

## 1.1.0: weapons plant
When rsg-weaponplant runs, the rifle comes from the weapons plant: it can be sold out, the plant gets the money, and the serial number is registered. While nobody owns the plant, or it brings nothing for a week, the state supplies a few a day. `Config.UsePlant = false` keeps the rifle always for sale.

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store

## 1.1.1: fixes
- The wind panel knows your licence as soon as a character is loaded. After changing character it could say "no licence" for up to five minutes.

## 1.2.0: several packs at once
Rifle rounds have a − and + at the camp, so several packs can be bought in one go. The line shows the number of rounds and the total price. `Config.MaxPacks` (20) is the most packs in one purchase. The rifle, the knife and the elk call are still bought one at a time.

## License
Copyright (C) 2026 RexShack. Released under the [GNU General Public License v3.0](LICENSE) (GPLv3).
