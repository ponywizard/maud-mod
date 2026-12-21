extends "res://world/characters/accessories/pony_wardrobe.gd"
## Personal clothing. The game still owns matching, action outcomes, gifts
## and seasonal layers. Only Maud's frock choice belongs to this mod.
const MAUD := "maud_pie"
const FROCK_KIND := "frock"
const MOD_ID := "maud_frock"
var _editing_stock := false
var _frock_edit: Dictionary


func _put_away() -> bool:
	if not is_inside_tree(): return false
	var mods := get_node("/root/Mods")
	return game != null and mods.game == game and mods.state(MOD_ID).get("put_away", false)


func wanted(id: String, season: String) -> Dictionary:
	var result := super(id, season)
	if id == MAUD and not _put_away(): result[FROCK_KIND] = 0
	return result


# The executor asks taken_off() which actions to offer. Provide a view of
# Maud's personal item without leaving a phantom item if the mod is removed.
func taken_off() -> Dictionary:
	var stock := super()
	if _editing_stock: return stock
	if not _frock_edit.is_empty(): return _frock_edit
	if not _put_away(): return stock
	var view := stock.duplicate()
	var items: Array = stock.get(MAUD, []).duplicate()
	items.append(FROCK_KIND)
	view[MAUD] = items
	return view


func give(pony_id: String, item_id: String, pony: Node3D = null) -> bool:
	_editing_stock = true
	var given := super(pony_id, item_id, pony)
	_editing_stock = false
	return given


func set_worn(id: String, spoken: String, on: bool) -> String:
	var item := spoken.strip_edges().to_lower().replace("_", " ").replace("-", " ")
	item = item.trim_prefix("my ").trim_prefix("the ").trim_prefix("your ")
	if id != MAUD or item not in ["frock", "dress", "blue frock", "slate blue frock"]:
		_editing_stock = true
		var changed := super(id, spoken, on)
		_editing_stock = false
		return changed
	# Give the stock matcher a private working list for this transaction.
	# Its native method mutates the dictionary returned by taken_off().
	var mods := get_node("/root/Mods")
	if game == null or mods.game != game: return ""
	_frock_edit = {MAUD: [FROCK_KIND] if _put_away() else []}
	var result := super(id, FROCK_KIND, on)
	_frock_edit.clear()
	if not result.is_empty():
		var state: Dictionary = mods.state(MOD_ID)
		state["put_away"] = not on
		mods.save_changed()
	return result


func dress(pony: Node3D, id: String, season: String) -> void:
	super(pony, id, season)
	if id != MAUD: return
	var entry := get_node_or_null("/root/Mods/maud_frock")
	if entry != null: entry.set_frock(pony, pony.get_meta("wardrobe", {}).has(FROCK_KIND))


static func situation_line(pony: Node) -> String:
	var line := super(pony)
	var identity := pony.get("identity") as Resource
	if identity == null or identity.get("id") != MAUD: return line
	var worn := pony.find_child("Wear_frock", true, false) != null
	var detail := "You are wearing your slate-blue frock." if worn else "Your slate-blue frock is put away."
	if line.begins_with("- You aren't wearing"): return "- " + detail
	return line + " " + detail
