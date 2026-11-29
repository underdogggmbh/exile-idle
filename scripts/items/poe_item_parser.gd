class_name PoeItemParser
extends RefCounted
## Reads the text PoE2 puts on the clipboard when you copy an item.
## Handles both Ctrl+C (normal) and Ctrl+Alt+C (advanced, with mod tiers and roll ranges).
## parse() returns a Dictionary, or an empty Dictionary when the text is not an item.

const SEPARATOR := "--------"
## The long dash PoE puts between a mod header and its tags.
const LONG_DASH := "\u2014"
## Tags PoE appends to a mod line in brackets, for example "(implicit)".
const LINE_TAGS := "implicit|rune|enchant|crafted|fractured|desecrated|scourge"
const FLAG_LINES := ["Corrupted", "Unidentified", "Mirrored", "Sanctified", "Split"]

static var _re_header: RegEx
static var _re_range: RegEx
static var _re_level: RegEx
static var _re_tier: RegEx
static var _re_line_tag: RegEx
static var _re_attribute_req: RegEx


static func _ensure_regex() -> void:
	if _re_header != null:
		return
	_re_header = RegEx.create_from_string(
		"^\\{ (.+?) Modifier(?: \"([^\"]*)\")?(?: \\(Tier: (\\d+)\\))?(?: \\(Rank: (\\d+)\\))?(?: "
		+ LONG_DASH + " (.+?))? \\}$")
	_re_range = RegEx.create_from_string("(-?\\d+(?:\\.\\d+)?)\\((-?\\d+(?:\\.\\d+)?)-(-?\\d+(?:\\.\\d+)?)\\)")
	_re_level = RegEx.create_from_string("Level:? (\\d+)")
	_re_tier = RegEx.create_from_string("\\(Tier (\\d+)\\)")
	_re_attribute_req = RegEx.create_from_string("(\\d+)(?: \\(unmet\\))? (Str|Dex|Int)\\b")
	_re_line_tag = RegEx.create_from_string("^(.*) \\((" + LINE_TAGS + ")\\)$")


## Splits text that holds several copied items (like a test file) into single item texts.
static func split_items(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var current := PackedStringArray()
	for line in text.replace("\r\n", "\n").split("\n"):
		if line.begins_with("Item Class:") and not current.is_empty():
			out.append("\n".join(current).strip_edges())
			current.clear()
		if line.begins_with("Item Class:") or not current.is_empty():
			current.append(line)
	if not current.is_empty():
		out.append("\n".join(current).strip_edges())
	return out


static func parse(raw: String) -> Dictionary:
	_ensure_regex()
	var text := raw.replace("\r\n", "\n").replace("\r", "\n").strip_edges()
	if not text.begins_with("Item Class:"):
		return {}

	var item := {
		"item_class": "",
		"rarity": "",
		"name": "",
		"base_type": "",
		"item_level": 0,
		"required_level": 0,
		"requirements": {"str": 0, "dex": 0, "int": 0},
		"stack_size": 1,
		"max_stack": 1,
		"tier": 0,
		"gem_level": 0,
		"sockets": "",
		"granted_skill": "",
		"flags": [],
		"note": "",
		"properties": {},
		"mods": [],
		"roll_quality": -1.0,
		"advanced": false,
		"raw": text,
	}

	var sections := _split_sections(text)
	_parse_header(sections[0], item)
	item.advanced = text.contains("Modifier") and text.contains("{ ")

	var seen_item_level := false
	for i in range(1, sections.size()):
		var lines: Array = sections[i]
		var in_requirements := false
		var current_mod: Dictionary = {}
		var plain_lines := PackedStringArray()

		for line: String in lines:
			var stripped := line.strip_edges()
			if stripped.is_empty():
				continue

			# Advanced format: "{ Prefix Modifier "Name" (Tier: 2), long dash, Tags }" starts a mod.
			if stripped.begins_with("{") and stripped.ends_with("}"):
				current_mod = _parse_mod_header(stripped)
				item.mods.append(current_mod)
				continue
			if not current_mod.is_empty():
				current_mod.lines.append(stripped)
				continue

			if _parse_keyword_line(stripped, item, in_requirements):
				if stripped.begins_with("Item Level:"):
					seen_item_level = true
				if stripped == "Requirements:":
					in_requirements = true
				continue

			# Normal format and rune lines: "10% increased Attack Speed (rune)".
			var tag_match := _re_line_tag.search(stripped)
			if tag_match:
				item.mods.append(_make_mod(tag_match.get_string(2), "", 0, [], [tag_match.get_string(1)]))
				continue

			plain_lines.append(stripped)

		_handle_plain_section(plain_lines, item, seen_item_level, i == sections.size() - 1)

	_finish_mods(item)
	return item


static func _split_sections(text: String) -> Array:
	# Plain Arrays on purpose: packed arrays inside an Array get copied on access.
	var sections: Array = [[]]
	for line in text.split("\n"):
		if line.strip_edges() == SEPARATOR:
			sections.append([])
		else:
			sections[-1].append(line)
	return sections


static func _parse_header(lines: Array, item: Dictionary) -> void:
	var names := PackedStringArray()
	for line: String in lines:
		var stripped := line.strip_edges()
		if stripped.begins_with("Item Class:"):
			item.item_class = stripped.trim_prefix("Item Class:").strip_edges()
		elif stripped.begins_with("Rarity:"):
			item.rarity = stripped.trim_prefix("Rarity:").strip_edges()
		elif not stripped.is_empty():
			names.append(stripped)
	if names.size() >= 2:
		item.name = names[0]
		item.base_type = names[1]
	elif names.size() == 1:
		item.name = names[0]
		item.base_type = names[0]
	var tier_match := _re_tier.search(item.base_type)
	if tier_match:
		item.tier = int(tier_match.get_string(1))


## Returns true when the line was a known keyword line and got stored on the item.
static func _parse_keyword_line(line: String, item: Dictionary, in_requirements: bool) -> bool:
	if line.begins_with("Item Level:"):
		item.item_level = int(line.trim_prefix("Item Level:").strip_edges())
		return true
	if line.begins_with("Requires:") or line == "Requirements:":
		var level_match := _re_level.search(line)
		if level_match:
			item.required_level = int(level_match.get_string(1))
		for m in _re_attribute_req.search_all(line):
			item.requirements[m.get_string(2).to_lower()] = int(m.get_string(1))
		return true
	if in_requirements:
		for attribute in ["Str", "Dex", "Int"]:
			if line.begins_with(attribute + ":"):
				item.requirements[attribute.to_lower()] = int(line.trim_prefix(attribute + ":").strip_edges().split(" ")[0])
				return true
	if line.begins_with("Level:"):
		var level := int(line.trim_prefix("Level:").strip_edges().split(" ")[0])
		if in_requirements:
			item.required_level = level
		else:
			item.gem_level = level
		return true
	if line.begins_with("Stack Size:"):
		var parts := line.trim_prefix("Stack Size:").strip_edges().replace(",", "").split("/")
		item.stack_size = maxi(1, int(parts[0]))
		if parts.size() > 1:
			item.max_stack = maxi(1, int(parts[1]))
		return true
	if line.begins_with("Sockets:"):
		item.sockets = line.trim_prefix("Sockets:").strip_edges()
		return true
	if line.begins_with("Grants Skill:"):
		item.granted_skill = line.trim_prefix("Grants Skill:").strip_edges()
		return true
	if line.begins_with("Note:"):
		item.note = line.trim_prefix("Note:").strip_edges()
		return true
	if line in FLAG_LINES:
		item.flags.append(line)
		return true
	return false


## Leftover lines: either item properties ("Physical Damage: 48-82") or, in the normal
## format, explicit mods. Description and flavor text gets ignored.
static func _handle_plain_section(lines: PackedStringArray, item: Dictionary, after_item_level: bool, is_last: bool) -> void:
	if lines.is_empty():
		return
	if not after_item_level:
		for line in lines:
			var colon := line.find(": ")
			if colon > 0:
				item.properties[line.substr(0, colon)] = line.substr(colon + 2).replace(" (augmented)", "")
		return
	if item.advanced:
		return
	if item.rarity not in ["Magic", "Rare", "Unique"]:
		return
	# Normal format: a section of mod lines has numbers in it, flavor text usually does not.
	var with_digits := 0
	for line in lines:
		if _has_digit(line):
			with_digits += 1
	if with_digits == 0 or (is_last and with_digits * 2 < lines.size()):
		return
	var kind := "unique" if item.rarity == "Unique" else "explicit"
	for line in lines:
		item.mods.append(_make_mod(kind, "", 0, [], [line]))


static func _parse_mod_header(header: String) -> Dictionary:
	var m := _re_header.search(header)
	if m == null:
		return _make_mod("explicit", "", 0, [], [])
	var kind_words := m.get_string(1).to_lower()
	var kind := "explicit"
	for candidate in ["prefix", "suffix", "implicit", "unique", "enchant", "rune", "crafted"]:
		if kind_words.contains(candidate):
			kind = candidate
			break
	var tags: Array = []
	if m.get_string(5) != "":
		for tag in m.get_string(5).split(","):
			tags.append(tag.strip_edges())
	return _make_mod(kind, m.get_string(2), int(m.get_string(3)), tags, [])


static func _make_mod(kind: String, mod_name: String, tier: int, tags: Array, lines: Array) -> Dictionary:
	return {"kind": kind, "name": mod_name, "tier": tier, "tags": tags, "lines": lines, "text": ""}


## Turns "94(60-100)% increased Spell Damage" into "94% increased Spell Damage"
## and averages how good each roll was (0 = worst, 1 = best).
static func _finish_mods(item: Dictionary) -> void:
	var quality_sum := 0.0
	var quality_count := 0
	for mod in item.mods:
		var display := PackedStringArray()
		for line in mod.lines:
			var clean: String = line
			var dash_at := clean.find(" " + LONG_DASH + " ")
			if dash_at >= 0:
				clean = clean.substr(0, dash_at)
			for r in _re_range.search_all(line):
				var value := float(r.get_string(1))
				var low := float(r.get_string(2))
				var high := float(r.get_string(3))
				if high > low:
					quality_sum += clampf((value - low) / (high - low), 0.0, 1.0)
					quality_count += 1
				clean = clean.replace(r.get_string(0), r.get_string(1))
			display.append(clean)
		mod.text = "\n".join(display)
	if quality_count > 0:
		item.roll_quality = quality_sum / quality_count


static func _has_digit(line: String) -> bool:
	for c in line:
		if c >= "0" and c <= "9":
			return true
	return false
