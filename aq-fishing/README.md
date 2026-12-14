# aq-fishing

QBCore fishing resource with rods, bait tiers, catch logic, and an HTML minigame UI.

## Features

- Rod + bait item flow
- Catch minigame (NUI)
- Configurable fish, rarities, and rewards
- Server-side validation for catches / payouts

## Dependencies

- `qb-core`
- `ps-inventory` (or adapt item checks for your inventory)
- `qb-target`
- `ox_lib`

## Install

1. Copy `aq-fishing` into your `resources` folder
2. Add required items (rods, bait, fish) to your inventory items config
3. Copy / register item images from `assets/images` as needed
4. `ensure aq-fishing`
5. Tune zones and rewards in `config.lua`
