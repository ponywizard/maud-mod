extends Node

const GESTURE := preload("res://mods/maud_frock/boulder.gd")
const ID := "maud_frock"
const DIRECTOR := "res://world/ai/conversation_director.gd"
const FROCK := preload("res://mods/maud_frock/frock.gd")
const BACKGROUND := "res://world/characters/background/background_pony.gd"
const MANE := "|maud-mane"
const FROCK_VARIANT := "|maud-frock-4"
var _dressed := {}
var _manes := {}
var _dress: ArrayMesh
var _gestures := {}
var _idle := Timer.new()
var _cooldown := Timer.new()
var _mention := RegEx.create_from_string(r"\bBoulder\b")


func _ready() -> void:
	var mods := get_parent()
	_idle.one_shot = true
	_idle.timeout.connect(_idle_check)
	add_child(_idle)
	_cooldown.one_shot = true
	add_child(_cooldown)
	mods.world_ready.connect(_restore)
	mods.on_node(BACKGROUND, _fit)
	mods.on_node(DIRECTOR, _watch)
	mods.claim_input(ID, "key:B", _key, 0, "Shift+B to show Boulder")
	mods.add_filter(ID, "vr_action_wheel.actions", _wheel)


func _watch(director: Node) -> void:
	var callback := _reply.bind(director)
	if director.has_signal("reply") and not director.is_connected("reply", callback):
		director.connect("reply", callback)


# The director emits reply at playback start, after accepting the line.
func _reply(speaker: String, words: String, director: Node) -> void:
	if speaker != "maud_pie" or not _cooldown.is_stopped() or not _mention.search(words): return
	var actor: Node = director.characters.get(speaker, {}).get("node")
	if _gestures.has(actor): _show(_gestures[actor])


func _show(gesture: GESTURE) -> bool:
	if not gesture.play(): return false
	_cooldown.start(45.0)
	_idle.start(randf_range(150.0, 300.0))
	return true


func _idle_check() -> void:
	_idle.start(randf_range(150.0, 300.0))
	for actor: Node in _gestures:
		if not actor.is_in_group("sim_ponies") or is_instance_valid(actor.conversation_target): continue
		if actor.is_speaking() or not actor.is_visible_in_tree(): continue
		if _show(_gestures[actor]): return


func show_boulder() -> bool:
	for gesture: GESTURE in _gestures.values():
		if _show(gesture): return true
	return false


func _key(event: InputEvent) -> bool:
	if not event is InputEventKey or not event.pressed or event.echo: return false
	if not event.shift_pressed or event.alt_pressed or event.ctrl_pressed or event.meta_pressed: return false
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit: return false
	return show_boulder()


func _wheel(rows: Array, context: Dictionary) -> Array:
	if not is_instance_valid(get_parent().game) or context.get("game") != get_parent().game: return rows
	for gesture: GESTURE in _gestures.values():
		if not gesture.active and gesture.available():
			rows.append({"id": ID + ".boulder", "label": "Show Boulder", "run": show_boulder})
			break
	return rows


func _fit(pony: Node) -> void:
	var identity := pony.get("identity") as Resource
	if identity == null or identity.get("id") != "maud_pie" or _dressed.has(pony): return
	var rig := pony.get("skeleton") as Skeleton3D
	var hair := pony.get("hair") as Node
	if rig == null or hair == null or not pony.has_method("refresh_geometry_variant"): return
	var body := rig.find_child("MareBody", true, false) as MeshInstance3D
	if body == null or body.skin == null or body.mesh == null: return
	if _dress == null:
		_dress = FROCK.new().make(body, rig)
	if _dress == null: return

	# Detach any cached combinations before touching their source meshes. The game
	# reuses both near and far combinations by identity and geometry variant.
	pony.refresh_geometry_variant(str(pony.get_meta("geometry_variant", "")) + MANE)
	var originals := {}
	for suffix in ["", "LOD1"]:
		var mane := hair.find_child("MaudPieDevkitMane" + suffix, true, false) as MeshInstance3D
		if mane == null or mane.mesh == null or mane.mesh.get_surface_count() != 1: continue
		originals[mane] = mane.mesh
		if not _manes.has(mane.mesh): _manes[mane.mesh] = _lift_crown(mane.mesh)
		mane.mesh = _manes[mane.mesh]

	_dressed[pony] = originals
	set_frock(pony, not get_parent().state(ID).get("put_away", false))
	var gesture := GESTURE.new()
	if gesture.bind(pony):
		_gestures[pony] = gesture
		if _idle.is_stopped(): _idle.start(randf_range(150.0, 300.0))
	else:
		gesture.free()
	pony.tree_exiting.connect(_remove.bind(pony), CONNECT_ONE_SHOT)


# Some mares enter the tree before the world save has been restored.
func _restore(world: Node) -> void:
	var wardrobe := world.get("wardrobe") as Node
	if wardrobe == null: return
	for pony: Node in _dressed:
		wardrobe.dress(pony, "maud_pie", wardrobe._season())


func set_frock(pony: Node, worn: bool) -> void:
	if not _dressed.has(pony): return
	var rig := pony.get("skeleton") as Skeleton3D
	if rig == null: return
	var old := rig.get_node_or_null("Wear_frock")
	var variant := str(pony.get_meta("geometry_variant", ""))
	var base := variant.replace(FROCK_VARIANT, "")
	var target := base + (FROCK_VARIANT if worn else "")
	if variant != target: pony.refresh_geometry_variant(target)
	if not worn:
		if old != null: old.free()
		return
	if old != null: return
	var body := rig.find_child("MareBody", true, false) as MeshInstance3D
	if body == null: return
	var dress := MeshInstance3D.new()
	dress.name = "Wear_frock"
	dress.mesh = _dress
	dress.skin = body.skin
	dress.layers = body.layers
	dress.cast_shadow = body.cast_shadow
	dress.extra_cull_margin = body.extra_cull_margin
	rig.add_child(dress)


# The two meshes share a rest frame. Keep the fringe, ear openings and hanging
# strands in place. Lift the crown and round the transition down the back.
func _lift_crown(mesh: Mesh) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in vertices.size():
		var v := vertices[i]
		var crown := smoothstep(0.94, 1.065, v.y) * smoothstep(-0.39, -0.26, v.z)
		v.y += 0.019 * crown
		v.z += 0.013 * crown * smoothstep(-0.23, -0.10, v.z)
		vertices[i] = v
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var fitted := ArrayMesh.new()
	fitted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	fitted.surface_set_material(0, mesh.surface_get_material(0))
	return fitted


func _remove(pony: Node) -> void:
	if not _dressed.has(pony): return
	set_frock(pony, false)
	var originals: Dictionary = _dressed[pony]
	_dressed.erase(pony)
	var gesture: GESTURE = _gestures.get(pony)
	_gestures.erase(pony)
	if _gestures.is_empty():
		_idle.stop()
		_cooldown.stop()
	if is_instance_valid(gesture):
		gesture.stop()
		if is_instance_valid(gesture.rock): gesture.rock.free()
		gesture.free()
	if pony.tree_exiting.is_connected(_remove.bind(pony)):
		pony.tree_exiting.disconnect(_remove.bind(pony))
	pony.refresh_geometry_variant(str(pony.get_meta("geometry_variant", "")).replace(MANE, ""))
	for mane: MeshInstance3D in originals:
		if is_instance_valid(mane): mane.mesh = originals[mane]


func _exit_tree() -> void:
	for pony: Node in _dressed.keys(): _remove(pony)
