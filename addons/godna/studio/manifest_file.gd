# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
extends RefCounted
## Reads and writes .gdna manifests for the studios' overrides, tracking influence and packed animations.

const PackedAnimation := preload("packed_animation.gd")


## Loads a manifest. Returns an empty Dictionary if it can't be read.
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary and data.has("format_version") else {}


## Saves a manifest in the same layout the exporter uses. Godot reads JSON numbers as floats, so whole numbers are
## written back without ".0".
static func write(path: String, data: Dictionary) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(_whole_numbers(data), "  ", false, true) + "\n")
	return file.get_error()


## Replaces the "overrides" block, or removes it if empty.
static func set_overrides(path: String, overrides: Dictionary) -> Error:
	return set_block(path, "overrides", overrides)


## Replaces a top-level block, or removes it if empty.
static func set_block(path: String, key: String, block: Dictionary) -> Error:
	var data := read(path)
	if data.is_empty():
		return ERR_FILE_UNRECOGNIZED
	if block.is_empty():
		data.erase(key)
	else:
		data[key] = block
	return write(path, data)


## The character's packed animations, as packed_animation.gd entries.
static func get_animations(path: String) -> Array[Dictionary]:
	return PackedAnimation.entries(read(path))


## Replaces the "animations" list, or removes it if empty.
static func set_animations(path: String, animations: Array[Dictionary]) -> Error:
	var data := read(path)
	if data.is_empty():
		return ERR_FILE_UNRECOGNIZED
	if animations.is_empty():
		data.erase("animations")
	else:
		data["animations"] = PackedAnimation.to_manifest(animations)
	return write(path, data)


static func _whole_numbers(value: Variant) -> Variant:
	if value is Dictionary:
		var out := {}
		for key in value:
			out[key] = _whole_numbers(value[key])
		return out
	if value is Array:
		return value.map(_whole_numbers)
	if value is float and is_finite(value) and value == floorf(value) and absf(value) < 1e15:
		return int(value)
	return value
