# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
extends EditorPlugin
## Adds the GoDNA tab next to 2D, 3D and Script ("GoDNA Pro", "GoDNA Standard" or "GoDNA Lite", after the edition). The screen isn't built until it's first
## opened. Also creates the res://GoDNA folders if they're missing, and in GoDNA Pro the FileSystem dock's GoDNA
## entries for animation files (context_menu.gd, loaded by path since the other editions don't have it).

const StudioScreen := preload("studio_screen.gd")
const Icons := preload("icons.gd")

var _screen: StudioScreen
var _icon: Texture2D
var _menu # context_menu.gd (GoDNA Pro), untyped since the script may not be there


func _enter_tree() -> void:
	if StudioScreen.make_folders():
		EditorInterface.get_resource_filesystem().scan.call_deferred()
	_screen = StudioScreen.new()
	_screen.name = "GoDNA"
	EditorInterface.get_editor_main_screen().add_child(_screen)
	_make_visible(false)
	var menu_script := (get_script() as Script).resource_path.get_base_dir().path_join("context_menu.gd")
	if FileAccess.file_exists(menu_script):
		_menu = load(menu_script).new(_screen)
		add_context_menu_plugin(EditorContextMenuPlugin.CONTEXT_SLOT_FILESYSTEM, _menu)


func _process(_delta: float) -> void:
	if _menu:
		_menu.poll()


func _exit_tree() -> void:
	if _menu:
		remove_context_menu_plugin(_menu)
		_menu = null
	if _screen:
		_screen.queue_free()
		_screen = null


func _has_main_screen() -> bool:
	return true


func _make_visible(visible: bool) -> void:
	if _screen:
		_screen.set_shown(visible)


func _get_plugin_name() -> String:
	return StudioScreen.tab_name()


# The tab shows the icon at its native size, so scale it to 16 px at 100% editor scale.
func _get_plugin_icon() -> Texture2D:
	if _icon == null:
		_icon = Icons.get_icon(Icons.TAB)
	return _icon if _icon else EditorInterface.get_editor_theme().get_icon(&"Skeleton3D", &"EditorIcons")
