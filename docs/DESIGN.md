# Design notes

## The pitch

A mercenary company in a stronghold, fed by the loot you find in Path of Exile 2.
Think Battle Brothers with an RTS-style base. You recruit fighters, equip them with your real PoE2 drops
(the real stats matter), and send warbands on pillage runs while you play PoE2 on the main screen.
Two friends at a LAN party share one stronghold and one company.

Inspired by the PoE2 1.0 league, Conquerors of Wraeclast: armies, fortresses, sieges, commanders on missions.

## It is a second screen game

Both friends play PoE2 on the main screen; this game runs on the monitor next to it and gets glances. The friend
sees it for the first time at the LAN. Every screen is checked against these pillars
(the review and open fixes are in `docs/UX_REVIEW.md`):

1. **PoE2 comes first.** The game never takes focus, never competes with PoE2's sound, never costs PoE2 frames.
2. **Glance, then go.** In one second: is anything waiting for me, and when do I need to look again?
3. **Nothing is missed.** Whatever happens while you look at PoE2 is still there when you look back.
4. **A check-in takes 30 seconds.** The common actions are one click each.
5. **Learn by doing.** A new player always sees one clear next step, never a manual.
6. **Every drop matters.** Ctrl+B gets an answer you can hear, and the screen shows what the item did.

## Ground rules

- **One key is the only link to PoE2.** Hover an item in PoE2, press Ctrl+B, and it lands in the armory.
- **You never control a fight.** You gear, plan, build and decide. Fights resolve on their own from the real stats.
- **Glanceable.** A check-in takes about 30 seconds: collect finished runs, resend warbands, equip a flagged upgrade.
  Bigger decisions wait until you have a few minutes in town.
- **Wounds, not deaths.** Fighters who lose get wounded and heal over time. Nobody dies.
- **Every building has its own loop**, mechanics and purpose.

## Target

LAN party **Saturday Dec 12 to Monday Dec 14, 2026**, about 30 hours of play. PoE2 1.0 launches Dec 11 (PST).
Build deadline: Dec 11.

## Pace: built around PoE2

PoE2 gets about 90% of the attention. This game is built for a look every 10 to 30 minutes (after a map, in
town, on a loading screen) of about 30 seconds and a few clicks, and it must not punish an hour in a map or a
long boss fight. Three helpers make the company work while nobody watches:

- **Warbands keep going** (on by default; the toggle sits on the war table's send bar). After each win they go
  back by themselves, and come home only when something needs the player: the fight went wrong, someone is too
  hurt to go without them (the wounded heal at home and rejoin by themselves), the food ran out, or raiders are
  coming that the walls may not hold. **Stop** (news bar, war table, company) brings them home after the trip;
  **Here next** on another place sends them there from their next trip on.
- **Gear for fighters who are out.** Their fight is already decided, so a change counts from the next one. A
  Ctrl+B upgrade never waits for a warband to come home.
- **Plan it.** A building's next level that the stores or the builders cannot start yet starts by itself
  later. The guide treats a planned upgrade as done.

And it stays quiet. A routine win of a warband that keeps going files its own report and updates one news
line per streak, without a sound or a flash. Sounds that come from time passing play at most once per five
minutes per family (wins, growth, finished buildings); a healed fighter and returning scouts stay silent.
The player's own Ctrl+B answers, the raid bells and real trouble always sound.

Measured with a simulated player over 30 hours from the real start (`tests/test_pace.gd`, three runs each):

| Looks every | Fortress at | Company out raiding | Places taken | Clicks per look | Sounds per hour |
|---|---|---|---|---|---|
| 5 minutes | hour 18.5 | 72% | 7.7 | 0.9 | 4.5 |
| 15 minutes | hour 19.0 | 75% | 7.7 | 1.8 | 4.5 |
| 30 minutes | hour 18.8 | 71% | 8.0 | 3.3 | 4.4 |
| 60 minutes | hour 23.2 | 64% | 7.3 | 3.7 | 3.3 |
| 60 minutes, without the helpers | hour 25.9 | 39% | 4.0 | 3.3 | 2.5 |

Looking every 15 or 30 minutes is as good as every 5; once an hour keeps about 80% of the pace. The checks in
`tests/test_pace.gd` hold these lines.

## Pacing that follows PoE2

| PoE2 phase | What drops | What our game is about |
|---|---|---|
| Campaign, about 10 hours (Saturday) | Lots of low level gear, flasks, gems, little currency | Gear swaps nearly every check-in, cheap recruits, close targets, building the economy. The forge mostly salvages and repairs. |
| Maps (Sunday, Monday) | Fewer upgrades, more currency, waystones | Crafting with your orbs at the forge, waystone expeditions, rival castles, the final siege Monday night |

Our game's progress follows PoE2 progress on purpose: better drops make stronger fighters.

## The opening

Like PoE starts you on a beach with nothing, a new stronghold starts from nothing. Every start opens on a
title screen (your name, Continue, New stronghold, Play together, the story). A new stronghold plays the
story in five pictures: exiled on a prison ship, the wreck and the drowned, a burned fort above the beach,
the two worlds (PoE2 out there, Ctrl+B sends what you find home), and the road north to the Frost King.

Then you have one castaway with nothing on, a camp, a burned tavern, a fallen barracks (three can sleep by
the fire), 100 gold, a little food and no timber. The guide walks eight steps, each one needing the last:

1. Ctrl+B an item in PoE2 (no item yet: take a plain club from the wreck).
2. Equip it.
3. Clear the drowned off the wreck: a one-fight place that never strikes back. Its hull gives the timber,
   and a second castaway crawls out.
4. Read the report.
5. Rebuild the tavern with that timber, so people come looking for work.
6. Hire a fighter (the first face is always one you can afford).
7. Raid Millbrook Farm.
8. Build a lumber camp. Then the goals start, the first being to rebuild the barracks.

Saves from before the opening keep their old start and their old six steps.

## What you see

The friend sees the game for the first time at the LAN, mostly out of the corner of an eye. A screen full of
tabs, counters and systems on minute one is a reason to stay in PoE2. So a new stronghold shows only what the
next step needs, and the game appears piece by piece as it starts to matter. Progress is power and also what
is on the screen.

| When | What appears |
| --- | --- |
| Start | The Company tab, gold. A card says what the game is and that the bar above always shows the next step. |
| First item equipped | The War Table tab (only the wreck and Millbrook on the map), food. |
| The wreck cleared | Timber. |
| First report read | The Stronghold tab. The build list holds only what the camp can build. |
| Tavern rebuilding | The Tavern tab. |
| First hire | Keep going on the war table. |
| First building that makes things | Workers. Then the first steps are done: goals, co-op button, and the build list shows the next stage's buildings, locked. |
| A fighter reaches level 2 | Level ups and perks. |
| A place of tier 2 taken | Fire, cold, lightning and chaos: resistances on the fighter panel. |
| Keep 2 (the outpost), or the first raid | Stone and iron, raids and the defense row. |
| First gem, orb or waystone | The stash and its filter in the armory. |
| Library, or a fighter with a skill | Skills on the fighter panel. |
| War table 2 or a waystone | Expeditions. |
| War table 2 or tier 6 taken | The other regions. |

The map grows with the company: places up to one tier past the strongest taken are on it, the rest are a faint
"?" ("New on the map: ..." in the news when more appear).

Rules:

- Only what is shown changes. Every rule works the same whether its screen is out yet or not.
- Nothing disappears again: what appeared is kept in the save (`state.revealed`, `state.map_tier`).
- Each new tab or system is announced once in the news, and a short card at the top of its tab says what it
  is and why it matters (an icon, a title, two lines, Got it). One card at a time, once per PC: the friend
  who joins sees the cards for what the host already has, one per tab as they look around.
- A tab the player has not opened yet carries a gold "new" badge.
- Saves from before the opening see everything from the start, without cards.

## The overlay

PoE2 has the players' eyes, so a little of the game comes to PoE2's screen: a see-through window from the same
game that sits on top of PoE2, at the left edge a fifth of the way down (the player can drag it elsewhere).
It shows, in small cards:

- **What waits**, in words with the status chip icons ("2 reports", "Edda: pick a perk"), or "Nothing waits"
  and when the next thing happens. During the first steps also the next step, so a new player can follow the
  guide without leaving PoE2.
- **Each warband out**: the place, the time left, and a little road where the warband walks out, fights at the
  place and walks home. A loop and "x3" when it keeps going.
- **Raiders on their way**: from where, when, and whether the walls hold (in words and the shield).
- **What the last Ctrl+B did**, for a few seconds, only on the PC that sent it: the item, "+50%" and the face
  of the fighter who gains, or where it went in the stash.
- **Quips**: a fighter says a line when a warband sets out, wins, loses, levels up, likes an item, when raiders
  come, when a building is done, or after a long time with nobody out ("We're just sitting here, chief.").
  Big moments may speak soon after another quip, ordinary ones wait two minutes, routine ones (streak wins,
  boredom) wait eight; the same kind never comes back within a minute (`Quips.GAPS`, `SAME_GAPS`). Lines are
  picked from the news entry, so both PCs show the same line. A quip that comes up while the player is in the
  game window waits up to two minutes and is said when PoE2 is back in front. Never a sound.

PoE2 comes first:

- The window never takes focus: it is shown without activating and clicks do not activate it.
- Only the cards take clicks; everywhere else is not part of the window, so clicks reach PoE2. On the cards the
  mouse is the overlay's: the card under it gets a gold frame and a note at the bottom says what to do. A
  click opens that place in the game window (the warband's place, the walls, the fighter, what waits), and
  PoE2 keeps the focus. A drag moves the whole overlay, also to another screen, and it stays there.
- "Step aside" (off by default) makes the cards vanish while the mouse is near instead, so they never take a
  click; then they cannot be clicked or dragged.
- It shows only while PoE2 is in front (the Ctrl+B helper knows), redraws at most once a second, and never
  plays a sound.
- PoE2 must run in Windowed Fullscreen (or Windowed), like with any PoE overlay. It never reads or touches
  PoE2: it only draws on top.

Per PC in the top bar's overlay button: on or off, quips on or off, step aside, three sizes, Move it (shows it
without PoE2 running, to drag into place, then Done) and back to the left edge. It scales with the screen (1440p and 4K get bigger cards).

## Core loop

1. Recruit fighters at the tavern.
2. Equip them in the armory with PoE2 items.
3. Send warbands on pillage runs from the war table.
4. They return with gold, timber, stone, iron, provisions, captives, XP and wounds.
5. Resources build and upgrade the stronghold. Captives become workers or cheap recruits.
6. A stronger stronghold makes a stronger company.

## Resources

| Resource | Comes from | Used for |
|---|---|---|
| Gold | Pillage, the keep's income, market | Wages, hiring, construction |
| Provisions | Farm, pillage, tavern kitchen | Fighters at home eat 1.5 per hour each, raids pack some |
| Timber | Lumber camp, pillage | Construction |
| Stone | Quarry, pillage | Construction, walls |
| Iron | Salvaging PoE2 items, pillage, market | Forge, trophy hall and later upgrades |
| Renown | Victories, trophies | Better recruits, unlocks |

## Fighters

- **Background:** sets starting attributes, life, wage and likely traits.
  Examples: Farmhand (cheap, strong), Poacher (Dex, bows), Hedge Knight (Str, expensive), Witch (Int, spells),
  Deserter (balanced, low morale), Brawler (Str and Dex), Monk (Int and Dex), Sellsword (good, pricey).
- **Attributes:** Str gives life, Dex gives evasion and attack speed, Int gives energy shield and spell damage.
- **Traits:** small, clear effects. Tough (+life), Quick (faster attacks), Hawkeye (crit), Iron Jaw (shorter wounds),
  Greedy (higher wage), Fragile (less life) and so on.
- **Gear slots like PoE:** weapon, off hand, helmet, body, gloves, boots, amulet, two rings, belt, two flasks.
  Two-handed weapons block the off hand, quivers need a bow.
- **Requirements apply** (scaled down so fighters can use what drops): a high Dex bow needs a nimble fighter.
- **Item stats are fighter stats:** life, mana, energy shield, armour, evasion, block, resistances, damage by type,
  attack and cast speed, crit, life on hit and on kill.
- **Role follows the weapon:** melee, ranged or caster. Formation: front line takes hits, back line shoots and casts.
- **Levels and perks:** XP from runs and drilling, a perk choice per level.
- **Upkeep:** wages (gold) and food (provisions). Unpaid fighters lose morale; very unhappy ones desert.
- **Wounds:** for example "broken arm: 20% slower attacks for 2 hours". Healed in the infirmary.

## Pillage runs

- **World map:** villages, caravans, bandit camps, ruins and rival castles across 3 regions.
- **Scouting** shows enemy damage types, armour, evasion, resistances and numbers before you commit.
- **A warband** is 3 to 8 fighters in formation, plus provisions for the trip.
- **Runs take 15 to 90 real minutes.** The fight resolves round by round from the real stats,
  with a battle report afterwards ("Lightning hit hard, your resists were 12%").
- **Loot:** gold, resources, captives. Pillaged places recover slowly, so the company pushes further out.
- **Rivals strike back** when you hit them hard (see walls).
- **Waystones** (maps phase) open expeditions to far lands. Tier sets difficulty, mods carry over:
  pack size means more loot, "monsters deal extra fire damage" means exactly that.

## Buildings

Construction and upgrades take real time (5 to 60 minutes). You choose what to build on each plot;
the keep decides how many plots exist. Production buildings can be built more than once.

| Building | Purpose | Loop |
|---|---|---|
| Keep | Stronghold level, plots, stage (camp, outpost, keep, fortress) | Upgrade with gold, timber, stone to unlock plots and buildings |
| Tavern | Recruiting | Candidate pool refreshes every hour; renown brings veterans; captives show up as cheap hires |
| Barracks | Beds, wages, training | Idle fighters drill Str, Dex or Int for XP; a hired drill master triples it for an hour; morale depends on pay and food |
| Armory | Every PoE2 item lands here | Equip, compare, flagged upgrades; gear wears down on runs |
| Forge | Salvage, craft | Junk to iron, use PoE2 orbs (Transmute to Vaal) on stored gear; upgrades unlock orbs |
| War Table | World map and runs | Scout, plan warbands and formations, send, collect; upgrades add parallel warbands and reach; waystone expeditions |
| Infirmary | Wounds | Beds heal over time; PoE2 flasks become medicine that speeds it up |
| Farm | Provisions | Workers make food; runs and upkeep eat it |
| Lumber Camp | Timber | Workers make timber |
| Quarry | Stone | Workers make stone |
| Market | Trade | Sell spare items and resources, buy what you lack; prices shift every hour |
| Trophy Hall | Bonuses and renown | Uniques and banners of conquered castles give stronghold-wide bonuses |
| Walls (with watchtower) | Defense | Places you beat get angry and raid back; walls see them coming, hold the gate, and fighters left home defend; a tribute turns them back |
| Library | Skills | Skill gems become skills fighters learn; uncut gems are cut into skills or level them; supports modify them |

## How PoE2 items are used

| Item | Use |
|---|---|
| Weapons, armour, jewellery, quivers, shields | Fighter gear, with the real stats |
| Flasks, charms | Fighter flask slots, or medicine in the infirmary |
| Skill and support gems | Skills in the library |
| Currency | Crafting orbs at the forge; also sellable at the market |
| Waystones | Expeditions from the war table |
| Uniques | Gear with their effects, or trophies |
| Anything unwanted | Salvage for iron, or sell |

## Multiplayer

One PC hosts, the other joins over the LAN. One shared stronghold, one company, both send items and both play.
Every change goes through `Stronghold.apply()`, so the host owns the state: the joining PC sends its actions
and shows a mirror the host keeps up to date. How to start it at the LAN: `docs/LAN.md`.

## Build order

1. Fighters, armory, gear stats
2. Tavern, barracks, war table, pillage runs, combat
   - Phase 2.5 (done): UX polish for the second screen from `docs/UX_REVIEW.md`
3. Resources, construction with timers, plots, keep, farm, lumber camp, quarry, infirmary (done)
4. Forge, market, trophy hall, regions 2 and 3, waystone expeditions (done)
5. Walls and raids, library (done); LAN co-op (done)
6. Dec 11: test with real 1.0 items, build the .exe (the export preset and one-file .exe are ready since Nov 29)

If something has to give, raids and the library go last.

## Already built

- Ctrl+B helper and item reader (Nov 29)
- First stronghold map and economy (Nov 29), being reworked into the design above
- Phase 1 (Nov 29): fighters with backgrounds and traits, PoE gear slots, item mods turned into stats
  (local and global rules), attribute requirements, power score, armory with compare and equip
- Phase 2 (Nov 29): region 1 (Borderlands, 8 places, tier 1 to 7), scouting, warbands with front and back
  line, round-by-round fights from real stats with reports and win chance, raids in real time with offline
  catch-up, loot and plunder recovery, XP and level ups with perks and training focus, wounds, tavern with
  captives, beds, wages and morale, provisions. Balance check: a fresh unarmed company wins tier 1 and 2,
  the sample items win up to tier 6; the tier 7 keep needs a full armoured warband.
- Phase 2.5 (Nov 29): second screen polish. Status strip (first steps, then goals; warbands out with time
  left; chips for everything waiting), news bar and news feed with one-click actions (Equip, Send again, Undo),
  tab badges, welcome back card, quiet sounds with volume and mute, map shows Easy / Fair / Risky / Deadly,
  warband picked for you, Equip best, Gear and Stash, shared Theme with bigger text and readable contrast,
  30 fps cap, wide screens use the full width, window remembers its place and opens on the second screen,
  confirm before dismissing or selling a unique, save fallback and hourly backup, safer test runner.
- Phase 3 (Nov 29): the Stronghold tab, a top-down map of the base whose walls grow with the keep (fence,
  gate, stone walls, towers). Keep levels Camp, Outpost, Castle, Fortress set plots (4 to 10), builders (1 or 2),
  storage (250 to 2000 of each resource) and income. Core buildings with upgrades: barracks (beds 6 to 12,
  faster drilling), tavern (more faces, faster refresh, veterans), war table (2 to 4 warbands at once,
  cheaper scouting). Plot buildings: lumber camp, farm, quarry (workers make resources) and the infirmary
  (beds heal wounds faster, spare PoE2 flasks are medicine). Construction takes real minutes, can be
  cancelled for a full refund, plot buildings can be torn down. Workers: 4 to start, settlers with each keep
  upgrade, captives can be put to work. Fighters at home eat provisions; running out makes them hungry.
  Pacing (simulated player, tests/test_economy.gd): Outpost in the first hour, Castle around hour 10,
  Fortress around hour 18.
- Phase 4 (Nov 29): the forge uses real PoE2 orbs from the stash on stored gear (Transmutation, Augmentation,
  Regal, Alchemy at level 1; Exalted, Chaos, Annulment and Essences at 2; Divine and Vaal at 3). Crafted
  mods change the item's real numbers (local damage and defences) and are replayed on load. Salvage turns
  gear into iron, one click for everything spare (flasks stay as medicine). Currency of the same name
  stacks in the stash. The market trades lots of 10 at prices that swing every hour (cheap / dear) and
  pays more for sold items. The trophy hall puts uniques on display (bonus by item kind) and hangs the
  banner of every castle taken; both help every fighter. Regions 2 and 3: the Ashen Marches (tier 7 to 11,
  opens with war table 2 and Redcliff taken) and the Frostspire Peaks (tier 10 to 14, war table 3 and
  Blackfort), with new enemies and region tabs on the war table. Waystones become one-time expeditions
  (war table 2): tier 4 + 60% of the waystone tier, pack size and rarity mods add loot, monster mods and
  curses make the fight harder. Balance check with the sample items: wins up to tier 6 and the easier
  places of the Marches; castles and the Peaks need real map gear (final pass on Dec 11).
- Phase 5 (Nov 29, without LAN co-op): raids on the stronghold. Every win makes that place angrier, anger
  cools over time, and when it boils over (no raids before the Outpost, the first two hours, or within three
  hours of the last one) the angriest place sends raiders with its own enemies. They are announced 30 to 90
  minutes ahead (walls level), wait while the game is closed, and never kill: a lost raid takes a fifth of
  the gold and stores and leaves wounds; a held one leaves loot. Walls are a core building (palisade, stone
  walls with a watchtower that shows the raiders and the exact hold chance, towers, great walls): the gate
  takes the melee hits, archers on top shoot back, fighters at home defend, or a tribute turns raiders back.
  Alone, stone walls hold tier 3 to 4, towers tier 5 to 6, great walls about tier 8; castles need defenders.
  The library turns PoE2 gems into skills: cut skill gems are learned, uncut skill and spirit gems are cut
  into one of 18 real PoE2 skills or level it, cut support gems are matched by name, uncut ones engraved
  (damage, speed, area, crit, life, an element, minions). Spells make a fighter a caster, AoE skills hit
  nearby enemies, minion skills bring minions that fight in front, attack skills need the right weapon.
  The simulated careful player sees about 5 raids in 30 hours and holds them; the Fortress lands near hour 23.
- Review 2 fixes (Nov 29): see docs/UX_REVIEW.md. Attacks on the stronghold say whether the walls hold and
  offer Pay only when they may fall; the tribute is 40% of what losing would cost. Currency stacks count only
  their growth. Spells need a caster weapon for full damage. The market trades 10 to 100 per click without
  profit loops. A drill master at the barracks is the late gold sink.
- LAN co-op (Nov 29): Play together in the top bar (the gamepad). Host this stronghold, or join one the
  game hears on the network (or by address). The host applies both players' actions; the joining PC mirrors
  the state and its own save waits untouched. Items and news carry who did them; item sounds play only for
  the one who pressed Ctrl+B. After a restart the title screen's green button hosts or rejoins again; a lost
  host is retried every three seconds. Tested with two copies of the game (tests/coop_check.sh).
- The opening (Nov 29): title screen, the story, the start from the shore (see The opening). The economy
  sim plays from it: Outpost near hour 3, Castle near hour 10, Fortress near hour 19.
- Pace (Nov 29): built around PoE2 (see Pace): warbands keep going, gear for fighters who are out, planned
  upgrades, quiet routine news, sounds spaced per family. Measured for looks every 5 to 60 minutes.
- Polish pass (Nov 29): fights roll each enemy 20% stronger or weaker, so odds are graded instead of 0 or
  100%. The Marches moved up one tier. Raiders come at least one tier under your strongest taken place.
  Attacks have their own warning sound. Guide goals for a first orb, the market and the trophy hall.
- The overlay (Nov 29): a see-through window over PoE2 with what waits, warbands on the road, raiders, what
  the last Ctrl+B did, and the fighters' quips (see The overlay).
- What you see (Nov 29): a new stronghold starts with one tab and gold; tabs, counters, map places and
  systems appear as they start to matter, each with a news line and a card at the top of its tab (see What
  you see).

## Parked ideas

- Fighters dying (wounds only for now)
- Official PoE API for character data (needs GGG approval)
