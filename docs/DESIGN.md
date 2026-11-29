# Design notes

## The pitch

A cozy co-op side game for two friends playing Path of Exile 2 at a LAN party.
Together you build one shared stronghold over the launch weekend, and everything you find in PoE2
is what it's made of. Inspired by the 1.0 league, Conquerors of Wraeclast: armies, fortresses, sieges.

## Ground rules

- **Two players, side by side, one shared stronghold.** Pure co-op. No race, no deaths, no competition.
- **One key is the only link to PoE2.** Hover an item in PoE2, press Ctrl+B, and it lands in the stronghold.
  Nothing else in the game asks for your attention or time.
- **Glanceable.** Nothing needs a click to keep going. Check in during a loading screen or in town.
- **Not a second PoE.** No combat to manage, no build, no crafting. It's a builder, and PoE2 is where the bricks come from.
- **Paced for one weekend.** Camp on Saturday, fortress by Sunday, finale on Sunday evening.

## Target date

LAN party on the weekend of **Dec 12 to 13, 2026**. PoE2 1.0 launches Dec 11 (PST).

## How an item gets in

1. Hover any item in PoE2 and press **Ctrl+B** (rebindable).
2. A small helper that starts with our game presses Ctrl+C for you, reads the item text, and restores your clipboard.
   It only reacts while PoE2 is the active window. Same approach PoE2 trade tools use: one action per key press.
3. The item appears in the **arrivals feed** on both screens, with who sent it, and goes straight into its building.

PoE2 should run in windowed fullscreen so the second screen stays usable.

## What items do

Every item goes in automatically and does something. You can **sell** any item later for gold,
which removes its bonus.

| You send | It goes to | What it does |
|---|---|---|
| Weapons | Armory | Arms soldiers (army strength) |
| Armour | Barracks | Equips guards (defense) |
| Rings, amulets, belts | Treasury | Gold income |
| Flasks, charms | Alchemist | Speeds up production |
| Gems | War room | Unlocks new building types and upgrades |
| Currency | Bank | Spent directly on upgrades |
| Waystones | War table | Fuel for commander missions |
| Uniques | Trophy hall | A plaque with name, finder and time, plus a big bonus |
| Anything else | Market | Sold for gold |

Value comes from rarity and item level. Some mods add flavor, for example fire resistance makes the forge work faster.

**Unlocks.** Buildings appear as the right items come in: the first unique opens the trophy hall,
the first waystone opens the war table, 10 weapons upgrade the armory, and so on.
Every drop pushes something forward.

## The stronghold

- A small top down map built from Kenney tiles. Buildings sit on plots and grow visibly when upgraded.
- **Gold** builds new plots, upgrades buildings and hires commanders.
- **Commanders** go on timed missions (15 to 60 minutes) using waystones, and come back with gold and materials.
- **Stages:** Camp, Outpost, Keep, Fortress. Each stage expands the map and changes the look.

## The weekend arc

- **Saturday:** camp to outpost. Learn what items do, first unlocks, first commanders.
- **Sunday:** keep to fortress.
- **Sunday evening finale:** your army marches on a rival castle. The siege plays out on screen,
  and its strength comes from everything you sent all weekend.
- **Recap screen:** items sent by each of you, best drops, every unique found. A keepsake of launch weekend.

## Multiplayer

- One PC hosts, the other joins automatically over the LAN. No server, no IP typing.
- The host holds the shared stronghold and its save file. Both screens show the same state live.
- Both players send items and both can build. Everything is shared.
- Best setup: the same PC hosts all weekend. Hosting triggers a Windows firewall prompt the first time.

## Tech

- Godot 4.7, GL Compatibility renderer, 2D pixel art.
- Multiplayer: Godot high level multiplayer over ENet, LAN discovery via UDP broadcast.
- Hotkey helper: a tiny Windows program next to the game. It registers the global hotkey, sends Ctrl+C to PoE2,
  reads the clipboard, restores it, and sends the item text to the game on localhost. The game starts it automatically.
- Item reader: parses PoE2's copied item text (item class, rarity, name, base, item level, mods).
  Built against real copied items and checked again on launch day, since 1.0 may change the format.

## Build plan

| Dates | Milestone |
|---|---|
| Nov 30 to Dec 2 | Hotkey helper, item reader, item shows up in the game (done Nov 29) |
| Dec 3 to 5 | Stronghold core: map, buildings, item rules, gold, selling, save (done Nov 29) |
| Dec 6 to 8 | LAN co-op: host and join, shared state, arrivals feed |
| Dec 9 | Commanders, missions, unlocks, stronghold stages |
| Dec 10 | Siege finale and weekend recap |
| Dec 11 | PoE2 1.0 launch: test with real 1.0 items, fix the reader, build the .exe |
| Dec 12 to 13 | LAN party |

## Kenney packs in assets/_incoming

1-Bit Pack, Game Icons, Generic Items, Impact Sounds, Micro Roguelike, Particle Pack, RPG Audio,
Tiny Dungeon, UI Pack RPG Expansion.

## Parked ideas (after the LAN)

- Tavern for exiles: items become decor and menu, visiting heroes tell stories.
- Trading company: items become caravan cargo.
- Official PoE API for character data (needs GGG approval).
