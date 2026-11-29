# Exile Idle

A mercenary company in a stronghold, fed by the loot you find in Path of Exile 2. Battle Brothers with an RTS-style base,
built for two friends at a LAN party. Hover an item in PoE2, press Ctrl+B, and it lands in the armory for your fighters.
Built in Godot 4.7 with Kenney assets. (Working title.) See `docs/DESIGN.md` for the full plan.

## Open it

1. Clone the repo.
2. Open Godot 4.7 or newer, click **Import**, and pick `project.godot`.
3. Press F5.

## Try the Ctrl+B hotkey (Windows)

1. Start PoE2 in **windowed fullscreen** and the game from Godot (F5).
   The game starts `bin/poe-hotkey.exe` by itself and closes it again when the game closes.
2. The status line should say the helper is running.
3. Switch to PoE2, hover any item (inventory, stash or a ground label) and press **Ctrl+B**.
4. The item lands in the armory. If it makes a fighter stronger, the top bar says who.

No hotkey? Ctrl+C an item in PoE2 and click **Paste item** in the game.

## Playing it

- The row under the tabs tells you what to do next (first steps, then goals), which warbands are out and when
  they are back, and what waits for you. If its right side says "Nothing waiting", go back to PoE2.
- The line along the bottom is the news. Its button does the obvious next thing (Equip, Send again, Undo).
  **All news** shows everything, so nothing is missed while you look at PoE2.
- Sounds play when an item arrives, when nothing was copied, when a warband is back and on level ups.
  Volume and mute sit in the top right.
- The game remembers where its window was. On the very first start with two screens it opens on the one
  PoE2 is not on.
- The **Stronghold** tab is your base: click an empty plot to build a lumber camp, farm, quarry or infirmary,
  click a building to upgrade it or move workers. The keep's level decides plots, builders and storage.
- Later buildings use more of your PoE2 loot: the **forge** uses your orbs on stored gear and salvages
  spare gear into iron, the **market** trades resources at prices that change every hour, and the
  **trophy hall** puts uniques and castle banners on display for a bonus to every fighter.
- The **war table** has three regions; the next one opens with a war table upgrade and the castle of the
  region before. Waystones from PoE2 maps open one-time **expeditions** (Expeditions tab).
- Places you beat get angry and **raid the stronghold** back. You see them coming (the row under the tabs
  turns red, with a lower warning sound), they wait while the game is closed, and nobody dies. Click the
  gate on the Stronghold map for the **walls**: who is home to defend, the chance to hold, and a button to
  pay them off.
- The **library** turns PoE2 gems into skills: skill gems teach a fighter, uncut gems are cut into a skill
  or level it up, support gems change it.
- Keys **1** to **4** switch tabs. **F8** cycles a test speed (x30, x300) so raids, healing and the tavern can
  be tried quickly.

The helper writes a log to `%APPDATA%\Godot\app_userdata\Exile Idle\poe-hotkey.log`.

## Folder layout

| Folder | What goes there |
|---|---|
| `assets/_incoming/` | Kenney packs and other raw drops. Ignored by git. |
| `assets/kenney/` | Curated sprites, sounds and fonts we actually use, one subfolder per pack. |
| `bin/` | `poe-hotkey.exe`, the Ctrl+B helper (built from `tools/poe-hotkey`). |
| `scenes/` | Godot scenes. |
| `scripts/` | GDScript. `items/` reads PoE2 items, `autoload/` holds always-on systems. |
| `tests/` | Headless tests and sample items copied from PoE2. |
| `tools/poe-hotkey/` | Go source of the helper. |
| `docs/` | Design notes. |

## For developers

Run the tests (all suites, fails on script errors too):

```
tests/run_all.sh /path/to/godot
```

Or one at a time:

```
godot --headless --path . -s res://tests/test_item_parser.gd
godot --headless --path . -s res://tests/test_fighters.gd
godot --headless --path . -s res://tests/test_stronghold.gd
godot --headless --path . -s res://tests/test_war.gd           # also prints win chances per location
godot --headless --path . -s res://tests/test_forge.gd         # orbs, salvage, market, trophy hall
godot --headless --path . -s res://tests/test_library.gd       # gems, skills, supports, minions
godot --headless --path . -s res://tests/test_defense.gd       # raids on the stronghold, walls, tribute
godot --headless --path . -s res://tests/test_economy.gd       # 30 simulated hours, prints when each keep level lands
```

Render screenshots of the main screens (needs a display, e.g. `xvfb-run` on Linux):

```
godot --path . -s res://tests/screenshot.gd -- --out=/some/folder
```

The stronghold is saved to `%APPDATA%\Godot\app_userdata\Exile Idle\stronghold.json`, with an hourly
backup in `stronghold.bak.json` next to it. A save that cannot be read is kept as a copy, never deleted.
Sound, window place and the guide are per PC in `settings.cfg` in the same folder.

Rebuild the helper (needs Go):

```
cd tools/poe-hotkey
GOOS=windows GOARCH=amd64 go build -trimpath -ldflags "-H windowsgui -s -w" -o ../../bin/poe-hotkey.exe .
```

Helper options: `--key B --mods ctrl` changes the hotkey, `--advanced` copies with mod tiers
(Ctrl+Alt+C, can leave PoE tooltips stuck), `--any-window` reacts outside PoE (testing only).

## Assets

All art and audio comes from [Kenney](https://kenney.nl/assets), released under CC0.
