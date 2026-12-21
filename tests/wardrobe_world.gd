extends SceneTree
## Run in three isolated profiles. Copy the first world's save into the
## second and third, with the mod disabled only for the third.
const WARDROBE := "res://world/characters/accessories/pony_wardrobe.gd"
const MAUD := "maud_pie"


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	if not FileAccess.file_exists("user://.stock-smoke"):
		quit(2)
		return
	var continuing := "--continue-copy" in OS.get_cmdline_user_args()
	var disabled := "--disabled" in OS.get_cmdline_user_args()
	if change_scene_to_file("res://world/ui/title_screen.tscn") != OK:
		quit(3)
		return
	await scene_changed
	while not current_scene.ready_for_entry: await process_frame
	var title := current_scene
	var newest: Dictionary = load("res://world/saves/save_catalogue.gd").newest(title._catalogue())
	if continuing == newest.is_empty():
		quit(4)
		return
	title.enter_game()
	await scene_changed
	var game := current_scene
	while not game.has_node("HitchMonitor"): await process_frame
	for frame in 240: await process_frame
	var actor: Node = load("res://world/characters/background/maud_pie.tscn").instantiate()
	actor.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(actor)
	var ok := exercise(game.wardrobe, actor, continuing, disabled)
	actor.free()
	if not ok:
		printerr("FAIL wardrobe world")
		quit(5)
		return
	print("WARDROBE_WORLD resumed=", continuing, " disabled=", disabled, " failures=0")
	game.pause_menu.quit_game()


func exercise(wardrobe: Node, actor: Node, continuing: bool, disabled: bool) -> bool:
	if root.get_node("Mods").is_active("maud_frock") == disabled: return false
	var builder := load(WARDROBE)
	var worn := not continuing
	if (actor.find_child("Wear_frock", true, false) != null) != worn: return false
	wardrobe.dress(actor, MAUD, "summer")
	var off: Array = wardrobe.taken_off().get(MAUD, [])
	if disabled:
		return "frock" not in off and "frock" not in builder.situation_line(actor)
	if off.has("frock") != continuing: return false
	var executor: Node = load("res://world/ai/pony_action_executor.gd").new()
	actor.add_child(executor)
	executor.bind(actor)
	var schema := load("res://world/ai/pony_action_schema.gd")
	var tag := "[put_on: frock]" if continuing else "[take_off: frock]"
	var decoded: Dictionary = schema.decode_tags(tag, MAUD, 1, {"capabilities": executor.capabilities()})
	if decoded.get("actions", []).size() != 1: return false
	executor.submit(decoded.actions, {}, 1, true)
	if executor.recent.is_empty() or executor.recent.back().status != "completed": return false
	wardrobe.dress(actor, MAUD, "winter")
	var line: String = builder.situation_line(actor)
	print("WARDROBE_ACTION ", tag, " ", line)
	if ("put away" in line) != worn or "frock" not in line: return false
	return (actor.find_child("Wear_frock", true, false) != null) == continuing
