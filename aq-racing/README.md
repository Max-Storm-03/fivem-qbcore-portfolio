# aq-racing

Lightweight multiplayer racing: host a race, set laps, join, countdown, and drive checkpoint tracks with a simple NUI.

## Features

- Host / join / start / leave commands
- Configurable tracks and checkpoints
- Lap counting and race flow
- Small HTML/CSS/JS overlay

## Dependencies

- `ox_lib`
- `oxmysql` (listed in manifest; used if race persistence is enabled in your build)
- QBCore-friendly server environment

## Install

1. Copy `aq-racing` into your `resources` folder
2. Edit tracks in `config.lua`
3. `ensure aq-racing`
