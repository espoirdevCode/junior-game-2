# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
extends RefCounted
## A loaded character's import report, for the Characters drawer: what the importer built (from the "godna_report"
## meta it leaves on the character), whether the bones cover Godot's humanoid profile so animations retarget, and
## what to fix.

const REPORT_META := &"godna_report"


## How many things in the report need attention: warnings, plus required humanoid bones that are missing.
static func issues(character: Node3D) -> int:
	if character == null:
		return 0
	var report: Dictionary = character.get_meta(REPORT_META, {})
	return (report.get("warnings", PackedStringArray()) as PackedStringArray).size() \
			+ missing_bones(character, true).size()


## The bones of Godot's humanoid profile the character lacks; only the required ones if `required`.
static func missing_bones(character: Node3D, required: bool) -> PackedStringArray:
	var missing := PackedStringArray()
	var skeleton := _skeleton(character)
	if skeleton == null:
		return missing
	var profile := SkeletonProfileHumanoid.new()
	for i in profile.bone_size:
		if profile.is_required(i) == required and skeleton.find_bone(profile.get_bone_name(i)) < 0:
			missing.append(profile.get_bone_name(i))
	return missing


## Whether the character's report has what Map Bones needs (imported by GoDNA 0.10.0 or later).
static func can_map_bones(character: Node3D) -> bool:
	return character != null and character.get_meta(REPORT_META, {}).has("skeleton_bones")


## The report as BBCode. `shader_hint` is the Characters drawer's note on surfaces that could use GoDNA's shaders.
static func text(character: Node3D, shader_hint: String) -> String:
	if character == null:
		return "No character loaded."
	var out := PackedStringArray()
	var report: Dictionary = character.get_meta(REPORT_META, {})
	if report.is_empty():
		out.append("[color=#ffbf40]This character was imported by an older GoDNA, so the importer's report is "
				+ "missing. Reimport it (the button at the top left of its tile) to see it.[/color]\n")

	var warnings: PackedStringArray = report.get("warnings", PackedStringArray())
	var required := missing_bones(character, true)
	var count := warnings.size() + required.size()
	out.append("[b]%s[/b]" % ("Nothing to fix." if count == 0 else "%d thing%s to look at." % [count,
			"" if count == 1 else "s"]))

	# Retargeting: the bones Godot's humanoid profile needs.
	out.append("\n[b]Animation retargeting[/b]")
	var optional := missing_bones(character, false)
	if required.is_empty():
		out.append("All the bones Godot's humanoid profile needs are there, so Mixamo and other humanoid animations "
				+ "retarget onto this character.")
	else:
		var unmapped: PackedStringArray = report.get("unmapped", PackedStringArray())
		if not unmapped.is_empty():
			out.append("[color=#ff8060]GoDNA didn't recognise these humanoid bones: %s.[/color] " % ", ".join(unmapped)
					+ "Every bone is kept under its own name, so animations don't retarget onto this character yet. "
					+ "Click [b]Map Bones...[/b] below and pick which bone is which: GoDNA recognises Unreal's "
					+ "skeleton (MetaHuman, UE5 Mannequin and characters made for them) and Mixamo's by name, "
					+ "other skeletons need a map.")
		else:
			out.append("[color=#ff8060]Missing required bones: %s.[/color] Retargeted animations won't move these "
					% ", ".join(required) + "parts. Map them with [b]Map Bones...[/b] below, or rename those bones "
					+ "in the source character to match Unreal's or Mixamo's skeleton and re-export.")
	if not report.get("bone_map", {}).is_empty():
		out.append("Bones mapped by hand (Map Bones): %d." % report["bone_map"].size())
	if not optional.is_empty() and report.get("unmapped", PackedStringArray()).is_empty():
		out.append("Optional bones it doesn't have (fine, unless your animations use them): %s." % ", ".join(optional))

	if not report.is_empty():
		out.append("\n[b]Skeleton[/b]")
		out.append("%d bones kept of %d." % [report.get("bones", 0), report.get("bones_before", 0)])
		var removed: Dictionary = report.get("removed", {})
		var parts := PackedStringArray()
		for role in [["face", "face joints"], ["helper", "deformation helpers"], ["unknown", "unrecognised"]]:
			if removed.get(role[0], 0) > 0:
				parts.append("%d %s" % [removed[role[0]], role[1]])
		if not parts.is_empty():
			out.append("Removed: %s. Their skin weights moved to the nearest kept parent bone." % ", ".join(parts))
		var unknown: PackedStringArray = report.get("unknown_bones", PackedStringArray())
		if not unknown.is_empty():
			var shown := unknown.slice(0, 30)
			out.append("Unrecognised bones: %s%s. They follow their parent bone now; check their area in Bone "
					% [", ".join(shown), ", ..." if unknown.size() > shown.size() else ""]
					+ "Weights view (Camera drawer > Display) if something deforms oddly.")

		out.append("\n[b]Meshes[/b]")
		for mesh: Dictionary in report.get("meshes", []):
			var most: int = mesh.get("max_influences", 0)
			var cut: int = mesh.get("vertices_cut", 0)
			var line := "%s: up to %d bone%s per vertex" % [mesh.get("name", "?"), mini(most, 8),
					"" if most == 1 else "s"]
			if mesh.get("blend_shapes", 0) > 0:
				line += ", %d face shapes" % mesh["blend_shapes"]
			if cut > 0:
				var dropped := float(mesh.get("max_dropped", 0.0)) * 100.0
				line += ". [color=#ffbf40]%d vertices had up to %d; their smallest weights (%s) were dropped[/color]" \
						% [cut, most, "under 1%" if dropped < 1.0 else "up to %.0f%%" % dropped]
			var skipped: PackedStringArray = mesh.get("skipped", PackedStringArray())
			if not skipped.is_empty():
				line += ". Left out: %s" % ", ".join(skipped)
			out.append(line + ".")

	var motions: Array = report.get("motions", [])
	if not motions.is_empty():
		out.append("\n[b]Animation in its file[/b] (in its AnimationPlayer; Body Studio and Face Studio list it too)")
		for motion: Dictionary in motions:
			out.append("%s: %.1f s, %d bones, %d face shapes." % [motion.get("name", "?"), motion.get("seconds", 0.0),
					motion.get("bones", 0), motion.get("shapes", 0)])

	if not warnings.is_empty():
		out.append("\n[b]Warnings[/b] (also in the Output panel when it imports)")
		for w in warnings:
			out.append("[color=#ffbf40]•[/color] " + w)

	if not shader_hint.is_empty():
		out.append("\n[b]Materials[/b]")
		out.append(shader_hint)
	if not report.is_empty():
		out.append("\n[color=#ffffff80]Importer: %s.[/color]" % report.get("version", "?"))
	return "\n".join(out)


static func _skeleton(character: Node3D) -> Skeleton3D:
	var found := character.find_children("*", "Skeleton3D", true, false)
	return found[0] if found else null
