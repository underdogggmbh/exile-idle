# Exile Idle

An incremental ARPG inspired by Path of Exile, built in Godot 4.7 with Kenney assets.
(Working title, easy to rename later.)

## Open it

1. Clone the repo.
2. Open Godot 4.7 or newer, click **Import**, and pick `project.godot`.
3. Press F5. You should see the title screen label.

## Folder layout

| Folder | What goes there |
|---|---|
| `assets/_incoming/` | Drop Kenney zips here exactly as downloaded. This folder is ignored by git. |
| `assets/kenney/` | Curated sprites, sounds and fonts we actually use, one subfolder per pack. |
| `scenes/` | Godot scenes (`.tscn`). |
| `scripts/` | GDScript files. |
| `data/` | Game data: item bases, affixes, passive tree, monsters. |
| `docs/` | Design notes. |

## Assets

All art and audio comes from [Kenney](https://kenney.nl/assets), released under CC0.
Pack names are listed in `assets/kenney/CREDITS.md` once they are added.
