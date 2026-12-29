# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
extends RefCounted
## The animations packed into a character (the .gdna's "animations" list), and the In place and Loop options the
## importer applies to them. Body Studio uses make_in_place() for its preview. The importer does the same in C++
## (extension/src/retarget_plugin.cpp); keep the two in step.
## [br]A manifest item is either the res:// path of an Animation (packed before 0.10.0) or an object:
## [code]{ "file", "animation" (in an AnimationLibrary), "name", "loop", "in_place", "autoplay" }[/code].

## Bones whose position is the character moving over the ground.
const ROOT_BONES: PackedStringArray = ["Root", "Hips"]
## How far (meters) a clip's root has to get from where it starts to count as moving.
const TRAVEL_MIN := 0.15
## In place keeps the hips' sway and takes out their slower movement: the average over this many seconds (about a
## walk cycle, so a step's sway averages out).
const SWAY_WINDOW := 1.0
## Samples a second for the hips' path.
const PATH_RATE := 60.0
## Characters Godot doesn't allow in an animation's name.
const BAD_NAME_CHARACTERS := ["/", ":", ",", "["]


## The manifest's "animations" list as entries: { file, animation, name, loop, in_place, autoplay }. Missing
## options are left out ("loop" then means as the file has it).
static func entries(data: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var items = data.get("animations", [])
	if not items is Array:
		return out
	for item in items:
		if item is String and not item.is_empty():
			out.append({ "file": item })
		elif item is Dictionary and item.get("file", "") is String and not item.get("file", "").is_empty():
			var entry := {}
			for key in ["file", "animation", "name"]:
				if item.get(key) is String and not item[key].is_empty():
					entry[key] = item[key]
			for key in ["loop", "in_place", "autoplay"]:
				if item.get(key) is bool:
					entry[key] = item[key]
			out.append(entry)
	return out


## Entries back into the manifest's list: a plain path when there are no options, as older GoDNA wrote.
static func to_manifest(list: Array[Dictionary]) -> Array:
	var out := []
	for entry in list:
		var item := {}
		for key in ["file", "animation", "name", "loop", "in_place", "autoplay"]:
			if entry.has(key) and not (key in ["in_place", "autoplay"] and entry[key] == false):
				item[key] = entry[key]
		out.append(item["file"] if item.size() == 1 else item)
	return out


## The name the character's AnimationPlayer gives an entry.
static func name_of(entry: Dictionary) -> String:
	if entry.get("name", "") != "":
		return entry["name"]
	var base: String = entry.get("file", "").get_file().get_basename()
	return base if entry.get("animation", "") == "" else "%s_%s" % [base, entry["animation"]]


## Removes the characters Godot doesn't allow in an animation name.
static func clean_name(text: String) -> String:
	for c in BAD_NAME_CHARACTERS:
		text = text.replace(c, "_")
	return text.strip_edges()


## The animations in a file: [""] for an Animation, the names in an AnimationLibrary (RESET left out), or [] if
## it's neither.
static func animations_in(file: String) -> PackedStringArray:
	var resource := _load(file)
	if resource is Animation:
		return PackedStringArray([""])
	var out := PackedStringArray()
	if resource is AnimationLibrary:
		for n in resource.get_animation_list():
			if n != &"RESET":
				out.append(n)
	return out


## The animation an entry points at, as it is in the file (not a copy), or null.
static func source(entry: Dictionary) -> Animation:
	var resource := _load(entry.get("file", ""))
	if resource is Animation:
		return resource
	if resource is AnimationLibrary:
		var wanted: String = entry.get("animation", "")
		if wanted != "" and resource.has_animation(wanted):
			return resource.get_animation(wanted)
		var names := animations_in(entry["file"])
		return resource.get_animation(names[0]) if not names.is_empty() else null
	return null


## The animation the character gets for an entry: the source, or a copy with its loop and in place options.
static func build(entry: Dictionary) -> Animation:
	var anim := source(entry)
	if anim == null:
		return null
	var loop: bool = entry.get("loop", anim.loop_mode != Animation.LOOP_NONE)
	var looped := loop != (anim.loop_mode != Animation.LOOP_NONE)
	if not looped and not entry.get("in_place", false):
		return anim
	anim = anim.duplicate()
	if looped:
		anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	if entry.get("in_place", false):
		make_in_place(anim)
	return anim


## How far the root gets from where it starts on the ground, in meters: the furthest point of its path, so clips
## that come back (a circle, a pivot) count too. The hips' sway isn't counted.
static func travel(anim: Animation) -> float:
	var most := 0.0
	if anim == null:
		return most
	for track in _root_tracks(anim):
		most = maxf(most, _track_travel(anim, track))
	return most


## Where the animation's first frame stands on the ground (X and Z of its Root plus its Hips). Previews move the
## character back by this, so every clip starts on the center: packs often start clips away from the origin, and one
## after another would drift off.
static func ground_start(anim: Animation) -> Vector3:
	var at := Vector3.ZERO
	if anim == null:
		return at
	for track in _root_tracks(anim):
		at += anim.position_track_interpolate(track, 0.0)
	return Vector3(at.x, 0.0, at.z)


## Keeps an animation on the spot. A clip that moves on its Root bone (Unreal's root motion) gets the Root's ground
## position fixed where it starts, which takes out all the travel, curves, turns and stops included, and changes
## nothing else. Otherwise the Hips carry the travel: the slow part of their path (averaged over SWAY_WINDOW) is
## taken out, so the sway and bounce stay. Either way the clip starts and ends where it started, for looping.
static func make_in_place(anim: Animation) -> void:
	if anim.length <= 0.0:
		return
	var tracks := _root_tracks(anim)
	var root_moves := false
	for track in tracks:
		if _bone(anim, track) == "Root" and _track_travel(anim, track) >= TRAVEL_MIN:
			root_moves = true
	for i in range(tracks.size() - 1, -1, -1): # from the end: a compressed track is removed and added again
		var track := tracks[i]
		var hips := _bone(anim, track) == "Hips"
		if hips and root_moves:
			continue # the Hips' offset from a moving Root is sway, not travel
		var path := _smooth_path(anim, track) if hips else PackedVector3Array()
		var start := anim.position_track_interpolate(track, 0.0)
		if anim.track_is_compressed(track):
			# Compressed tracks can't be edited: sample it into a new one at 30 frames a second.
			var track_path := anim.track_get_path(track)
			var keys := PackedVector3Array()
			var frames := maxi(ceili(anim.length * 30.0), 1)
			for f in frames + 1:
				var t := anim.length * f / frames
				var value := anim.position_track_interpolate(track, t)
				keys.append(value - _ground_offset(value, start, path, t / anim.length))
			anim.remove_track(track)
			var fresh := anim.add_track(Animation.TYPE_POSITION_3D, track)
			anim.track_set_path(fresh, track_path)
			for f in keys.size():
				anim.position_track_insert_key(fresh, anim.length * f / frames, keys[f])
			continue
		for k in anim.track_get_key_count(track):
			var value: Vector3 = anim.track_get_key_value(track, k)
			anim.track_set_key_value(track, k, value - _ground_offset(value, start, path,
					anim.track_get_key_time(track, k) / anim.length))


# How far a key (at `at`, 0 to 1 through the clip) is to be moved back on the ground: a Root key all the way to the
# start, a Hips key by its smoothed path's distance from the start.
static func _ground_offset(value: Vector3, start: Vector3, path: PackedVector3Array, at: float) -> Vector3:
	var d := value - start if path.is_empty() else _path_at(path, at) - path[0]
	return Vector3(d.x, 0.0, d.z)


# The furthest a track gets from its start on the ground (the Hips' sway left out).
static func _track_travel(anim: Animation, track: int) -> float:
	var most := 0.0
	if _bone(anim, track) == "Hips":
		var path := _smooth_path(anim, track)
		for p in path:
			most = maxf(most, Vector2(p.x - path[0].x, p.z - path[0].z).length())
		return most
	var start := anim.position_track_interpolate(track, 0.0)
	var steps := maxi(ceili(anim.length * PATH_RATE), 1)
	for i in steps + 1:
		var p := anim.position_track_interpolate(track, anim.length * i / steps) - start
		most = maxf(most, Vector2(p.x, p.z).length())
	return most


# A track's position sampled at PATH_RATE and averaged over SWAY_WINDOW. The window shrinks at both ends, so the
# path starts and ends where the track does, and a steady walk keeps its line.
static func _smooth_path(anim: Animation, track: int) -> PackedVector3Array:
	var n := maxi(ceili(anim.length * PATH_RATE), 1)
	var raw := PackedVector3Array()
	for i in n + 1:
		raw.append(anim.position_track_interpolate(track, anim.length * i / n))
	var half := int(SWAY_WINDOW * 0.5 * PATH_RATE)
	var out := PackedVector3Array()
	out.resize(n + 1)
	for i in n + 1:
		var h := mini(half, mini(i, n - i))
		var sum := Vector3.ZERO
		for j in range(i - h, i + h + 1):
			sum += raw[j]
		out[i] = sum / (2 * h + 1)
	return out


# A sampled path at `at`, 0 to 1 through the clip (clamped).
static func _path_at(path: PackedVector3Array, at: float) -> Vector3:
	var x := clampf(at * (path.size() - 1), 0.0, path.size() - 1.0)
	var i := mini(int(x), path.size() - 2) if path.size() > 1 else 0
	return path[i] if path.size() == 1 else path[i].lerp(path[i + 1], x - i)


static func _bone(anim: Animation, track: int) -> String:
	return anim.track_get_path(track).get_concatenated_subnames()


# Position tracks on Root and Hips with at least one key.
static func _root_tracks(anim: Animation) -> PackedInt32Array:
	var out := PackedInt32Array()
	for track in anim.get_track_count():
		if anim.track_get_type(track) == Animation.TYPE_POSITION_3D and anim.track_get_key_count(track) > 0 \
				and anim.track_get_path(track).get_concatenated_subnames() in ROOT_BONES:
			out.append(track)
	return out


static func _load(file: String) -> Resource:
	return load(file) if file != "" and ResourceLoader.exists(file) else null
