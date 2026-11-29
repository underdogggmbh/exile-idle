# Exile Idle

A mercenary company in a stronghold, fed by loot from Path of Exile 2. Battle Brothers style management with an
RTS-style base, built in Godot 4.7 for two friends at a LAN party (Dec 12 to 14, 2026). Build deadline: Dec 11.
The full design and build order are in `docs/DESIGN.md`. Read it before working on gameplay.

## What this game is (never lose this)

A **second screen game**: it runs on the monitor next to PoE2 while both friends play PoE2. PoE2 has their attention,
our game gets glances. The friend sees it for the first time at the LAN, so it must explain itself.
Check every UI change against these pillars (details and open fixes in `docs/UX_REVIEW.md`):

1. **PoE2 comes first.** Never take focus, never compete with PoE2's sound, never cost PoE2 frames.
2. **Glance, then go.** In one second: is anything waiting for me, and when do I need to look again?
3. **Nothing is missed.** Whatever happens while you look at PoE2 is still there when you look back.
4. **A check-in takes 30 seconds.** Common actions are one click.
5. **Learn by doing.** A new player always sees one clear next step, never a manual.
6. **Every drop matters.** Ctrl+B gets an answer you can hear, and the screen shows what the item did.

## How the pieces fit

- `tools/poe-hotkey/` (Go, Windows only): global Ctrl+B while PoE is focused, sends Ctrl+C, restores the clipboard,
  forwards item text over localhost UDP 47811. Built into `bin/poe-hotkey.exe`, started by the game. The export
  packs it into the game (`export_presets.cfg` includes it); `ItemBridge` writes it to the user folder and starts
  it from there, so the exported `ExileIdle.exe` is the only file a player needs.
- `scripts/autoload/item_bridge.gd`: starts the helper, receives items, parses them.
- `scripts/items/`: `poe_item_parser.gd` reads PoE item text, `item_stats.gd` turns mods into stats
  (PoE local vs global rules), `item_rules.gd` values items.
- `scripts/company/`: fighters (`company_rules.gd`) and their derived combat stats (`fighter_stats.gd`).
- `scripts/autoload/stronghold.gd`: the whole game state and save file. **Every change goes through
  `Stronghold.apply(action)`** so the LAN host owns the state (see Co-op below). Never mutate `Stronghold.state`
  from UI code.
- `scripts/company/progression.gd`: XP, levels, perks, training focus, wounds.
- `scripts/war/`: `world_rules.gd` (enemies, locations, loot, travel), `combat.gd` (round-by-round fight and report).
- Time: `Stronghold.state.clock` is game seconds. `Stronghold.advance(seconds)` runs income, wages, drilling,
  healing, raids, scouting, tavern and plunder recovery; `catch_up()` replays time the game was closed.
  Tests drive time with `advance()`; F8 in the game speeds it up.
- `scripts/stronghold/stronghold_rules.gd`: buildings (`BUILDINGS`: levels, costs, minutes, keep needed),
  storage, workers, production, and why something cannot be built (`build_problem`, `upgrade_problem`).
  Actions in `Stronghold`: `build`, `upgrade_building`, `cancel_build`, `demolish`, `assign_workers`, `treat`,
  `put_to_work`. `advance()` finishes constructions, runs production (fractions wait in `state.carry`) and
  infirmary healing. Tune pacing with `tests/test_economy.gd` (a simulated player over 30 hours).
  `guide_rules.gd`: the first steps (eight from the shore, six for older saves), then goals that mix raids,
  rebuilding and keep upgrades, read from state.
- Phase 4: `scripts/items/item_craft.gd` (orbs, salvage; crafting stores `item.craft` and `rebuild()` replays it
  on the item freshly read from its PoE2 text). Actions `salvage`, `salvage_junk`, `craft`, `trade`,
  `display_trophy`, `send_expedition`. Market prices and trophy bonuses live in `stronghold_rules.gd`.
  Regions: `WorldRules.REGIONS`, `region_of()`; an expedition is a place Dictionary from
  `WorldRules.expedition(waystone)`, stored on the run as `run.place`, so read run targets with
  `WorldRules.run_place(run)`, never `LOCATIONS[run.location]`.
- Phase 5: `scripts/war/raid_rules.gd` (anger, when raids may start, raid places, tribute, the walls as a
  combat unit, hold chance). `Stronghold._raid_tick()` runs in `advance()`: raids never start during
  `catch_up()` and a raid on its way waits while the game is closed. Actions `tribute`, and for the library
  `learn`, `cut`, `level_skill`, `support`, `remove_support`. `scripts/company/skill_rules.gd` reads gems
  (`gem_info`), knows `SKILL_BOOK` and `SUPPORTS`, and gives `effects()` that `FighterStats.compute` applies
  (`fighter.skill`). `Combat` handles area hits (`splash`), minions (units with kind "minion") and walls
  (kind "wall": enemy melee must break it first). Defense reports have `kind: "defense"` and `lost`.
  `raid.incoming` stores `hold` (chance the walls hold, kept fresh by `_update_hold()`) and `tribute` (price
  fixed when the raiders set out). `Stronghold.library_suggestions()` feeds the library chip and gem news.
- Currency: `state.currency_seen` remembers the last stack size per "name/stack limit", so Ctrl+B on a stack
  counts only its growth. Uncut gems stack by name. `Stronghold.advance()` checks a cheap `_glance_key()` once a
  game minute and emits `changed` when affordability or warnings moved, so screens never go stale.
- News: everything worth hearing about goes through `Stronghold._news(text, kind, link, action)` into
  `state.news`, never a passing toast. `link` says where clicking goes (`{"tab", "fighter", "location",
  "reports", "expeditions", "building", "empty_plot", "library_fighter"}`, handled by `main.go()`), `action` is an `apply()` action with a `label` (Equip, Send again, Undo).
  `Stronghold.notice` is only for "why did my click do nothing" messages. `Stronghold.attention()` lists what
  waits for the player (status strip chips and tab badges).
- Co-op (`docs/LAN.md`): `scripts/autoload/net.gd` ("Net") hosts or joins over ENet (port 47812, discovery
  broadcast on 47813). The host keeps the save, runs time and applies every action; on the joining PC
  `Stronghold.net_role` is "client": `apply()` forwards the action and returns `{"ok", "pending", "request"}`,
  so UI code that needs a result uses `Stronghold.when_done(result, callable)`. The host sends
  `StateSync` patches (`scripts/net/state_sync.gd`: per entry for armory, fighters, world, buildings, runs)
  after every change and once a second; the client's screens rebuild only when the host's did
  (`patch.changed`). News made by an action carries `by` (the player); item sounds and the jump to a new item
  happen only on the PC that sent it. Per-PC state never goes into `Stronghold.state`.
- The opening (`docs/DESIGN.md`, The opening): `Stronghold.new_game(name)` starts from the shore (one castaway,
  `StrongholdRules.RUINS` tavern and barracks at level 0, rebuilt through `upgrade_building` with costs[0];
  `is_ruin`, `core_info` and `RUIN` say what a ruin does). The wreck (`LOCATIONS.shore`) is `harmless` (no
  anger) and `once` (`Stronghold.cleared`); its first win brings a second castaway (`_survivor`). Action
  `take_club` for players with no PoE2 item yet. `state.start` is "shore" or "classic" (older saves and the
  plain `new_state()` that most tests use); `GuideRules.steps_for` picks the steps. Every start opens on
  `scripts/ui/title_screen.gd` over main (`main.show_title`; screenshot runs turn it off), a new game plays
  `story_intro.gd`, whose pictures `story_scene.gd` paints. On a first start the title holds saves back
  (`Stronghold.hold_saves`). Co-op picks up after a restart from the title's green button (`Net.resume`).
- What you see (`docs/DESIGN.md`, What you see): `scripts/stronghold/reveal_rules.gd` (RevealRules) says when a
  tab, counter or system appears (`due`), what is on screen (`shown`, `tab_shown`, `place_seen`, `kind_seen`)
  and how far the map reaches (`map_tier`). `Stronghold._reveal_tick()` keeps reveals in `state.revealed` and
  `state.map_tier` and announces each once. `scripts/ui/intro_card.gd` (IntroCard) is the card at the top of a
  tab, shown by `main._refresh_card()`; `Settings.seen_cards` and `Settings.visited_tabs` (gold "new" badge) are
  per PC. Screens check `RevealRules.shown` before drawing a part; rules never do. Classic saves show everything.
- The overlay (`docs/DESIGN.md`, The overlay): `scripts/ui/overlay_window.gd` (OverlayWindow, made by main unless
  `main.show_overlay` is off) is a second native window: `force_native`, `transparent`, `unfocusable` (shown
  without activating; clicks still arrive), `always_on_top`; `mouse_passthrough_polygon` covers only the cards
  (on Windows that is the window's shape, so clicks elsewhere reach PoE2). A click on a card calls `open_link`
  (`main.go`, `OverlayView.link_at`), a drag moves the window and keeps the place; with
  `Settings.overlay_step_aside` the polygon shrinks to a corner while the mouse is near (`_duck_check`).
  Shown while `ItemBridge.poe_focused`. `scripts/ui/overlay_view.gd` (OverlayView) draws the
  cards; its static `model()` is tested. `scripts/company/quips.gd` (Quips) maps news to quips (`event_of`,
  `speaker`, `line`, `may_speak`); item news carries `category`, defense news `about: "defense"`. Settings
  `overlay_*` per PC; `scripts/ui/overlay_panel.gd` is the top bar's overlay button. The project allows per
  pixel transparency for it.
- Pace (`docs/DESIGN.md`, Pace): warbands keep going (`send_run(..., keep_going)`, action `keep_going` with `on` and
  an optional `to`; `run.repeat`, `run.roster`, `run.streak`, `run.next`, `run.auto`). `_finish_run` asks
  `_repeat_problem` and `_relaunch`; routine wins file their report (`read`) and news with `extra`
  `{"quiet", "streak"}` (one line per streak, no sound, no flash). Fighters out can be geared. `state.plan` plus
  action `plan` start an upgrade by itself (`_plan_tick` in `advance()`, `StrongholdRules.plan_problem`).
  `Sfx.FAMILY_GAP` spaces sounds from time passing. `tests/test_pace.gd` simulates players who look every 5 to
  60 minutes (`tests/sim_player.gd`, also used by `test_economy`); `tests/test_keep_going.gd` checks the rules.
- `scripts/autoload/settings.gd` (per PC, not shared: volume, window place, guide hidden, news seen per
  stronghold, player name, last host and its name, whether this PC hosts or joins after a restart, the story
  seen, keep going on the send bar) and
  `scripts/autoload/sfx.gd` (a few quiet sounds, mapped from news kinds, silent during catch-up).
- Test and screenshot runs (`-s`) never load or save the real save file.
- `scripts/ui/`: screens built in code (no big .tscn files). Main layout: top bar, status strip, screen,
  news bar. `UiKit` holds the Theme, text sizes (`SMALL` 14 is the minimum, `BODY` 16), button kinds
  (`primary` for the one main action, `quiet`, `danger`, `toggle`, `chip`), feedback (`pop`, `flash`, `pulse`)
  and `TIPS` (plain explanations of game words). `Tiles` holds colors and 1-Bit Pack tile coordinates.
  `Modal.ask()` confirms things that cannot be undone.

## Commands

Godot is not on PATH in cloud sessions; download the matching Linux build from the godotengine/godot releases.

```
godot --headless --path . --import                                  # after new class_name scripts or assets
tests/run_all.sh /path/to/godot                                     # every suite; fails on script errors too
godot --headless --path . -s res://tests/test_economy.gd            # 30 simulated hours: when each keep level lands
godot --headless --path . -s res://tests/test_item_parser.gd        # exit code = failed checks
godot --headless --path . -s res://tests/test_fighters.gd
godot --headless --path . -s res://tests/test_stronghold.gd
godot --headless --path . -s res://tests/test_opening.gd          # the start from the shore and its eight steps
godot --headless --path . -s res://tests/test_pace.gd             # looks every 5 to 60 minutes: pace, clicks, sounds
godot --headless --path . -s res://tests/test_keep_going.gd       # warbands that keep going, planned upgrades
godot --headless --path . -s res://tests/test_war.gd              # prints win chance per location: check balance here
godot --headless --path . -s res://tests/test_forge.gd            # orbs, salvage, market, trophies
godot --headless --path . -s res://tests/test_library.gd          # gems, skills, supports, minions
godot --headless --path . -s res://tests/test_defense.gd          # raids on the stronghold, walls, tribute
godot --headless --path . -s res://tests/test_coop.gd             # co-op patches and client mode, no network
godot --headless --path . -s res://tests/test_overlay.gd          # the overlay's model, quips and their gaps
tests/coop_check.sh /path/to/godot                                  # two copies: one hosts, one joins and plays
godot --path . -- --host   /   godot --path . -- --join 127.0.0.1    # try co-op by hand (add --port=N)
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 --resolution 1280x720 \
  -s res://tests/screenshot.gd -- --out=/tmp/shots                  # look at the PNGs after UI changes
#   ... -s res://tests/screenshot_opening.gd -- --out=/tmp/shots    # the title, the story and the first steps
#   ... -s res://tests/screenshot_overlay.gd -- --out=/tmp/shots    # the overlay, then: python3 -I tests/overlay_backdrop.py /tmp/shots
cd tools/poe-hotkey && GOOS=windows GOARCH=amd64 go build -trimpath -ldflags "-H windowsgui -s -w" -o ../../bin/poe-hotkey.exe .
mkdir -p build/windows && godot --headless --export-release "Windows Desktop" build/windows/ExileIdle.exe   # one .exe
```

Always wrap headless runs in `timeout`. Test files extend `tests/test_base.gd` and put their checks in
`_run()`, which ends with `return true`; a runtime error then counts as a failure instead of hanging.
`--check-only` does not load autoloads, so "Identifier not found: Stronghold" there is not a real error.
Test scripts compile before the autoloads exist: a class that names an autoload (TitleScreen, StoryIntro,
CoopPanel) is reached by path with `load()` from a test, as `tests/screenshot_opening.gd` does.

## Conventions

- GDScript: values read from a Dictionary are untyped, so declare `var x: float = dict.key` instead of `:=`.
- Tests use the real PoE2 items in `tests/fixtures/`. Add new real items there when a mod or class is missing.
  `gems_guess.txt` is the exception: gem copies written from memory of the format. Replace it with real
  Ctrl+C copies on Dec 11.
- Mods the game does not understand show as "no effect yet"; add common ones to `ItemStats.PATTERNS`.
- Bump `Stronghold.SAVE_VERSION` when the save shape changes, and handle old saves in `_normalize` or reset them.
- Items are re-read from their raw text on load, so parser fixes apply to items already in the armory.
- Art: Kenney packs (CC0). Only curated sheets go in `assets/kenney/`; raw packs stay in the git-ignored
  `assets/_incoming/`. Pick tiles by rendering the sheet with a grid first.
- Player-facing text: plain, short, no em dashes. Explain every game word with a tooltip (`UiKit.TIPS`).
- UI: never cover a button with something that appears on its own; news goes to the news bar. No screen shake
  or hard flashes. One green `primary` button per screen. Never show color alone: add a word or icon.
- During the LAN weekend never reset saves: every `SAVE_VERSION` bump migrates in `_normalize`.
- Sounds: Kenney Interface Sounds and Music Jingles (CC0), curated copies in `assets/kenney/`. Short, quiet, no loops.
  `assets/sounds/` holds sounds made for the game (the raid warning bells), also CC0.
- Combat rolls each enemy 20% stronger or weaker per fight (`Combat.ENEMY_SPREAD`), so tests that need a sure
  win or loss should use a clear tier gap.
- Commit in small steps and push to `main`; the user pulls with GitHub Desktop.

## Gamedev skills

The `godot` and `disciplines` plugins from gamedev-skills/awesome-gamedev-agent-skills are installed.
Use them when the work matches: `godot-multiplayer` for LAN co-op (two-instance test), `godot-export` for the
Windows build, `godot-gdscript-headless-testing` and `godot-gdscript` for tests and compile checks,
`godot-ui-control`, `godot-audio`, `godot-animation`, `save-systems`, `game-feel`, `game-ui-ux`, `procedural-gen`.
