extends Node
## A disposable wardrobe host. Only mounted by the isolated test trees.
var world_context: Node = self
var state := {}
var wardrobe: Node


func _ready() -> void:
	wardrobe = load("res://world/characters/accessories/pony_wardrobe.gd").new()
	wardrobe.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(wardrobe)
	wardrobe.setup(self)
	get_node("/root/Mods").game = self


func _exit_tree() -> void:
	get_node("/root/Mods").game = null


func change(pony: Node3D, item: String, on: bool) -> bool:
	var changed: String = wardrobe.set_worn("maud_pie", item, on)
	wardrobe.dress(pony, "maud_pie", "summer")
	return not changed.is_empty()
