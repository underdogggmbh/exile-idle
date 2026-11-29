# Show, don't tell

Review 3, November 29, 2026. Six reviewers looked at the game, one per phase (Company, war table, frame,
stronghold, forge and trade, raids and library), each with mockups. This file merges their reports into one
visual language and one plan. All waves were built before LAN co-op.

## Progress

- **Wave 0 done:** B2 to B10. B1, B11, B12 and B15 are fixed with the frame (wave 2), B13 and B14 with the
  maps (wave 3), where those parts are rebuilt anyway.
- **Wave 1 done:** icon constants in `Tiles` (the table below, portraits, orb icons), `Glyph` (shield, gem,
  bolt, pips, bars, rings, brackets, ghost slots), `Pill`, `Portrait`, and in `UiKit`: `icon`, `icon_text`,
  `pill`, `delta`, `pips`, `bar`, `ring`, `shield`, `gem`, `item_icon`, `power`, `attribute_chip`,
  `danger_skulls`, `cost_chip`, `cost_row`, `portrait`, `token`, `ghost`, `trade_row`, `rich_button`,
  `risk_button`. C1, D1 and K1 are in. The layout probe is in `tests/screenshot.gd` (`-- --check`).
  Jewels and the Vaal orb keep sharing (34,10): jewels are rare in our loot and live in the armory, orbs in the stash.
- **Wave 2 done:** F1 to F6, F8 to F10, and B1, B11, B12, B15. The strip is pills and counted chips
  (`attention()` entries carry `icon` and `word`; perks are one entry), the guide is pips, an icon and a short
  line (`GuideRules` steps and goals have `short` and `cell`), the beacon (`Beacon`, screens answer
  `guide_rect(step id)`) brackets the exact control, news carries icon `parts` (see `Stronghold._news`) and the
  bar shows the most important news of a burst (`UiKit.headline`), the counters carry storage bars and
  warnings, the top bar has the Ctrl+B keycap, modals show give > get, and sounds come in families (a new
  `done_chime.ogg`; bad news rings a low bell). `tests/run_all.sh` now runs the layout check too.
- **Wave 3 done:** S1, S7, W2, W3, W7, D2, B13, B14, plus the region tabs' padlock and flag from K8. The
  stronghold map has two road rows below the gate (`WALL_ROW`, `ROWS`) where raiders march in; building
  names carry level pips; the campfire (`FIRE_CELL`) holds idle workers and free builders; a gold "!" marks
  the tavern, library and infirmary when they wait for you; the keep gets the green arrow when its upgrade
  is worth doing. The world map draws skulls, the loot fill, padlocks, "?", scouting hourglasses, flags,
  tiers and warbands that tell their story; the guide beacon brackets the target plot or place.
- **Wave 4a done:** C2 to C12, W1, W4, W5 (and D9, the late warning as a track). The Company tab is faces with
  badges, power pills, the doll with upgrade arrows, the stat sheet as icons, attribute chips that are the
  training toggles, perk cards, hover to compare, one-line armory rows with building icons and requirement
  chips. The war table has the send bar (pips, time, food, Send by risk), icon enemies and damage shares,
  faces in the warband. Reports store `enemies`, `killed`, `taken_by_type` and `advice` (Combat's advice as
  numbers) and draw them; old reports keep their sentences. Tavern cards have faces, attribute bars, trait
  arrows and price buttons. Words at rest on the Company tab: 197 before wave 0, 74 now.
- **Wave 4b done:** S2 to S6, S8, D3, D4, K4, K9. `StrongholdRules.effect_stats(kind, level)` gives each
  building's effects as icon, value and tooltip; panels show now vs next (old value, chevron, new value in
  gold), the price as cost chips, and what blocks it as icons (`_blocks`: padlock and keep stage, a busy
  builder with the time until one is free, "~20m" until the stores can pay). The overview is a ledger (net
  gold per hour, store bars with rates, figures for workers and builders, the walls and the rivals' mood).
  The build list is a palette of tiles; worker places are figures to click. Patients, the drill master and
  constructions are rows of icons. The raid card is a face-off (raiders vs walls and faces, 10 pips, Pay
  green only when the walls fall, a split shield with what a break-in costs). Anger is a fuse burning to a
  bomb, a stretch per angry place. The forge keeps a result card (mod pips, what the orb did, the power
  change or "Equip on X", the next orbs one click each); salvage reads "[anvil] 2 spare > [iron] +9".
  Wounds now store `start`, so healing shows as a ring. Words at rest on the stronghold overview: 115
  before wave 0, 24 now; the build list 45.
- **Wave 5a done:** K2, K3, K5, K6. The forge has an orb shelf (a slot per kind in `ItemCraft.ORBS` order with
  the stack count, ghost slots for orbs you have none of, padlock and forge level) and the picked orb's verbs
  as glyphs (`ORB_VERBS`). Items show their mods as dots (`UiKit.mod_pips`, `Glyph.draw_mods`: rarity color,
  gold for the forge's, rings for room) and the picked orb marks what it would add, take off or reroll. The
  market rows have a stock bar, a price gauge (`UiKit.gauge`) with a chevron, and a gold frame on the good
  deal (`UiKit.outline`); the keep's needs are one row with Buy. The trophy hall is a wall of banners and
  plaques with bonus glyphs and the company total. Words at rest: forge 84 to 53, market 72 to 42, trophy
  hall 79 to 33.
- **Wave 5b done:** D5, D6, D7. The library shows the skill as a PoE2 gem linked to its sockets (filled:
  click to remove; open gold ring: click to see only support gems; locked: padlock and library level), the
  tags as icons (`UiKit.tag_icons`, `Tiles.TAG_ICONS`) and "Needs a bow" with the no-entry sign when the
  skill does not work. The fighter picker shows faces, the skill as a small gem (an open socket when none)
  and a green dot when a stash gem would help. Gems were already drawn by kind and color since wave 1 (D6).
  Words at rest in the library: 96 to 63.
- **Wave 5c done:** K7, K8, W6, D8. The warband list is a formation board: home row (greyed with an hourglass
  or a broken heart), your back and front rows facing the enemy's front and back; click a face to send or keep
  home, the small arrow switches rows; before scouting the enemy side is three "?" figures and Scout. Waystones
  are cards (tier, rarity frame, up to four mod glyphs) with a versus strip and a loot row. Regions have their
  ground color and tab glyph; a closed region is fogged with a gate and the castle and war table it needs.
  `Combat.simulate` keeps the walls' life per round (`walls.track`), defense reports store `wall_track`,
  `rounds` and each defender's `down_round`, and the walls panel shows the last attack as a strip with
  broken hearts (`Stronghold.last_defense()`); for an hour the road shows bones and a sack, or rubble and a
  dark gate. Words at rest: expedition 95 to 47, war table 57 to 53.
- **Wave 5d done:** F7, C13. Welcome back is a ledger (`Modal.custom`): the hourglass and time away, the stores
  as icons and changes (`away_report.stores`), one tile per kind of news that goes there on click, and the
  most useful still-possible news action as the green button. Items show a PoE2-style card as their tooltip
  (`ItemTip.attach`, `ItemTip.card`): rarity header, requirements in red when the fighter lacks them, mods in
  magic blue (the forge's in gold, unused ones grey with "?"), and a footer with the face, the power change
  and the top three stat changes.
- **All waves are in (November 29), ahead of the December 6 cutoff.** Next: LAN co-op.

Mockups (made by the reviewers in Godot or with the real tiles) are in `docs/show_dont_tell/`. They are
sketches, not final art.

## Why

The friend sees the game for the first time at the LAN, from the corner of his eye, while PoE2 has his
attention. Today the game explains itself in sentences: the status strip, the news bar, the building panels
and the badges are full of them. Good games do it the other way: what you can do (the **affordance**) is shown
by a cue (the **signifier**), the same cue means the same thing everywhere (a **visual language**), light and
landmarks point where to go (**signposting**), information sits in the world itself (**diegetic UI**), and the
first level teaches by doing (a **wordless tutorial**).

For Exile Idle that means:

- A glance answers "is anything waiting, and when do I look again" from shapes, icons and numbers, not words.
- The maps carry the state: a building being built looks like a building site, raiders are on the road,
  a farm that was plundered looks empty.
- One icon has one meaning in the whole game. Time is always an hourglass, locked is always a padlock.
- Shapes never contradict the words. A raid the walls will hold must not look like danger.
- Words do not vanish, they move: into tooltips, hover cards, the item card and the news feed.

## What the reviewers found

Words visible at rest per screen (numbers not counted), and the reviewers' estimate after their proposals:

| Screen | Now | After |
|---|---|---|
| Frame when busy (top bar, status strip, news bar) | 67 | 14 |
| Frame at first start | 44 | 13 |
| Welcome back | 75 | 12 |
| Company tab (roster, fighter, armory) | 160 | 48 |
| War table, place not scouted | 105 | 45 |
| War table, scouted, 6 fighters | 140 | 50 |
| Report, victory / defeat | 33 / 66 | 8 / 12 |
| Tavern | 165 | 45 |
| Stronghold overview | 116 | 8 |
| Build list | 122 | 25 |
| A building panel (keep, barracks, infirmary) | 94 to 110 | 13 to 15 |
| Forge | 160 | 45 |
| Expedition | 138 | 60 |
| Walls during a raid | 135 | 25 to 70 |
| Library (whole panel) | 210 | 70 |

Three patterns show up on every screen:

1. **Sentences where an icon and a number would do.** "Now: Stone walls: the gate has 700 life and 300
   armour..." is three numbers. "Raiders coming: defend or pay" is a chip. "+307% power" repeats the word
   power twelve times on one screen.
2. **The same idea looks different on each screen.** Time is "back in 14m", "takes 12m", "3m left" and a
   bar. Locked is "(locked)", "Locked", "Needs Castle" and grey text. Power change is "+307% power" in the
   armory and "(+149% power)" in the library.
3. **Shapes that contradict the words.** A raid the walls hold at 100% gets a red border, a warning triangle,
   an orange title and a red news dot. Send stays green at 0% win chance. The tavern shows five green Hire
   buttons. A full store is shown by color alone.

The reviewers also found real bugs (see [Bugs](#bugs-found-along-the-way)). The worst: the frame is wider than
1280 px in busy states and on Windows, so the right edge of every screen is cut off.

## The visual language

![The visual language](show_dont_tell/vocabulary.png)

### Icons: one meaning each

Cells are (column, row) in the Kenney 1-Bit Pack (`colored_transparent_packed.png`). These become named
constants in `Tiles` so no screen picks its own.

| Meaning | Icon | Used for |
|---|---|---|
| Gold, provisions, timber, stone, iron | (41,3), (33,16), (6,2), (0,13), (43,5) | Every amount, price, gain or loss of a resource |
| Time left | hourglass (39,12) + "45m" | Runs, construction, healing, raiders, drill master, market swing |
| On its way | gold ring on maps (drawn), 2 px fill bar under pills and cards | The same progress, shown where it happens |
| Something waits here | gold "!" bubble (36,13) | Over a building or place on a map |
| Do this next | gold corner brackets + gold arrow (30,20) | The guide (the beacon) |
| Level up, a perk to pick | crown (43,2) | Portrait badge, strip chip, report |
| Upgrade | filled green arrow (28,21) = do this one; outline (28,20) = possible | Item upgrades, doll slots, recommended building upgrade |
| Better / worse / same | chevron (23,20) green, chevron (25,20) red, "=" (40,20) dim, always with a number | Power, stats, perks, supports, rates per hour |
| Power | gold number in a gold frame (drawn) | Fighters everywhere; the word "power" goes to the tooltip |
| Locked by progress | padlock (0,10) + what opens it (keep stage icon or level digit) | Plots, buildings, regions, sockets, orb slots, plaques |
| Does not fit | no-entry (37,21) + the missing thing (bow icon, "Dex 24" chip) | Item requirements, a skill without its weapon |
| Not known yet | "?" (37,13) over a grey person (24,0) | Not scouted, raiders without a watchtower |
| Unlocks | key (32,11) | Only in "next level unlocks ..." previews |
| New | gold dot on the item's corner | Armory rows, stash |
| Empty slot | dashed outline (36,12); gold + (36,20) when you can fill it now | Plots, gear slots, sockets, plaques, orb shelf, worker places |
| Danger | 0 to 3 skulls (38,11), toned; no skull = easy | Map places, panel header (with the word once) |
| Odds | 10 pips + the number | Win chance, the walls' hold chance |
| Walls vs raid | shield (39,4): whole green = holds, cracked orange = close, split red = falls | Strip pill, gate, raid card, news, report |
| A fight | crossed sticks (30,11) | Map at the fight, report, news |
| Won / pulled back / lost | your flag (17,9); the same flag dimmed + down chevron; skull sign (36,21) | Reports, news |
| Taken place | your flag (17,9) | World map, trophy hall banners |
| Hostile | red tint + red ground shadow on the unit's own icon | Raiders on the stronghold map |
| Damage types | physical (26,11), fire (15,10), cold (28,12) blue, lightning drawn bolt, chaos (41,20) purple | Stats, enemies, reports, supports |
| Wounded / went down | broken heart (41,10) | Portrait badge, report, patients |
| Healing, infirmary, treat | red cross (43,11) | Infirmary, Treat button |
| In a bed | bed (5,8) | Barracks beds, infirmary beds |
| Warband | group (44,16) | Strip pill, Send button, whole-company bonuses |
| Worker | figure (43,16): gold = working, dim = idle | Stronghold map, worker places |
| Builder | shovel (42,5) | Construction pill, busy builders |
| Being built | scaffolding (3,5) + ring | Stronghold map |
| Loot | sack (45,4) | Warbands coming home, reports |
| Report, news | scroll (33,15) | Strip chip, All news button |
| Mood | faces (35,14) calm, (38,14) restless, (36,14) angry | Raid anger, company morale |
| War table | (17,7) | Only the building |
| Region road | signpost (14,7) | Region entrance on the world map |
| Orbs | transmute (47,13), augment (33,10), regal (44,13), alchemy (32,10), exalt (43,13), chaos (43,12), annul (39,13), divine (44,12), vaal (34,10), essence (46,13) | Forge, stash, news; the currency category uses chaos (43,12), not the coin |
| Gems | drawn hexagon in the attribute color (red Str, green Dex, blue Int); pale = uncut; gold = uncut spirit | Library, stash, armory |
| Attributes | chip with a red, green or blue stripe + "Str 24" | Fighter, requirements, tavern |
| Ctrl+B | a keycap with a light: green ring (27,21) ready, hourglass starting, warning (35,21) off | Top bar |
| Sound / muted / close | (38,16) / (37,16) / (40,13) | Top bar, guide |
| A building | its own map icon | "Goes there": stash rows, chips, news |

Fighter portraits, one per background, never a cell an enemy uses: farmhand (25,1) straw tint, poacher (31,2)
green tint, hedge knight (28,0), witch (24,1) purple tint, deserter (26,0), brawler (24,3), monk (25,4),
sellsword (31,3), captive (24,0).

### Colors

| Color | Means | Rule |
|---|---|---|
| Gold | Yours, in progress, power, recommended | A gold outline marks the good choice without a second green button |
| Green | Gain, better, safe | The filled green button is the one main action of the screen, and only when it is safe |
| Orange | Soon, close, risky, full | |
| Red | Danger, loss | Always with a shape: skull sign, split shield, "!", down chevron |
| Dim | Hint, not now, away | 35% for away fighters and idle workers |
| Rarity, damage colors | As in PoE2 | Already in `Tiles` |
| Str red, Dex green, Int blue | Attributes | Only as a stripe, never as text color, always with the 3 letters (they clash with good and bad) |

Buttons carry risk: **green** = go, it is safe; **plain** = think first; **danger style + skull** = you will
likely lose. Send, Pay, Hire and Use follow this.

### Shapes (the kit)

These are the reusable pieces. Each one is built once in `UiKit` and then used everywhere.

| Shape | Means | Where |
|---|---|---|
| Pill: icon + short text | A thing in the status strip | Strip, news bar |
| Pill with a bottom fill bar | On its way | Runs, construction, raiders |
| Outlined pill | Bad | The raid when the walls may fall |
| Badge: gold disc with a number | How many wait | Tabs, chips, orb stacks |
| Red badge with "!" | Something bad waits there | Tabs |
| Pips | Progress through a set | Building levels, first steps, mod room, odds (10) |
| Ring | Time running out, on a map | Construction, healing, warbands |
| Thin bar under a number | How full | Storage under the top bar counters, have/need under a price |
| Delta: chevron + number | Better or worse | Everywhere power or a stat changes |
| Cost chip | Resource icon + number; red + have/need bar when short | Build, upgrade, hire, buy |
| Token | Portrait + first name + corner badges (level, state, role) | Roster, tavern, war table, reports, raid card |
| Verdict shield | Whole, cracked, split | Everything about a raid |
| Beacon | Gold brackets + arrow on the exact control | The guide |
| Ghost slot | Dashed outline where something will appear | Empty armory, orb shelf, sockets |
| Give -> get row | What a choice costs and returns | Modals (salvage, tear down, sell), market |
| Item card | PoE-style tooltip: rarity header, mods, unmet requirements in red, "for Zora" deltas | Armory, forge, market, trophies, library |

### Motion

- **Pop once** when something arrives or changes (UiKit.pop): the power number counts up after Equip, a
  pip fills, a padlock opens.
- **The beacon** bobs for 2 seconds, then holds still.
- **The Ctrl+B keycap** presses down in sync with the sound; it blinks orange when the item was not read.
- **Maps redraw on a timer**, never every frame: rings and walkers once a second, raiders once a minute.
- **One soft pulse** when a state flips (raiders appear, the shield changes).
- No loops, no flashes, no shake. Pillar 1: PoE2 keeps its frames.

### What stays words

- Names: fighters (first name), items (in rarity color), places, wounds, buildings on the map.
- Verbs on buttons: Equip, Send, Hire, Pay, Buy, Sell, Use, Put up, Build, Upgrade, Treat, Scout, Work,
  Cancel, Tear down, Dismiss.
- Numbers that decide: win chance, "7 of 10", prices, losses, durations.
- One word next to a symbol where the symbol alone is not enough: the outcome word in a report, the difficulty
  word in a panel header, the stage word next to a padlock, "Needs a bow".
- The guide's short step line (step 1 happens in PoE2, outside our window), "Ctrl+B", the four tab names,
  notices for a refused click, the questions in modals, one lore line per place, "DPS".

### Where the words go

- **Every icon has a tooltip.** That is where today's sentences go, nearly word for word. A test checks it.
- **The item card** (C13) carries what the armory rows say today.
- **Hover cards on the maps** carry a building's or place's full story.
- **First-sight words** (F10): the first time a chip kind appears it says "reports 2"; after one click it is
  the scroll and the number. Learned per PC in `Settings`.
- **The news feed** keeps the full sentences (as tooltips on icon rows). It is the log.

### Conflicts settled

The reviewers disagreed on a few things. Decisions:

| Question | Proposed | Decision | Why |
|---|---|---|---|
| Padlock | (12,9) and (0,10) | (0,10) | (12,9) reads as a jar or a battery at 14 px |
| Locked vs does not fit | padlock for both | Padlock = it opens later (progress). No-entry (37,21) = wrong fit (weapon, attributes) | Two different things to do: wait, or change gear |
| Key (32,11) | locked sockets | Only "unlocks" in previews | One locked symbol |
| Hourglass | (39,12), (40,12), (41,12) | (39,12) | Solid, reads best at 16 px |
| Banners | (17,7) meant war table, taken place, region entrance and banner | (17,7) war table only; (17,9) your flag (taken, won, trophy hall); signpost (14,7) region road | One meaning each |
| Level up | gold disc + arrow, or crown | Crown (43,2) | The green arrow already means "upgrade"; the report's "most damage" needs no icon (the bar shows it) |
| Wounded | red cross or broken heart | Broken heart (41,10) = wounded; red cross (43,11) = healing | The cross is the infirmary's icon |
| Power change | chevrons or arrows | Chevrons (23,20)/(25,20) + number | Arrows (28,21) mean "upgrade available", an action |
| Market cheap / dear | arrows | Gauge with a marker + gold outline on the good deal | Arrows already mean upgrade |
| Gold vs currency | both (41,3) | Currency category = chaos orb (43,12) | |
| Walls vs Shields item class | both (39,3) | Verdict shield (39,4); item class keeps (39,3) | |
| Gem vs augment orb | both (33,10) | Gems are drawn; (33,10) = augment | |
| Fire vs anger | flame (15,10) for both | Fire keeps the flame; anger is the mood face | |
| Area tag vs cold | (28,12) for both | Cold keeps the snowflake; area is drawn rings | |
| Work button vs iron | pickaxe (43,5) for both | Work uses the worker figure (43,16) | Iron keeps the pickaxe |
| Portraits | two lists, some cells were enemies | List above, checked against every enemy icon | (27,3) is the Frost King |

Still open: Jewels and the Vaal orb both use (34,10). Jewels are rare in our loot; pick a new cell for them
when K1 is built.

## The first hour without a manual

This is World 1-1 for Exile Idle. Each step shows where to click with the beacon, and the result teaches the
next symbol. The guide line says what in 2 to 4 words; the brackets say where.

1. **"Ctrl+B an item in PoE2."** The brackets sit on the Ctrl+B keycap; a dashed ghost row waits in the
   armory. He presses Ctrl+B: the keycap presses, a sound plays, the item lands where the ghost was, the first
   of six pips fills.
2. **"Equip it."** The brackets jump to the green Equip button. The doll slot shows the green arrow. On click
   the slot fills and the gold power number pops and counts up. *He learns: gold number = strength.*
3. **"Raid Millbrook."** The War Table tab is bracketed; on arrival Millbrook is picked and Send is bracketed.
   A gold walker leaves Home on the map, and the same figure appears in the strip as a pill with a filling bar.
   *He learns what a timer looks like.*
4. **"Build a lumber camp."** On the base the brackets go to the first "+" plot, then to Build. Scaffolding
   and a ring appear; the builder walks from the campfire; a shovel pill appears in the strip. When it is done:
   a pop, a worker figure, smoke, and the timber rate turns green.
5. **"Read the report."** The warband comes home carrying a sack. Its pill turns into a scroll chip in place,
   with the win jingle, and the beacon moves onto it.
6. **"Hire a fighter."** The brackets go to the Tavern tab, then the captive's Hire button.

After that the same symbols keep teaching:

- A crown on a portrait = a perk to pick. The perk cards show the power gain.
- A "Dex 24" chip next to a no-entry sign sits beside the fighter's own "Dex 9" chip with the training
  chevron: train Dex. Hovering the chip lights the fighter's Dex chip.
- Skulls next to a place, "?" silhouettes and a Scout button teach scouting.
- Raiders appear on the road outside the gate; the single strip pill pulses once; the shield says if the walls
  hold. Pay turns green only when the shield is split.
- Ghost orb slots and the Ctrl+B keycap invite the first orb; the result card offers the next orbs.
- An empty gold socket in the library pulses when a fitting gem arrives.
- After a keep upgrade, padlocks turn into "+" plots with a pop.

## Plan per screen

Effort: S = small, M = medium, L = large. The wave is the suggested order (see [Order of work](#order-of-work)).

### Frame: top bar, status strip, news, guide, modals, sounds

![Frame today (top) and proposed (bottom)](show_dont_tell/frame_before_after.png)

![First start with the beacon](show_dont_tell/frame_first_start.png)

| ID | Change | Replaces | Effort | Wave |
|---|---|---|---|---|
| F1 | **Status strip as pills and counted chips.** Timers are pills with a fill bar. The raid is one pill: verdict shield + time, outlined red only when the walls fall. Attention chips become icon + count (crown 3, upgrade 3, scroll 2, + 1, ...), so all of them fit; the perk chips merge into one. | Every sentence in the strip, the doubled raid chip, "+8", "No warbands out", "Nothing waiting". Fixes the overflow (B1). | M | 2 |
| F2 | **Guide beacon.** Gold brackets + arrow on the exact control, tab first, then the control. The maps bracket a cell themselves. | "on an empty plot", "at the tavern", "Click an empty plot (+) to build", the whole-tab pulse | M | 2 |
| F3 | **Guide line.** 6 pips + the target's icon + 2 to 4 words. Goals: flag + place icon + "Take Wolfwood" + its difficulty word. Hide is an X. During the first steps, chips and badges for later steps stay hidden. | "First steps 4/6: Build a lumber camp on an empty plot", "Hide guide" | S | 2 |
| F4 | **News bar as an icon line.** "[fight] Ashford Village [coin]+70 [provisions]+25". The headline is the most important unseen news of the last minute (Sfx priorities) + "+12". The action button is a normal button, not green. The feed uses the same rows; the sentence is the tooltip. | Sentences cut off mid-word; "Nobody gets stronger from it right now"; a second green button | M | 2 |
| F5 | **Counters carry their warnings.** A thin storage bar under each resource, orange with a tick when full. A red "!" on gold or provisions when wages are unpaid or fighters are hungry. Hourglass + time when it runs out within the hour. Clicking a counter goes to the fix. | "Wages unpaid!", "Hungry!", "Gold runs low", "Low on provisions", "store full" chips; color-only full stores | S | 2 |
| F6 | **Top bar.** Ctrl+B keycap with a light, speaker icon, tab badges red with "!" when something bad waits there. Saves about 80 px. | "Ctrl+B ready / starting / off", "Sound"; the raid hidden inside the Stronghold "5". Fixes the Windows overflow. | S | 2 |
| F7 | **Welcome back as a ledger.** Hourglass + "Away 5h 30m", one row of resource changes, one clickable tile per kind (won, upgrades, level ups, items, raid), and the most useful action as the button. | 75 words of replayed news | M | 5 |
| F8 | **Modals show the trade.** A give -> get row: salvage [item] -> [iron] 12; tear down [building] -> [timber] +20 [stone] +10 [worker] 3. The consequence shrinks to one dim line. | 20 to 30 words per modal | S | 2 |
| F9 | **Sound families, each with a visual twin.** Ctrl+B answer + keycap; finished (built, scouted, healed) one chime + the pill leaving; fight result + the pill turning into a scroll; level up + crown pop; danger: the raid bells, plus a lower bell for bad news. | "Built" reusing the upgrade sound; silent bad news (B12) | S | 2 |
| F10 | **First-sight words.** The first time a chip kind appears: icon + one word. After one click: icon + count. | Permanent words on every chip | S | 2 |

![Welcome back as a ledger](show_dont_tell/frame_welcome_back.png)

### Company: roster, fighter, armory

![Company today (top) and proposed (bottom)](show_dont_tell/company_before_after.png)

| ID | Change | Replaces | Effort | Wave |
|---|---|---|---|---|
| C1 | **Power change as chevron + number** (`UiKit.delta`). Used by the armory, library, forge, perks, trophies. | "+307% power", "(+149% power)", "+0% power" | S | 1 |
| C2 | **Power pill.** The gold framed number on cards, header and perks. Upgrades: green arrow + count. | The word "power" (12 times), "2 upgrades" | S | 4 |
| C3 | **Portraits with corner badges.** A face per background, a level disc, and one state badge: crown (perk), hourglass + dimmed face (away), broken heart (wounded), bed (in the infirmary). Ready has no badge: calm means ready. First name + role icon under it. | "Level 1 Farmhand", "Ready", "Level up! Pick a perk", "Raiding X, back in 12m", "Broken arm, heals in 1h" | M | 4 |
| C4 | **Hover an item to compare.** The stat sheet shows chevrons on every stat it changes, the power pill shows the change, the doll slot it would go into gets a green border. | Reading badges row by row | M | 4 |
| C5 | **The doll points.** Green arrow on slots with an upgrade waiting; empty slots are a dark well with a silhouette; filled slots get a rarity background. | Nothing shows where to look | S | 4 |
| C6 | **Stat sheet as icons.** Life, ES, armour, evasion, block, crit, speed, skill: icon, value, delta. DPS stays, with one bar split by damage type. Resists: element icon, number, a bar filling toward 75. The fighter fits 720p without scrolling. | "OFFENCE", "Damage per second", "Attacks 1.20 per second", "RESISTS (MAX 75%)"; resists, Equip best and perks below the fold | M | 4 |
| C7 | **The attributes are the training toggles.** Three chips (Str, Dex, Int with a color stripe); the trained one is gold with a chevron. | "Ready, training at home", "TRAINING AT HOME" and a second Str/Dex/Int row | S | 4 |
| C8 | **Perk cards.** The stat icon, a big "+12%", the name small, and the power gain. Learned perks become icon chips. | "New level! Pick one perk:" and three sentence buttons | S/M | 4 |
| C9 | **Requirements as chips.** No-entry + the missing "Dex 24" chip, or the bow icon. | "Needs 24 Str, 24 Dex", "Quivers need a bow." | S | 4 |
| C10 | **One-line armory rows, icon filters.** No class/ilvl line (the icon shows the class; ilvl goes to the card). A gold dot for new. Sell = coin + price ("Sell 164" on hover). Filters are icons + counts. 12 rows fit instead of 8. | "Rings, ilvl 73" on every row, word filters | S | 4 |
| C11 | **Stash rows point at their building.** A quiet button with the building's icon (forge, library, war table) + one word; dimmed with a padlock when it is not built. Worn by: the wearer's small face. | "Use it at the forge", "A gem: build a library to use it", "worn by Hakon" | S | 4 |
| C12 | **Wound row.** Broken heart, wound name, hourglass + time, the bed lit "x1.5" in an infirmary bed. Treat = flask icon "-30%". | "In an infirmary bed: heals 1.5x as fast." | S | 4 |
| C13 | **Item card tooltip in PoE style.** Rarity header, unmet requirements in red, mods in magic blue, "no effect yet" mods grey with "?", footer "For Zora" with the delta and the top 3 stat changes. Used everywhere an item shows. | The badge sentences, now a hover away | M | 5 |

### War table, world map, reports, tavern

![War table with the formation board and the pinned send bar](show_dont_tell/war_table.png)

| ID | Change | Replaces | Effort | Wave |
|---|---|---|---|---|
| W1 | **Pinned send bar.** Always visible under the panel: odds as 10 pips + % (from the picked warband, not the strongest six), or skulls + "?" when not scouted; hourglass + time; food; "[warband] Send 4". Green only when it is safe, plain when risky, danger + skull when deadly. Short on food: the food number turns red with a "+" that buys 10. | Send below the fold (B2), wrong "Looks easy" (B3), green Send at 0% (B4) | M | 4 |
| W2 | **The map shows the places' state.** 0 to 3 skulls over a place (easy shows nothing); loot left fills the place icon from the bottom, plundered share in ash grey; padlock for locked; "?" for not scouted; hourglass while scouting; your flag when taken. Names stay; "Easy", "Deadly", "Locked" go. | 25 state words on the map; the loot bar that reads as an underline (B14) | S | 3 |
| W3 | **Warbands tell their story.** One figure per fighter (up to 3, then "+n"), the walked road turns solid gold, the fight mark at the place, winners carry a sack home, beaten ones walk red with a broken heart; a sack pip at Home until the report is read. Redraw twice a second on a timer. | "Ashford Village, back in 14m" as the only cue; the per-frame bob (B10) | S/M | 3 |
| W4 | **Report as a picture.** Outcome flag + word; enemy portraits greyed when killed; your fighters as tokens with badges (crown = level up, broken heart, red cross); a "took" bar by damage type with "!" on a weak resist; advice as at most two chips with numbers ("[armour] 76%"). Sentences in tooltips. | 33 to 66 words per report | M | 4 |
| W5 | **Tavern cards.** Portrait, Str/Dex/Int bars, life, traits with up/down arrows, wage "[coin] 28/h", "Hire [coin] 140". One green Hire (the best fit). A disabled Hire shows why: bed "6/6" or a red coin. Header: beds, hourglass to new faces. | 165 words, five green Hire buttons (B5) | M | 4 |
| W6 | **Formation board.** Your back and front rows face the enemy's front and back. Click a token to send or keep home; the home row is greyed with hourglass or broken heart. Not scouted: three "?" silhouettes and "Scout [coin] 10". Reused for expeditions, raids and reports. | The list of fighters and the list of enemies | L | 5 |
| W7 | **Small.** Badges on the Reports and Expeditions tabs; tier number on a place icon's corner; one lore line per place; drop the green cactus (6,1) that reads as a tree. | | S | 3 |

![Reports as a picture: a defeat and a victory](show_dont_tell/report.png)

![Tavern cards](show_dont_tell/tavern.png)

### Stronghold: map, buildings, workers

![The stronghold map showing state](show_dont_tell/stronghold_map.png)

| ID | Change | Replaces | Effort | Wave |
|---|---|---|---|---|
| S1 | **The map shows state.** Level pips under names; empty plots are dirt with a "+", gold only when something you can afford fits; padlock on locked plots; buildings being built sit under scaffolding with a ring and the builder; workers stand by their building (gold working, dim open place); working buildings smoke; idle workers sit at the campfire; "!" bubble where something waits. | "Lv 2", "Empty plot", "Locked", "Camp", the label collisions (B13) | M | 3 |
| S2 | **Now vs next as icons.** `StrongholdRules.effect_stats(kind, level)` returns icon, value and tooltip: keep "plots 4 > 6, builders 1 > 1, storage 250 > 500, gold +30/h > +45/h", changed values in gold. Used by the panel, the map hover card, the palette and the upgrade news. | The effect_text sentences | M | 4 |
| S3 | **Build list as a palette.** Tiles with icon, name, cost chips; the guide's pick is the one green tile; locked kinds in the same grid with padlock + stage. | ~122 words of descriptions | S/M | 4 |
| S4 | **Cost and blocks on the button.** Missing resources red + have/need bar; "takes 12m" -> hourglass 12m; "All builders are busy" -> shovel + hourglass + time until one is free; keep needed -> padlock + castle icon + "Castle"; "affordable in about 20m". Upgrade = arrow + "Upgrade". | Block sentences above the button | S/M | 4 |
| S5 | **Overview as a ledger.** Gold with net per hour (income minus wages); each resource bar "79 / 250" with rate and chevron; workers and builders as rows of figures; defense: walls pips + mood face + word. | The instruction line, worker source line, gold sentence | M | 4 |
| S6 | **Worker places are click targets.** Click an open figure to add, a gold one to remove; "= timber +45/h". | "+" and "-" buttons with a sentence | S | 4 |
| S7 | **Guide on the map.** A gold arrow over the target plot or building; only the recommended upgrade gets the filled green arrow, others the outline. | | S | 3 |
| S8 | **Patients, drill master, construction cards.** Name + broken heart + bed or hourglass + ring + "Treat [flask] -25%"; drill master armed figure "x3" + ring + coin price; construction card icon, bar, time, Cancel. | Sentences on each card | S | 4 |
| S9 | Optional: a stockyard by the keep with 0 to 4 crates per resource by fill. | | M | later |

### Forge, market, trophy hall, regions, expeditions, stash

![Forge, market, trophy hall and expedition](show_dont_tell/forge_market_trophies_expedition.png)

| ID | Change | Replaces | Effort | Wave |
|---|---|---|---|---|
| K1 | **One icon per orb** (`Tiles.ORB_ICONS`), used by `item_icon`. | Every orb drawn as the same coin | S | 1 |
| K2 | **Orb shelf like PoE2's currency tab.** Fixed slots with stack counts; missing orb = ghost slot; locked = padlock + forge level. Under the shelf: the picked orb's name + verb glyphs (rarity up, + adds, - removes, die rerolls, skull corrupts). | ~160 words in the forge | M | 5 |
| K3 | **Mod pips.** A dot per mod, rings for room (2 magic, 6 rare), gold dots for forge mods; the picked orb rings the dots it would change. | Mod counts in words | M | 5 |
| K4 | **The result card stays.** The crafted item stays on top with its new mod line, pips, the power change, "Equip on X" and the next orbs to use. | The item dropping out of the list (B7) | S/M | 4 |
| K5 | **Market rows.** Resource icon, stock bar, a price gauge with a marker, a gold outline on the good deal, "Buy [coin] 28", lot sizes x10 x50 x100, hourglass to the next swing. The needs row on top: next keep stage + what is missing + "Buy [coin] 240". | ~67 words | S/M | 5 |
| K6 | **Trophy hall as a wall.** A banner hook per castle (taken = your flag, not = dim "?"); plaques with the unique icon, bonus glyph and number; empty = ghost; locked = padlock + level; the company total as "[group] = [damage] +3% [life] +7%". | ~56 words | M | 5 |
| K7 | **Expedition as a waystone card.** Big tier number, rarity frame, up to 4 mod glyphs; a "versus" strip (curses next to your warband, monster boosts next to the enemies); loot row; effects summed by key. | ~138 words; the summary deduped by text (B8) | M | 5 |
| K8 | **Regions.** Tab glyphs (tree, dead tree, pine), padlock instead of "(locked)", your flag once the castle is taken; ground color per region; a locked region shows fog and a gate with the castle and war table icons it needs. | "(locked)", the locked map's words | M | 5 |
| K9 | **Salvage as give -> get.** "[anvil] 2 spare -> +13 [iron]"; rows "[anvil] +5 [iron]". | Salvage sentences | S | 4 |

### Walls, raids, library

![Raid on the stronghold map with the face-off card](show_dont_tell/raid_on_the_map.png)

| ID | Change | Replaces | Effort | Wave |
|---|---|---|---|---|
| D1 | **Verdict shield** everywhere a raid shows: strip pill, gate, raid card, news, overview, report, late warning. "Falls", not "Lost", before the fight. | Danger shapes on a raid the walls hold (B6) | S | 1 |
| D2 | **Raid on the stronghold map.** Raiders on the road outside the gate, their own icons red-tinted with a red shadow, an hourglass chip with the leader; without a watchtower grey "?" silhouettes; defenders on the wall beside the gate (open rings for those away); gate life bar. One redraw a minute. | A 10 px triangle | M | 3 |
| D3 | **Raid card as a face-off.** Shield + where they come from + time; raider icons with counts "vs" walls and defenders; 10 pips "7 of 10"; Pay with the price, green only when the walls fall, beside a split-shield "at risk" chip. Flavour and loss details in tooltips. | ~75 words under 50 words of blurb; two green buttons (B5) | S/M | 4 |
| D4 | **Anger as a fuse.** Mood face; a fuse with a stretch per angry place leading to a bomb; dim with an hourglass while raids cannot start (the reason in the tooltip). | The anger rule sentence on every visit | S | 4 |
| D5 | **Library as a PoE2 gem with linked sockets.** A drawn gem in the attribute color with its level; sockets filled, open (gold ring) or locked (padlock); tags as icons (spell, attack, bow, minion, area, projectile, element); a broken skill is a darkened gem + no-entry + the weapon it needs, "Needs a bow" stays. Click an empty socket to filter the stash to fitting supports. | Tags, "Supports (1 of 1)", "No room" on every card | M | 5 |
| D6 | **Gem icons by kind and color** in the stash and armory: cut skill gem in its color, smaller pale support, pale uncut, gold uncut spirit, level on the glyph. | One gem icon for all | S | 5 |
| D7 | **Fighter picker shows gems.** Role icon, first name, a small gem with level (open ring if none), a green dot when a stash gem would help. | "Nessa (Lightning Arrow 6)" | S | 5 |
| D8 | **Defense report where it happened.** A "Last attack" card on the walls panel; a strip of gate life falling round by round; broken heart where a defender went down; for an hour after: a broken gate and rubble after a loss, bones and a sack after a hold. Needs `raid.last_result`. | 55 to 105 words per defense report | M | 5 |
| D9 | **Late warning as a timeline.** A thin track under Send: raiders at 45m with the shield, the warband back at 1h10m after it, the shield split. | The 30-word warning | S | 4 |

![Library as a gem with sockets](show_dont_tell/library_gem.png)

## Bugs found along the way

These are wrong today, whatever we decide about the rest.

| ID | Bug | Where | Effort |
|---|---|---|---|
| B1 | The frame is wider than 1280 px: the status strip (sentences that cannot shrink) pushed the main column to 1344 px in busy states, and the top bar needs 1288 px ("Ctrl+B ready") or 1302 px ("starting") on Windows. The right edge of every screen is cut off (Sell, Tear down, All news, the volume slider). The game is always laid out 1280 wide on 16:9, so this hits the LAN PCs. | status_strip.gd, top_bar.gd | S (stopgap), F1 + F6 for good |
| B2 | With 6 ready fighters, the win chance and Send are below the fold at 720p. | war_table_screen.gd | S (stopgap), W1 |
| B3 | A place not scouted says "Looks easy" from the strongest six, not the picked warband: two unarmed fighters lost at an "Easy" toll road. | war_table_screen.gd, `WorldRules` guess | S |
| B4 | Send stays green at 0% or Deadly. | war_table_screen.gd | S |
| B5 | Several green buttons on one screen: the news action is always green; the tavern shows up to 5 green Hire buttons; Pay and Upgrade are both green when the walls may fall. | news_bar.gd, tavern_screen.gd, stronghold_screen.gd | S |
| B6 | A raid the walls hold still shows danger: red border, warning triangle, orange title, red news dot, orange chip. | stronghold_screen.gd, status_strip.gd, news | S |
| B7 | After a craft the crafted item drops out of the forge list; only a sentence remains. | stronghold_screen.gd `_craft_row` | S |
| B8 | The expedition summary dedupes by text instead of by effect key. | war_table_screen.gd | S |
| B9 | Uncut spirit gems can level any skill (`level_problem` ignores the gem kind). Not a PoE2 rule. | stronghold.gd | S |
| B10 | Constant redraws cost PoE2 frames: warband figures bob every frame; the guide's tab pulse redraws at 30 fps while a step points at another tab. | world_map.gd, top_bar.gd | S |
| B11 | After a burst of Ctrl+B the news bar shows the last item (an Essence), not the important one (a +300% ring). | news_bar.gd | S |
| B12 | Bad news is silent (hunger, desertion, a broken skill); "built" reuses the item-upgrade sound. | sfx.gd | S |
| B13 | Map labels collide: "Lumber Camp building" over "Empty plot", the Infirmary label touches Walls. | stronghold_map.gd | S |
| B14 | The loot-left bar is a 4 px gold line that reads as an underline. | world_map.gd | S (W2) |
| B15 | A full store is shown by color alone. | top_bar.gd | S (F5) |

## Order of work

Each wave is usable on its own; the game is never half switched.

| Wave | What | Contents | Size |
|---|---|---|---|
| 0 | **Bugs** | B1 to B13 as quick fixes (B14, B15 come with W2, F5) | about 13 S |
| 1 | **The kit** | Icon constants in `Tiles` (the table above, portraits, orbs, collisions fixed); `UiKit` pill, badge, delta, pips, ring, fill bar, cost chip, power pill, verdict shield, gem glyph, token, attribute chip, beacon; a tooltip for every icon; C1, D1, K1; the probe test (below) | 2 M + 3 S |
| 2 | **The frame** | F1 to F6, F8 to F10, guide targets per screen | 3 M + 6 S |
| 3 | **The maps** | S1, S7, W2, W3, W7, D2 | 2 M + 4 S |
| 4 | **The panels people use most** | 4a: C2 to C12, W1, W4, W5. 4b: S2 to S6, S8, D3, D4, D9, K4, K9 | about 9 M + 17 S |
| 5 | **The rest** | F7, C13, W6, K2, K3, K5 to K8, D5 to D8 | 1 L + 10 M + 2 S |

**Recommendation:** waves 0 to 3 before LAN co-op. They fix the bugs, give the whole game one vocabulary, and
change what the friend sees at every glance (the frame) and in the world (the maps). Then wave 4a (Company and
war table, the loop he uses most). Waves 4b and 5 after co-op, as time allows; the game works without them.

## How we check it

- **A probe test** (`tests/probe_layout.gd`, built on `tests/screenshot.gd`): walks the
  screenshot states, fails if any control ends past 1280 px, and prints the words visible at rest per screen,
  so we can compare with the table at the top.
- **Screenshots** at 1280x720 after each wave, plus one at 1920x1080 for icon sizes (16 px minimum, element
  icons 20 px, count badges at least 14 px text).
- **A fresh-eyes test**: give a screenshot to an agent that has never seen the game and ask three questions:
  what is waiting for you, what would you click next, what does this symbol mean. That is the closest we get to
  the friend before the LAN.
- **PoE2's frames**: no per-frame redraws on the maps or the frame; check with the monitor at the 30 fps cap.
- **Every icon has a tooltip**: the probe warns about an icon without one.

## Sources

The full reports and mockups were made in temporary review copies (`/tmp/review-show-*`), which go away with the
session. The curated mockups and the vocabulary sheet are kept in `docs/show_dont_tell/`.
