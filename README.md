# Daniel Brimmer — FiveM / QBCore Portfolio

Custom resources I built (and co-built) for **Aquilla RolePlay**, a QBCore FiveM server.

These are **standalone resource folders** meant to show real production work: job systems, NUI UIs, server-authoritative logic, and MySQL persistence. They are **not** a full server dump.

## Featured resources

| Resource | What it shows |
|---|---|
| [aq-trucking](./aq-trucking) | Full trucking job: depot UI, owned trucks, MySQL economy, spawn-bay logic, deliveries |
| [aq-fishing](./aq-fishing) | Fishing activity with bait/rods, catch flow, and a browser minigame UI |
| [aq-scoreboard](./aq-scoreboard) | Modern F12 scoreboard: players, ping, services & businesses |
| [aq-racing](./aq-racing) | Lightweight multiplayer race host/join with checkpoints and NUI |

## Stack

- FiveM / Lua 5.4
- QBCore
- ox_lib, oxmysql (where used)
- HTML / CSS / JS NUI frontends

## What’s intentionally not here

- Paid/third-party assets (maps, phones, vehicle packs, etc.)
- Server configs, licenses, database dumps, or player data
- The rest of the live server base

## Notes for recruiters / other server owners

- Config coords and branding are Aquilla-oriented; change `config.lua` for your map.
- Dependencies are listed in each resource’s `fxmanifest.lua` / README.
- Author credit on scripts may show `MaxStorm03` (my FiveM username).

## Contact

- Daniel Brimmer — Melbourne, VIC
- Email: Danielbrimmer7890@gmail.com
