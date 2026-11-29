# UX review: phases 1 and 2 (review 2, phases 3 to 5, is at the end)

Review 3, "show, don't tell" (one visual language for the whole game, with a plan), is in `docs/SHOW_DONT_TELL.md`.

Reviewed Nov 29 with the gamedev skills `game-ui-ux`, `godot-ui-control`, `game-feel`, `save-systems` and
`godot-gdscript-headless-testing`.

The question behind every finding: **my friend sits down at the LAN, sees this on his second screen for the first
time, and his eyes are on PoE2. Does he get it, and does it stay out of PoE2's way?**

## Status after phase 2.5 (Nov 29)

All P1 and P2 findings are fixed, plus P3 items 25 and 27, the save findings and the test runner.
Still open:

- **26** (warn on low resists for the chosen place) is in since Nov 29: under each element they deal, the
  picked warband's average resistance, with a warning sign when it is under 30% against a quarter or more
  of their damage.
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

# Review 2: phases 3, 4 and 5 (Nov 29)

Three reviewers, one per phase, each on its own copy of the project at commit 7efcede. Each read the code,
ran every suite, wrote probe scripts for edge cases and looked at screenshots at 1280x720 and 2560x1080.
Numbers continue from the first review. [3], [4], [5] say which phase a finding comes from.

## Status after the fixes (Nov 29)

All P1 (28 to 34) and P2 (35 to 53) findings are fixed, each with a test. Where the fix differs from the
suggestion above:

- **31** Only the growth of a currency stack counts, tracked per name and stack limit, so the inventory, a
  stash tab and the currency tab each keep their own count. A smaller stack (spent in PoE2) counts as one.
- **33** The hold chance is stored on the raiders and checked again when fighters leave or gear changes. If the
  walls stop holding, one more news line offers Pay.
- **41** The sim now builds the library, trades at the market and reads reports. The Castle costs 300 gold and
  50 iron (was 400 and 20). Late gold sink: a drill master at the barracks (fighters at home drill 3x as
  fast for an hour, paid per fighter). Sim: Castle at hour 10.4, Fortress at hour 23.7, 5 attacks, all held.
- **46** 10, 50 or 100 per click, and one button that buys what the next keep stage still needs. The swing is
  0.88 to 1.12, so no buy low, sell high loop beats the cut at any market level (tested).
- **47** A wand, staff or sceptre casts a learned spell at least at its own skill level; without one a spell
  does 40% less. Every library button shows the power change.
- **52** The library chip shows only what would make someone stronger, gem arrivals get a one-click news
  action, and links open the library on the right fighter.
- P3 (54 to 72) is done too, in a polish pass the same day. Notes:
  - **59** Each fight rolls every enemy 20% stronger or weaker, so odds are graded (Fair and Risky show
    up), and the Ashen Marches are one tier harder (7 to 11). With the sample items: Cinder Mill 100%,
    The Ash Road 20%, Charnel Pits 5%, the rest 0%.
  - **66** Raiders come at least one tier under the strongest place you have taken.
  - **67** The late-warband warning shows only when the walls would not hold without that warband.
  - **71** Attacks have their own sound, two soft falling bells made for the game (assets/sounds). Listen
    to it at home: it was tuned by measuring, not by ear.
  - **72** is covered by the power change on every library button (47).

Verdicts in short:
- **Phase 3 (stronghold):** sound structure, every UI change goes through `apply()`, all suites pass. Two bugs
  hurt at the LAN (hunger, stale screens). Pacing is flat at Outpost and nothing is left to spend on late.
- **Phase 4 (forge, market, trophies, regions, expeditions):** hangs together, crafted items survive saves,
  expeditions are handled everywhere. Upgrade numbers go wrong once trophies and banners exist, and orb
  stacks count twice.
- **Phase 5 (raids, walls, library):** the raid rules are fair and hold through saves and time away; nobody
  dies. The newcomer is pushed to pay every raid, and the library can quietly make a fighter weaker and
  matter more than gear.

Checked and fine: catch-up never starts a raid, a raid on its way survives save and a 5 hour absence,
crafted mods survive reloads, v6 and v7 migrations, splash and minion damage attribution, no divide by zero
without fighters, no text under 14 px except map labels, no em dashes.

## P1: will hurt at the LAN

28. [3] **Hunger flickers and floods the news.** `_eat` sets hungry to false on every tick where no whole
    provision is due, so the morale penalty never sticks, "Hungry!" flashes for a frame, and "The provisions
    ran out" repeats every few minutes. After 8 hours away it was 35 of 36 news lines, pushing out raid
    results (pillar 3). *Fix:* hungry = provisions are 0 and someone is home; news only on the change.
29. [3] **Income alone never refreshes the screens.** `advance()` does not mark gold or production as a
    change, so Build buttons stay greyed out after you can afford them, and "Builder free", "Stores full",
    "Gold runs low" lag until the next run or tavern refresh. *Fix:* emit `changed` when affordability,
    caps or attention ids change (checked once a game minute).
30. [4] **Upgrade numbers ignore trophies and banners.** The "before" side includes the trophy hall bonus,
    the "after" side does not. With two banners a neutral flask shows "-5% power" and a real +5% charm is
    not flagged. *Fix:* pass the company bonus through `best_fit` and `with_item` everywhere.
31. [4] **Orb stacks count again on every Ctrl+B.** Ctrl+B on a stack of 20 Chaos Orbs, then again after 15
    seconds, gives 40. In PoE2 every pickup joins the same stack, so this happens naturally. *Fix:* remember
    the last stack size per currency name and add only the increase, and say what was counted in the news.
32. [4] **A unique on display counts as an upgrade.** "Equip best (1)" shows on every fighter, then fails, and
    can skip the real upgrades. *Fix:* skip trophies in `upgrades_for` and `best_upgrade`.
33. [5] **Every raid warning says "pay".** Even with "Safe: the walls hold in 100%", the strip shows two red
    chips and the news bar a green "Pay 100 gold". A glancing friend pays every time, so raids become a tax.
    *Fix:* store the hold chance on the raid, put the verdict in the chip ("Raiders in 45m: walls hold"),
    and offer Pay only when the walls would likely fall.
34. [5] **Teaching the same skill again can lower it.** Cutting a level 3 uncut gem into the Lightning Arrow a
    fighter has at level 8 sets it to 3, with no question asked. *Fix:* same name keeps the higher level;
    leave the current skill out of the cut list.

## P2: fix before Dec 11

35. [3] **Guide dead end when every plot is taken.** "Build a library" links to an empty plot that does not
    exist; in the sim the guide sat on it from hour 6 to 30 and hid the later goals. *Fix:* say how to free a
    plot (tear down, or upgrade the keep), or skip the goal until a plot opens.
36. [3] **Several green buttons.** Every build card's Build is primary, and "Treat with a flask" is green next
    to Equip. *Fix:* green only on the guide's pick or the first affordable one.
37. [3] **Refunds vanish when the stores are full.** Cancel and tear down refund through the storage cap, so
    "get back everything" can silently lose 20 timber. *Fix:* refund past the cap, or say what will not fit.
38. [3][4] **Tearing down the trophy hall strands the uniques on display.** They stay marked as trophies:
    cannot be worn, sold or taken down. *Fix:* clear the flags on tear down.
39. [3] **Bad news chips can hide behind good ones.** Only 3 chips show, in a fixed order, so "No food" fell
    behind "reports" and "upgrades". *Fix:* sort by tone (bad, warn, good, info) before cutting.
40. [3] **Heal time ignores the infirmary bed.** Shows 60 minutes, heals in 40 (pillar 2). *Fix:* divide by bed
    speed for patients in a bed.
41. [3][5] **Pacing.** Outpost lasts from hour 0.7 to 11.6 with no new building from hour 6 to 12; late gold and
    stores pile up with nothing to buy. With the library in the sim the Fortress slips to hour 28.9 and the
    weekend check fails. *Fix:* add the library, market and report reading to the sim, then tune the Castle
    and walls costs, and add a late gold sink.
42. [4] **Stack value goes stale.** A stack of 4 Exalted Orbs sells for the price of 1 until the next load.
    *Fix:* recompute the value after a merge and after an orb is used.
43. [4] **PoE2-corrupted items can be crafted.** Only the forge's own corruption is checked. *Fix:* also check
    "Corrupted" in the item's flags.
44. [4] **The flask trophy bonus never applies.** Wounds are rolled without the company bonus (runs and, copied
    in phase 5, defense). *Fix:* pass the company bonus.
45. [4] **The expedition Send button is below the fold.** Mod lines, loot and enemies come first, at 720p and
    at 2560x1080. *Fix:* odds, warband and Send under the title; mods in one summary line with a tooltip.
46. [4] **The market is a click grind and can be gamed a little.** One lot of 10 per click; iron swings give a
    small profit loop, and provisions can be bought at the kitchen and sold dearer. *Fix:* "x10" and "what
    the next build needs" buttons, a narrower swing, provisions sell price under the kitchen price.
47. [5] **Library spells matter more than gear.** Fireball 15 on an unarmed fighter matches the sample gear,
    and a learned spell replaces a better wand skill without warning (72 to 59 damage per second). *Fix:* use
    the higher of the wand's and the gem's level, full spell damage only with a caster weapon, and show the
    power change on every library button.
48. [5] **Tribute follows the raiders' tier, not what is at risk.** Early it costs more than losing (100 gold
    against about 40), late it is a bargain (100 against 175 gold and 570 stores). *Fix:* about 40% of the
    expected loss, with a small floor.
49. [5] **Engraving offers supports that do nothing.** "Minions" on Lightning Arrow is accepted and wasted.
    *Fix:* offer only effects the skill can use.
50. [5] **"Raid" means two things.** "2 ready to raid" sits next to "Raid: defend or pay". *Fix:* raids are your
    warbands; the other is "raiders" or an attack ("Raiders coming", report word "Defended").
51. [5] **Anger for a place that no longer exists crashes.** Renaming a place would break saves. *Fix:* drop
    unknown keys in `_normalize`, guard `raid_place`.
52. [5] **The library is slow to use.** Identical uncut gems do not stack, the "gems for the library" chip never
    clears even when nothing is usable, and a cut takes 5 clicks. *Fix:* stack uncut gems by name, show the
    chip only for usable gems, give gem arrivals a news action ("Level Jarl's Unearth to 8").
53. [5] **A broken skill shows only by color.** Swapping weapons breaks a skill without news, the Skill row only
    turns orange, and a greyed "Teach" hides its reason in a tooltip. *Fix:* "Lightning Arrow 8 (needs a bow)"
    in the row, the reason as a line under disabled buttons.

## P3: nice to have

54. [3] "Builder free" nags for hours while you save for the keep: only when the keep or an empty plot is
    affordable, or info tone without the pop.
55. [3] Locked kinds fill the build list: one line, "Opens at Outpost: forge, library, market".
56. [3] Map labels are 13.8 px at 1280x720: scale the label size with the map.
57. [3] Wording: "Needs the keep at level 2" without the stage name; "+0, eaten 4.5 per hour"; "1 idle
    workers"; tear down says "half" without numbers; upgrade news does not say what changed; "Put to work"
    without a free slot does not say the worker will idle.
58. [3] At 2560x1080 the upgrade button stretches to 1400 px: cap the panel or button width.
59. [4] Region 2 is easier than its gate: Redcliff (tier 7) 0%, but four Marches places 100%. Win chances are
    almost always 0 or 100%, so "Fair" and "Risky" rarely show.
60. [4] A craft does not show what it did for the fighter: add the power change and "Equip on X".
61. [4] Words: "(forge 2)" means "needs forge level 2"; a waystone reads "tier 15" on its chip and
    "Expedition tier 13" below; the war table text does not mention the Marches and expeditions; no guide
    goal for the market, the trophy hall or a first orb.
62. [4] "Expedition ready" shows when no warband can go; Precursor Tablets count as waystones ("tier 0").
63. [4] Salvage with a full iron store destroys the item for 0 iron; Chaos and Annulment on a worn rare have
    no confirm.
64. [4] Waystone property lines ("Monster Pack Size", "Item Quantity") are ignored; check real 1.0 waystones on
    Dec 11 so nothing counts twice.
65. [4] The world map redraws every frame while any run is out, even one it does not draw (pillar 1).
66. [5] Hold chances are almost always 0 or 100%; once stone walls stand, raids from the place you farm are
    free loot. Consider raiders from the strongest angry place, or scale their size.
67. [5] The war table's "back too late to defend" warning shows even when the walls hold alone.
68. [5] Old "Pay" buttons in the news feed come alive for a later raid with a different price.
69. [5] Text: "1 Skeleton fight in front"; the Herald says "more" but is "increased"; the defense report's
    "most damage taken" leaves out the walls; the Pay chip says "or pay" when you cannot afford it.
70. [5] Gem reading: "ice" matches "Practiced", "Chain" vs "Chaining", weapon tags in the tag line. Check
    with real copies on Dec 11 and match tags by prefix.
71. [5] The raid sound is the "nothing copied" sample pitched down: use a different sample.
72. [5] Cutting a spirit gem into Herald of Ash at level 10 replaces the only skill for +15%: the power change
    on the button (47) would show it.

## Missing tests

- Hunger stays on while provisions are 0, one news per episode, catch-up does not flood the news.
- Income alone enables a Build button and adds "Builder free".
- Refunds with full stores; tear down of the trophy hall frees its trophies.
- Attention order puts bad before good; heal time for patients in a bed.
- Guide build goals with no free plot; the economy sim with the library, the market and reports.
- `best_fit` with the company bonus; trophies never count as upgrades.
- The same currency stack pressed twice; stack value after a merge and after use.
- Crafting refused for PoE2-corrupted items; Vaal, Divine, Annulment and Essence results.
- An expedition saved and loaded mid-run; a castle win raises its banner.
- Anger crossing the limit during catch-up starts the raid on the first live tick; a warband back in the
  same tick defends.
- A same-name teach or cut never lowers the level; engraving offers only useful effects; a wand plus a
  library spell never drops power silently.
- Tribute price against the loss; old tribute buttons stay dead; unknown anger keys are dropped on load.
