class_name Quips
extends RefCounted
## Short lines the fighters say on the overlay over PoE2 (docs/DESIGN.md, The overlay): when a warband sets
## out, wins, loses, levels up, when an item from PoE2 lands, when raiders come. A quip names its speaker and
## shows for a few seconds; never a sound. Pure functions of a news entry and the state, so both PCs in co-op
## pick the same line for the same news. How often they speak is the overlay's job (GAPS).

## Real seconds a quip stays on screen.
const SHOW_SECONDS := 7.0
## How much a quip matters: "big" may follow the last quip after a short pause, "normal" waits a while after
## any quip, "small" (routine wins, the road) only speaks into a long silence.
const WEIGHT := {
	"loss": "big", "raid_warning": "big", "raid_lost": "big", "level": "big", "upgrade": "big", "survivor": "big",
	"joined": "big", "hungry": "big", "unpaid": "big", "hello": "big",
	"win": "normal", "raid_held": "normal", "raid_coming": "normal", "built": "normal", "keep": "normal",
	"healed": "normal", "gem": "normal", "waystone": "normal", "stash": "normal", "junk": "normal", "skill": "normal",
	"send": "normal",
	"streak": "small", "idle": "small",
}
## Real seconds since the last quip before one of this weight may speak.
const GAPS := {"big": 10.0, "normal": 120.0, "small": 480.0}
## Real seconds before the same kind of quip comes again (60 unless named here).
const SAME_GAPS := {"idle": 900.0, "streak": 900.0, "hungry": 600.0, "unpaid": 600.0, "raid_coming": 300.0}
## News about an item speaks only on the PC that sent it (like the item sound).
const ITEM_EVENTS := ["upgrade", "junk", "gem", "waystone", "stash"]

## {place} becomes the place's name. Short: the overlay is narrow and PoE2 has the player's eyes.
const LINES := {
	"hello": [
		"I'll keep you posted over here. Go play.",
		"I'll shout over here when something happens.",
	],
	"send": [
		"Off to {place}. Save me a seat by the fire.",
		"{place}? I've seen worse. In mirrors.",
		"Boots on, blades out. Let's go.",
		"If I'm not back by supper, eat my share.",
		"To {place}! Someone bring the good rope.",
		"Loot first, questions never.",
		"We march! Slowly. My feet hurt.",
		"Tell {place} we're coming. Actually, don't.",
	],
	"win": [
		"{place} won't forget us. Or their pantry.",
		"That went well. Nobody tell them it was luck.",
		"Victory! I'd like mine in gold, please.",
		"Easy. Next time, something with teeth.",
		"We won. I lost a tooth. Worth it.",
		"They ran. We didn't. That's the trick.",
		"Carts full, boots muddy. Good day.",
		"Not a scratch. Well, small ones.",
	],
	"streak": [
		"Again? Fine. I'm starting to like {place}.",
		"Same place, same fools, same fun.",
		"They'll learn. Not today, but they'll learn.",
		"Back for seconds.",
		"We could do {place} in our sleep.",
		"Another round at {place}. On the house.",
	],
	"loss": [
		"We pulled back. Strategically. Very.",
		"{place} hits harder than it looks.",
		"Better gear, chief. Please. Soon.",
		"Nobody saw us run. Nobody important.",
		"Ow. Just... ow.",
		"We'll be back. After a nap and a better sword.",
		"They had more of them than we had of us.",
	],
	"healed": [
		"Patched up and ready. Mostly ready.",
		"Good as new. New-ish.",
		"I can feel my legs again. Both of them.",
		"Back on my feet. Point me at something.",
	],
	"level": [
		"I feel stronger. Or hungrier. Hard to say.",
		"Level up! Do I get a hat?",
		"Learned a thing or two. Mostly two.",
		"Getting good at this. Pick me a perk?",
		"More scars, more skill.",
	],
	"skill": [
		"New trick learned. Watch this.",
		"The library was worth it after all.",
		"I can do the glowy thing now.",
	],
	"upgrade": [
		"Now that's an upgrade. Hand it over.",
		"For me? You shouldn't have. Really, give it.",
		"Finally, something that isn't rusty.",
		"You found that out there? Nice work, exile.",
		"Shiny. Mine. Thank you.",
	],
	"junk": [
		"Pretty. Useless, but pretty.",
		"Into the armory it goes. Someday, maybe.",
		"Nobody here can use that. Keep looking.",
		"We'll find a use. Or a buyer.",
	],
	"gem": [
		"A skill gem! The library will love this.",
		"Teach me that one. Please.",
		"Glowing rocks with lessons inside. Neat.",
	],
	"waystone": [
		"A waystone. Far lands, here we come.",
		"Where does this one go? Somewhere bad, I bet.",
	],
	"stash": [
		"Into the stash. Count it twice.",
		"Was that a Divine? No. It never is.",
		"The smith loves a good orb.",
		"Stash it. Every coin counts.",
	],
	"built": [
		"Done! Smells like fresh timber.",
		"Another roof. Fewer drafts.",
		"The builders want a raise. Ignore them.",
		"It stands! Mostly upright.",
	],
	"keep": [
		"Look at us. A proper stronghold now.",
		"Bigger walls, bigger plans.",
		"The keep grows. So does my pride.",
	],
	"raid_warning": [
		"Riders from {place}! To the walls!",
		"Trouble from {place}. Big trouble.",
		"Raiders! Keep some of us home, chief.",
		"They're coming. Pay them or fight them.",
	],
	"raid_coming": [
		"Raiders from {place}. Let them come.",
		"Visitors from {place}. The walls say hello.",
		"More raiders? The walls are bored.",
	],
	"raid_held": [
		"They broke on our walls. Good walls.",
		"Sent them home crying. Back to work.",
		"Walls held. Drinks are on {place}.",
	],
	"raid_lost": [
		"They got in. Count what's left.",
		"We'll make {place} pay for that.",
		"Lost some stores. Not our pride. Well, some.",
	],
	"joined": [
		"Reporting for duty. Where's my bed?",
		"I was told there'd be gold.",
		"Point me at the enemy. And the food.",
		"New here. Already like it. Mostly.",
	],
	"survivor": [
		"Thought I was fish food. Thanks for the hand.",
		"Is it over? Where am I? Who are you?",
	],
	"hungry": [
		"Food, chief. Any food.",
		"My stomach is louder than the raiders.",
		"We're eating boots next.",
	],
	"unpaid": [
		"No coin, no swing. Just saying.",
		"Wages, chief. The tavern wants paying.",
		"I fight for gold. Remember gold?",
	],
	"idle": [
		"We're just sitting here, chief.",
		"Anyone want to raid something? Anyone?",
		"I've sharpened this sword four times.",
		"The fire's nice. Raiding is nicer.",
		"Send us out. I'm going soft.",
	],
}

## A few lines in a fighter's own voice, mixed in when they speak.
const BACKGROUND_LINES := {
	"castaway": {"win": ["Better than the wreck."], "send": ["Anything beats the beach."]},
	"farmhand": {"win": ["Easier than mucking out a barn."], "send": ["Smells like home out there."]},
	"poacher": {"win": ["Clean shots. Clean pockets."], "send": ["Quiet now. I'll do the hunting."]},
	"hedge_knight": {"win": ["For honor! And the loot. Mostly honor."], "send": ["A knight rides! Well, walks."]},
	"witch": {"win": ["The bones said we'd win. Smug bones."], "send": ["The stars say go. I asked nicely."]},
	"deserter": {"win": ["Running toward a fight. Odd feeling."], "loss": ["Running away. That I know."]},
	"brawler": {"win": ["Fists first, questions never."], "send": ["Finally. My knuckles were bored."]},
	"monk": {"win": ["Balance restored. Also their noses."], "send": ["The road is the lesson."]},
	"sellsword": {"win": ["Paid in full. Again?"], "send": ["Coin up front, as always."]},
	"captive": {"win": ["Free and fighting. Beats a cage."], "send": ["Out of the cage, into the fight."]},
}


## Which quip a news entry calls for, or "" for none.
static func event_of(news: Dictionary) -> String:
	var text := str(news.get("text", ""))
	match str(news.get("kind", "")):
		"win":
			if news.get("about", "") == "defense":
				return "raid_held"
			return "streak" if news.get("quiet", false) else "win"
		"loss":
			return "raid_lost" if news.get("about", "") == "defense" else "loss"
		"level":
			return "level" if text.contains("reached level") else "skill"
		"upgrade":
			return "upgrade"
		"item":
			# The item's kind (ItemStats.category) rides along on the news entry.
			match str(news.get("category", "")):
				"gem":
					return "gem"
				"waystone":
					return "waystone"
				"currency", "other":
					return "stash"
			return "junk"
		"built":
			return "built"
		"keep":
			return "keep"
		"raid":
			return "raid_warning"
		"raid_safe":
			return "raid_coming"
		"healed":
			return "" if news.get("quiet", false) else "healed"
		"bad":
			if text.contains("provisions ran out"):
				return "hungry"
			if text.contains("unpaid"):
				return "unpaid"
		"info":
			if text.contains("joined the company"):
				return "joined"
			if text.contains("crawled out of the wreck"):
				return "survivor"
	return ""


## Whether a quip of this event may speak now: since_last is the real seconds since the last quip shown,
## since_same the real seconds since the last quip of this same event.
static func may_speak(event: String, since_last: float, since_same: float) -> bool:
	var weight: String = WEIGHT.get(event, "normal")
	return since_last >= float(GAPS[weight]) and since_same >= float(SAME_GAPS.get(event, 60.0))


## The report a win or loss news entry tells about (made in the same moment), or {}.
static func report_of(state: Dictionary, news: Dictionary) -> Dictionary:
	for report in state.get("reports", []):
		if is_equal_approx(float(report.at), float(news.get("at", -1.0))) and str(news.get("text", "")).contains(str(report.location_name)):
			return report
	return {}


## The fighter who says it: the one the news is about, else someone who was there (the best fighter after a
## win, a wounded one after a loss), else anyone. Fighter id, or "" with no fighters at all.
static func speaker(state: Dictionary, news: Dictionary, event: String) -> String:
	var fighters: Dictionary = state.get("fighters", {})
	var link: Dictionary = news.get("link", {})
	if link.has("fighter") and fighters.has(link.fighter):
		return link.fighter
	var report := report_of(state, news)
	var lines: Array = report.get("fighters", []).filter(func(l: Dictionary) -> bool: return fighters.has(str(l.get("id", ""))))
	if not lines.is_empty():
		if event in ["loss", "raid_lost"]:
			var hurt: Array = lines.filter(func(l: Dictionary) -> bool: return str(l.wound) != "" or l.down)
			if not hurt.is_empty():
				return str(hurt[0].id)
		var best: Dictionary = lines[0]
		for l in lines:
			if int(l.kills) > int(best.kills):
				best = l
		if event == "win" or event == "raid_held":
			return str(best.id)
		return str(lines[absi(int(news.get("id", 0))) % lines.size()].id)
	var ids: Array = fighters.keys()
	ids.sort()
	if ids.is_empty():
		return ""
	# Someone at home says what happens at home.
	var home: Array = ids.filter(func(id: String) -> bool: return str(fighters[id].get("status", "")) == "idle")
	var pool: Array = home if not home.is_empty() else ids
	return pool[absi(int(news.get("id", 0))) % pool.size()]


## The place a news entry is about, for {place}: the report's place, the raiders' place, else "".
static func place_of(state: Dictionary, news: Dictionary) -> String:
	var report := report_of(state, news)
	if not report.is_empty():
		return str(report.location_name)
	var incoming: Dictionary = state.get("raid", {}).get("incoming", {})
	if not incoming.is_empty() and str(news.get("kind", "")).begins_with("raid"):
		return str(WorldRules.LOCATIONS.get(str(incoming.get("source", "")), incoming.place).name)
	return ""


## The line itself. seed_value picks it (the news id, so both PCs agree); recent lines are skipped while
## others are left. A line that needs a place it does not have is skipped too.
static func line(event: String, seed_value: int, background: String = "", place: String = "", recent: Array = []) -> String:
	var pool: Array = LINES.get(event, []).duplicate()
	pool.append_array(BACKGROUND_LINES.get(background, {}).get(event, []))
	if place == "":
		pool = pool.filter(func(l: String) -> bool: return not l.contains("{place}"))
	if pool.is_empty():
		return ""
	var fresh: Array = pool.filter(func(l: String) -> bool: return not l.format({"place": place}) in recent)
	if not fresh.is_empty():
		pool = fresh
	return str(pool[absi(seed_value * 7919 + event.hash()) % pool.size()]).format({"place": place})


## First name, as the overlay shows the speaker.
static func first_name(full: String) -> String:
	return full.split(" ")[0]
