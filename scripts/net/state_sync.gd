class_name StateSync
extends RefCounted
## What changed in the game state since the last look, as a small patch, for LAN co-op.
## The host calls diff() with its state and sends the patch; the joining PC calls apply_patch() on its copy.
## Big collections (the armory, the fighters, the world, the buildings, the runs) are compared item by item,
## so an equipped ring sends one item, not the whole armory. Everything else is compared as a whole.
##
## A patch: {"set": {key: value}, "split": {key: {"changed": {id: value}, "removed": [id]}}}. Empty when
## nothing changed. Values are copies, so later changes on the host do not leak into a patch already sent.

const SPLIT := ["armory", "fighters", "world", "buildings", "runs"]

## key -> hash, or for SPLIT keys: key -> {id -> hash}. What the joining PCs have now.
var _hashes := {}


## The changes since the last call (everything on the first call). Remembers the state it saw.
func diff(state: Dictionary) -> Dictionary:
	var patch := {"set": {}, "split": {}}
	for key in state:
		var value: Variant = state[key]
		if key in SPLIT and value is Dictionary:
			var old: Dictionary = _hashes.get(key, {}) if _hashes.get(key) is Dictionary else {}
			var now := {}
			var changed := {}
			for id in value:
				var h := hash(value[id])
				now[id] = h
				if not old.has(id) or old[id] != h:
					changed[id] = _copy(value[id])
			var removed: Array = old.keys().filter(func(id: Variant) -> bool: return not value.has(id))
			if not changed.is_empty() or not removed.is_empty() or not _hashes.has(key):
				patch.split[key] = {"changed": changed, "removed": removed}
			_hashes[key] = now
		else:
			var h := hash(value)
			if not _hashes.has(key) or _hashes[key] != h:
				patch.set[key] = _copy(value)
				_hashes[key] = h
	if patch.set.is_empty() and patch.split.is_empty():
		return {}
	return patch


## Forgets what was sent: the next diff() sends everything.
func reset() -> void:
	_hashes.clear()


## Puts a patch into a state.
static func apply_patch(state: Dictionary, patch: Dictionary) -> void:
	for key in patch.get("set", {}):
		state[key] = patch.set[key]
	for key in patch.get("split", {}):
		var part: Dictionary = patch.split[key]
		if not state.get(key) is Dictionary:
			state[key] = {}
		var into: Dictionary = state[key]
		for id in part.get("changed", {}):
			into[id] = part.changed[id]
		for id in part.get("removed", []):
			into.erase(id)


## A short fingerprint of a whole state, the same on both PCs when they agree (keys sorted).
static func checksum(state: Dictionary) -> String:
	return JSON.stringify(state, "", true).md5_text()


## Bytes for the wire: compressed, with the plain size in front for decompress().
static func pack(value: Variant) -> PackedByteArray:
	var plain := var_to_bytes(value)
	var out := PackedByteArray()
	out.resize(4)
	out.encode_u32(0, plain.size())
	out.append_array(plain.compress(FileAccess.COMPRESSION_ZSTD))
	return out


## The value back from pack(). null when the bytes do not make sense.
static func unpack(data: PackedByteArray) -> Variant:
	if data.size() < 4:
		return null
	var size := data.decode_u32(0)
	if size <= 0 or size > 64 * 1024 * 1024:
		return null
	var plain := data.slice(4).decompress(size, FileAccess.COMPRESSION_ZSTD)
	if plain.size() != size:
		return null
	# Plain values only: bytes_to_var never makes objects.
	return bytes_to_var(plain)


static func _copy(value: Variant) -> Variant:
	if value is Dictionary or value is Array:
		return value.duplicate(true)
	return value
