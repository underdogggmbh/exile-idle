# UX review: phases 1 and 2

Reviewed Nov 29 with the gamedev skills `game-ui-ux`, `godot-ui-control`, `game-feel`, `save-systems` and
`godot-gdscript-headless-testing`.

The question behind every finding: **my friend sits down at the LAN, sees this on his second screen for the first
time, and his eyes are on PoE2. Does he get it, and does it stay out of PoE2's way?**

## Status after phase 2.5 (Nov 29)

All P1 and P2 findings are fixed, plus P3 items 25 and 27, the save findings and the test runner.
Still open:

- **26** (warn on low resists for the chosen place) is not built yet.
- **7** was done a little differently: every sale can be undone from the news, so only uniques ask first.
  Dismiss always asks.
- **Legacy code** (`ItemRules` buildings, `StrongholdRules` economy, `MapView`) goes in phase 3 as planned.
- **Sounds** were picked by measuring them, not by ear: short ones that rise in pitch for good news, falling
  ones for a lost raid. Listen at home and swap any that grate (`scripts/autoload/sfx.gd`, one line each).
- **Fresh eyes test** still to do: a new save, 15 minutes, no explanations, every question written down.

## Design pillars

Every screen and every change is checked against these. They are also in `CLAUDE.md` and `docs/DESIGN.md`.

1. **PoE2 comes first.** The game never takes focus, never makes noise that competes with PoE2, and never costs
   PoE2 frames.
2. **Glance, then go.** From the chair, in one second: is anything waiting for me, and when do I need to look again?
3. **Nothing is missed.** Whatever happens while you look at PoE2 is still there when you look back.
4. **A check-in takes 30 seconds.** The common actions are one click each: read the result, send again, equip the
   upgrade.
5. **Learn by doing.** A new player always sees one clear next step, never a manual.
6. **Every drop matters.** Ctrl+B gets an answer you can hear, and the screen shows what the item did.

## How it was checked

- Project checker: 0 errors, 0 warnings in 53 files. Compile check with autoloads: 25 scripts, 0 broken.
  All four test suites pass.
- All five main screens rendered at 1280x720, 1920x1080 and 2560x1080 and walked through as a first-time player:
  start, first item, first raid, report, tavern.
- Contrast measured for every text color against every background (4.5:1 is the minimum for text).

## What already works

- Ctrl+B is the whole PoE2 link, and an arrival says what the item does: "Mind Gyre arrived: +276% power for Edda".
- The war table shows the fight before you commit: enemies, damage types, win chance, time and provisions.
- Reports explain results in plain words: "Most damage taken was physical (29)."
- Tavern cards read at a glance: best attribute, traits, wage, price.
- Nobody dies, offline time is caught up, and saves are written atomically.
- Main text colors are easy to read: normal text 9:1 to 11.5:1, gold 8.3:1 and up, green 7.2:1 and up.

## Findings

P1 = must have before the LAN. P2 = should have before the LAN. P3 = nice to have.

### P1

1. **News covers the buttons.** The corner toasts sit on top of the Send button on the war table and the Equip
   buttons in the armory (seen at 720p and 1080p). A new player cannot find Send.
   *Principle:* never hide the main action. *Fix:* move news out of the content area (see 2).
2. **News is gone after 6 seconds.** With his eyes on PoE2, the friend misses "Your warband won", "A captive waits
   at the tavern" and "While you were away".
   *Principle:* nothing is missed. *Fix:* a news feed instead of corner toasts: the last 20 events, unread ones
   highlighted, each one clickable to the place it is about. Keep a short toast only for Ctrl+B arrivals.
3. **No "what needs me" view.** What needs attention is spread over four tabs; only the War Table has a badge.
   *Principle:* glance, then go. *Fix:* an attention strip under the top bar. Left: warbands out, with time left.
   Right: chips for anything waiting (2 reports, Cedric picks a perk, 3 upgrades, a captive at the tavern,
   2 fighters idle). Each chip jumps to the right screen. Count badges on every tab.
4. **No sound.** Eyes are on PoE2, so a working Ctrl+B and a returning warband go unnoticed.
   *Principle:* PoE2 first, but the ears are free. *Fix:* short, soft UI sounds from Kenney (CC0): item arrived,
   nothing copied, warband back (win and loss sound different), level up. Volume slider and mute in the top bar,
   quiet by default, no music by default, no loops.
5. **No first steps.** Five resource counters, four tabs and an empty armory: the friend has no idea where to
   start. *Principle:* learn by doing. *Fix:* a small, collapsible "Next step" tracker:
   1. Hover an item in PoE2 and press Ctrl+B.
   2. Equip it on a fighter.
   3. Send a warband to Millbrook Farm.
   4. Read the report when they are back.
   5. Hire someone at the tavern.

   The button for the current step pulses. Afterwards the tracker shows goals: beat Wolfwood, reach the Bandit
   Hideout, take Redcliff Keep.
6. **"Back" buttons look like navigation.** In the warband list, "Back" means back line, but reads as "go back".
   *Principle:* a label says what it does. *Fix:* a two-part toggle "Front | Back" with a tooltip: the front line
   takes the hits, the back line shoots and casts.
7. **No way back from mistakes.** Dismiss and Sell are one click. A misclick sells the unique you just found.
   *Principle:* forgive mistakes. *Fix:* "Sold X. Undo" in the news for 10 seconds, and a confirm for Dismiss and
   for selling rare or unique items.
8. **No frame cap.** The game redraws at the monitor's refresh rate and competes with PoE2 for the GPU.
   *Principle:* PoE2 first. *Fix:* `application/run/max_fps=30`, low processor mode when nothing moves. Check GPU
   use next to PoE2 on the LAN PC.
9. **Unclear words in the first minute.** The bare number on roster cards (it is power), "1 new" (it means an
   upgrade), "T3", "Loot left", "Training". *Principle:* plain words. *Fix:* "power 262" with a tooltip ("damage
   and toughness together"), "1 upgrade", difficulty instead of tier (see 10), a tooltip on every game term.

### P2

10. **The map shows tier, not "can I win this?".** You have to click every place to find out.
    *Principle:* show the decision where it is made. *Fix:* color each place by your best warband's win chance
    (Easy, Fair, Risky, Deadly). Show a lock and "needs Stonewatch" on Redcliff Keep.
11. **Check-ins take many clicks.** *Principle:* a check-in takes 30 seconds. *Fix:* "Send again" on the news item
    and the attention chip, an "Equip" button on the Ctrl+B arrival, "Equip best" per fighter, and the warband list
    starts with all ready fighters ticked.
12. **Decoration is louder than the places.** Bright green trees and grass draw the eye before the villages.
    *Principle:* visual hierarchy. *Fix:* dim decoration to about half, keep places, roads and warbands bright.
13. **Every button looks the same.** Sell has the same weight as Equip on every armory row.
    *Principle:* one main action per screen. *Fix:* main buttons in gold or green (Send, Equip, Hire), others flat,
    Sell small and dim.
14. **Dim text is too faint.** 3.5:1 on the background, 3.9:1 on light panels; it carries status lines like
    "Ready" and the hotkey state. *Fix:* `TEXT_DIM = Color8(176, 158, 166)`, which gives 4.9:1 and 5.4:1.
15. **Text is small for a screen beside you.** 11 to 14 px at the 720p base (about 16 to 21 px at 1080p).
    *Principle:* readable from the chair. *Fix:* smallest text 14, body 16, key numbers 20 and up. One change once
    the shared Theme exists (see technical findings).
16. **Black bars on wide screens.** Stretch aspect "keep" letterboxes 2560x1080 and 16:10 screens.
    *Fix:* `window/stretch/aspect="expand"`; the layouts already grow. Remember window position and size so the
    game opens on the second monitor again.
17. **Color alone carries meaning.** The four resist numbers differ only by color.
    *Principle:* never color only. *Fix:* element icons or letters next to resists and damage types.
18. **Unusable items clutter the armory.** Currency, gems and waystones show "(coming)" at the top of "All".
    *Fix:* default filter "Gear", sorted by upgrade for the selected fighter; the rest under "Stash".
19. **Things that do nothing yet.** Timber, stone and iron sit at 0 with nothing to spend them on, and the
    Stronghold tab is a placeholder. *Principle:* show things when they matter. *Fix:* show a resource once you
    first get it; hide the Stronghold tab until phase 3 fills it.
20. **"While you were away" vanishes.** *Fix:* a welcome back card on start: time away, raids finished, loot,
    level ups.
21. **Perk descriptions sit apart from the choices.** One line under three buttons. *Fix:* put each description
    inside its button.
22. **Gold runs out without warning.** "Unpaid wages!" only shows after it happened.
    *Principle:* warn before it hurts. *Fix:* warn when gold covers less than one hour of wages.
23. **Hotkey status wording.** "Ctrl+B on" and "Ctrl+B ready" look the same to a new player, and errors only show
    in a tooltip. *Fix:* "Ctrl+B ready", "Ctrl+B: waiting for PoE2", "Ctrl+B not working, use Paste item".
24. **Feedback is flat.** Loot changes a number, a level up is a line of text.
    *Principle:* game feel, small tier only. *Fix:* the counter counts up and pops when loot lands, the roster card
    pulses on a level up or new upgrade, the item row flashes when it arrives. No screen shake, no flashing: the
    game sits in the corner of your eye next to PoE2. Calm when nothing happens, so movement always means
    something.

### P3

25. Item names are cut off in the armory ("Apprentice's Attuned Wand of"): ellipsis, full name in the tooltip.
26. Warn on fighters whose resist is low against the chosen place's damage.
27. Keys 1 to 4 for the tabs.

### Not needed here (on purpose)

- Gamepad focus and safe areas: a PC with a mouse, no TV or phone.
- Screen shake and hit-stop: fights are not shown live, and shake next to PoE2 would only distract.

## Technical findings

- **Save safety.** Atomic temp file write is good. Gaps:
  - An unreadable or too new save starts fresh, and the next autosave overwrites the old file. Copy it to
    `stronghold.broken.json` first.
  - A crash between removing the old save and renaming the new one leaves only the `.tmp`. Load should fall back
    to it.
  - Keep an hourly `stronghold.bak.json` during the LAN.
  - Rule for the LAN weekend: never reset saves. Every `SAVE_VERSION` bump migrates.
- **Tests.** The suites run in `_init()`, so a runtime error before `quit()` hangs and only `timeout` saves us.
  The headless-testing pattern: run in `_initialize()` with a watchdog timer that quits with a failure, plus one
  `tests/run_all.sh`.
- **Theme.** 69 per-node style overrides across the UI scripts. A shared Theme built once in `UiKit` makes font
  sizes, button styles and colors one change. Needed for findings 13 to 15.
- **Legacy code** to remove in phase 3: the building mapping in `ItemRules`, the old economy in `StrongholdRules`,
  `MapView`.

## Polish plan

Proposed as phase 2.5, before phase 3, because phase 3 adds new screens that should use the Theme, the news feed
and the attention strip from the start.

1. Foundations: shared Theme, font sizes, contrast, frame cap, stretch expand, window position memory.
2. Second screen layer: news feed instead of toasts, attention strip, tab badges, welcome back card.
3. Sound: Kenney interface sounds, volume and mute.
4. First steps tracker that turns into a goal tracker.
5. Clarity: Front and Back toggle, labels and tooltips, map difficulty colors, Gear and Stash, main buttons, undo.
6. Small game feel: counters count up, cards pulse, arrivals flash.
7. Save safety and the test watchdog.

Then a fresh eyes test: a new save, the first 15 minutes played without any explanation, every question written
down. Best with someone who has not seen the game yet.
