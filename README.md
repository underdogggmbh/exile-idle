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

Press **F8** to cycle a test speed (x30, x300) so raids, healing and the tavern can be tried quickly.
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

Run the tests:

```
godot --headless --path . -s res://tests/test_item_parser.gd
godot --headless --path . -s res://tests/test_fighters.gd
godot --headless --path . -s res://tests/test_stronghold.gd
godot --headless --path . -s res://tests/test_war.gd           # also prints win chances per location
```

Render screenshots of the main screens (needs a display, e.g. `xvfb-run` on Linux):

```
godot --path . -s res://tests/screenshot.gd -- --out=/some/folder
```

The stronghold is saved to `%APPDATA%\Godot\app_userdata\Exile Idle\stronghold.json`.

Rebuild the helper (needs Go):

```
cd tools/poe-hotkey
GOOS=windows GOARCH=amd64 go build -trimpath -ldflags "-H windowsgui -s -w" -o ../../bin/poe-hotkey.exe .
```

Helper options: `--key B --mods ctrl` changes the hotkey, `--advanced` copies with mod tiers
(Ctrl+Alt+C, can leave PoE tooltips stuck), `--any-window` reacts outside PoE (testing only).

## Assets

All art and audio comes from [Kenney](https://kenney.nl/assets), released under CC0.
