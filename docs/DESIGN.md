# Design notes

## Target: LAN party edition

Built for a LAN party on the weekend of **Dec 12 to 13, 2026**, the weekend after Path of Exile 2 1.0
launches (Dec 11). 2 to 3 players run it on a second screen while playing PoE2.

Rules that follow from that:

- **Glanceable.** Nothing ever needs a click to keep going. Check in every 5 to 15 minutes,
  during a loading screen, in town, or after a death. Big readable numbers, sound only for big moments.
- **Paced for one weekend.** First reset after about 1 to 2 hours, several resets across the weekend.
  Offline progress matters less than in a normal idle game.
- **Own builds, shared goals.** Everyone has their own exile, tree and loot. The party shares a guild layer.
- **Reacts to PoE2.** Each PC reads its own PoE2 log file (read only) and turns real events into bonuses.
- **Zero setup on the night.** One Windows .exe, one player clicks Host, the others find the game
  automatically on the LAN.

## Core pitch

Your exile auto-fights through zones while you make the big decisions: crafting gear,
growing the passive tree, and choosing when to reset. Combat runs itself; the depth is in the build.

## ARPG systems, made incremental

- **Passive tree as the main upgrade screen.** A zoomable web of nodes. Keystones change
  the rules, for example "no life regen, but damage doubles per kill streak".
- **Socket links as multipliers.** A skill gem sits in an item, and each linked support gem
  multiplies it. Finding a 6 link is a huge power spike.
- **Orbs instead of gold.** Orbs drop from monsters and are spent to craft.
- **Affix crafting.** Items roll tiered prefixes and suffixes that can be rerolled, added or locked.
- **Maps with risk mods.** Map tiers are the zone ladder. Adding nasty mods like
  "monsters deal 40% more damage" multiplies the loot.
- **Corruption.** An irreversible gamble that makes an item amazing or bricks it.

## Party layer (LAN)

- **Guild boss.** One huge shared boss. Every exile chips at it all evening. When it dies, everyone gets loot
  and it comes back stronger.
- **Loot feed.** Big moments broadcast to everyone with a sound: "Daniel hit a 6 link", "Tom bricked his weapon".
- **Orb gifting.** Send orbs to a party member who needs them.
- **Party buffs.** A PoE2 event on one PC buffs the whole party for a few minutes.
- **Scoreboard.** Highest map tier, biggest hit, total guild boss damage.

Tech: Godot high level multiplayer over ENet. One player hosts, and the host owns the shared state
(guild boss, feed, scoreboard). Each player's own exile is simulated on their own PC.
Joining uses LAN discovery (UDP broadcast) so nobody types IP addresses. Hosting triggers a
Windows firewall prompt the first time.

## PoE2 hooks

Everything is read only and local. No memory reading, no input automation, nothing that could get an account banned.

### 1. Log file (real time, automatic)

PoE2 writes `logs/Client.txt` in its install folder. The game tails that file and reacts to new lines.
Auto detect the usual Steam and standalone paths, with a file picker as fallback.
Exact line formats need checking against a real PoE2 log, and again after 1.0 launches.

| PoE2 event | Idle game effect |
|---|---|
| Entered a new zone | Small orb trickle ("travel bonus") |
| New area generated, with its level | Your exile's zone level follows your real one for a while |
| Leveled up | Bonus passive point or a burst of loot for your exile |
| Died | "Revenge" buff: your exile deals double damage for 5 minutes |
| Idle in town or hideout | "Rested" bonus that builds up |
| Party chat command, for example `!boss` | Party wide action in the idle game |
| Any player levels up | Short party wide buff |

### 2. Clipboard (real time, when the player presses Ctrl+C on an item)

PoE2 copies the full item text when you press Ctrl+C over an item, which is how trade tools work.
The idle game watches the clipboard: copy a real drop and it becomes an "echo" in the idle game,
with its rarity and mods converted into an idle item.

### 3. Official API (later, not for the LAN)

GGG's API has PoE2 character data (gear, passives, skills), but it needs an OAuth app approved by GGG.
Too slow to arrange before the LAN, so it's a post LAN idea.

### What we cannot see

Loot drops, kills, damage, life, boss kills, map completion and stash contents are not in the log.
Those only come in through the clipboard (items) or not at all.

## Prestige

- **League reset.** Reset your exile, keep league points, and permanently unlock one league mechanic.
  For the LAN edition: 2 mechanics, for example rifts (bonus waves) and a delve style mine.
- Later, after the LAN: ascendancy, hideout, heist.

## Naming rule

Orbs, gems, classes and places get our own names, not Path of Exile's, so the game stands on its own.

## Build plan

| Dates | Milestone |
|---|---|
| Nov 30 to Dec 3 | Solo core: auto combat, loot with affixes, 3 orbs, crafting screen, save |
| Dec 4 to 6 | Passive tree (about 30 nodes), map tiers, first league reset, Kenney art and sounds |
| Dec 7 to 9 | LAN: host and join, guild boss, loot feed, orb gifting, scoreboard |
| Dec 10 | PoE2 log hooks, verified against a real log on launch day if needed |
| Dec 11 | Balance pass for a weekend, Windows .exe, test with 2 copies on one PC |
| Dec 12 to 13 | LAN party |

## Kenney packs to use

- Tiny Dungeon or 1-Bit Pack: heroes, monsters, zones
- Game Icons, Generic Items: orbs and loot
- UI Pack RPG Expansion: panels and tooltips
- Particle Pack, RPG Audio, Impact Sounds: game feel
