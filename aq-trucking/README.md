# aq-trucking

QBCore trucking / delivery job system with a depot computer UI, owned trucks, MySQL accounts, and multi-bay spawn/store logic.

**Authors:** MaxStorm03 & Envy

## Features

- Depot computer NUI (job board, trucks, account balance)
- Player-owned trucks persisted in MySQL (plate, mods, fuel, engine, body)
- Multiple truck and trailer spawn bays with clearance checks
- Delivery routes / payouts handled server-side
- Configurable warehouse, garage zones, and job list

## Dependencies

- `qb-core`
- `ox_lib`
- `oxmysql`

## Install

1. Copy `aq-trucking` into your `resources` folder
2. Ensure MySQL tables are created (resource runs schema setup on start)
3. Add `ensure aq-trucking` to `server.cfg`
4. Adjust coords in `config.lua` / `joblist-config.lua` for your map

## Portfolio note

Map screenshot placeholders were removed from this public copy. Vehicle UI images remain for the truck shop display.
