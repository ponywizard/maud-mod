extends SceneTree
## Run with the release engine in a disposable profile.
const BACKGROUND := "res://world/characters/background/"
const FAR := "res://world/characters/hybrid_mare/hybrid_far_mesh.gd"
const NEAR := "res://world/characters/hybrid_mare/hybrid_near_mesh.gd"
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failures += 1


func check_skin(dress: MeshInstance3D, pony: Node) -> void:
	var body := pony.find_child("MareBody", true, false) as MeshInstance3D
	check(dress.skin == body.skin and dress.get_parent() == pony.skeleton, "shared body rig")
	check(dress.mesh.get_surface_count() == 3, "bodice, skirt and collar")
	for surface in dress.mesh.get_surface_count():
		var a := dress.mesh.surface_get_arrays(surface)
		var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var stride: int = weights.size() / a[Mesh.ARRAY_VERTEX].size()
		check(stride == (8 if surface == 0 else 4), "skin format")
		for i in range(0, weights.size(), stride):
			var total := 0.0
			for j in stride:
				total += weights[i + j]
				if bones[i + j] < 0 or bones[i + j] >= dress.skin.get_bind_count():
					check(false, "invalid bind")
					return
			if absf(total - 1.0) > 0.001:
				check(false, "unweighted fabric")
				return
		var vertices: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for i in range(0, indices.size(), 3):
			for k in 3:
				if vertices[indices[i + k]].distance_to(vertices[indices[i + (k + 1) % 3]]) > 0.08:
					check(false, "stretched triangle")
					return


func check_belt(mesh: Mesh) -> void:
	var cloth := mesh.surface_get_material(0) as ShaderMaterial
	var texture := cloth.get_shader_parameter("base_texture") as Texture2D
	check(texture != null, "fabric texture")
	if texture == null: return
	var image := texture.get_image()
	var shoulders := [0, 0]
	var crosses_spine := false
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		check(points.size() == uv.size(), "fabric UVs")
		for i in uv.size():
			var pixel := Vector2i(uv[i] * Vector2(image.get_size()))
			var color := image.get_pixelv(pixel)
			if color == Color("58839c"): continue
			var p := points[i]
			if color != Color("383e42") or surface != 0 or p.y < 0.36:
				check(false, "belt stays off collar, cuffs and skirt")
				return
			if absf(p.x) > 0.07 and p.y > 0.46 and p.y < 0.56:
				shoulders[0 if p.x < 0 else 1] += 1
			# The neck fold stretches up to the collar when Maud sits.
			if p.y > 0.58:
				if p.z < 0.03 or p.z > 0.07:
					check(false, "belt stays on the back behind the neck fold")
					return
				if absf(p.x) < 0.01: crosses_spine = true
	check(shoulders[0] > 0 and shoulders[1] > 0, "painted belt on both sides")
	check(crosses_spine, "belt crosses the spine")
	check_outline(mesh.surface_get_arrays(0), cloth.next_pass.get_shader_parameter("outline_width"))


# The hull draws back faces. A triangle turned inside out behind the
# shoulder showed up as stray dark pixels even before there was a belt.
func check_outline(arrays: Array, width: float) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in points.size(): points[i] += normals[i] * width
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var center := (points[a] + points[b] + points[c]) / 3.0
		if absf(center.x) < 0.05 or absf(center.y - 0.505) > 0.055: continue
		if absf(center.z - 0.106) > 0.045: continue
		var face := (points[c] - points[a]).cross(points[b] - points[a])
		if face.dot(normals[a] + normals[b] + normals[c]) < 0:
			check(false, "outline folded through the bodice")
			return


func check_boulder(mods: Node, maud: Node) -> void:
	var entry := mods.get_node("maud_frock")
	var pose := maud.find_child("ShowBoulder", true, false)
	check(pose != null, "right forehoof available")
	if pose == null: return
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(2, 0.8, -1)
	camera.look_at(Vector3(0, 0.5, 0))
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	root.add_child(floor_body)
	maud.set_sim_tier(0)
	for i in 24: await physics_frame
	# Use the real signal outside the scene tree, without starting AI services.
	var director: Node = load("res://world/ai/conversation_director.gd").new()
	director.characters["maud_pie"] = {"node": maud}
	entry._watch(director)
	director.reply.emit("limestone_pie", "Boulder.")
	director.reply.emit("maud_pie", "Boulders.")
	check(not pose.active, "speaker and whole name")
	maud.set_conversation_target(camera)
	director.reply.emit("maud_pie", "This is Boulder.")
	check(pose.active and not entry.show_boulder(), "one gesture at speech onset")
	if pose.active:
		pose.elapsed = 2.5
		for i in 4: await physics_frame
		check(pose.rock.visible and pose.rock.position.y > 0.45, "Boulder on the raised hoof")
		check(maud.conversation_target == camera and not maud.hoof_hold.active(), "listener and grab preserved")
		var start_z: float = maud.position.z
		maud.set_desired_velocity(Vector3(0, 0, -0.8))
		for i in 4: await physics_frame
		check(pose.active and pose.rock.visible and pose.rock.position.y > 0.35, "hoof stays raised on first step")
		check(maud.position.z < start_z and maud.conversation_target == camera, "walking starts with listener intact")
		for i in 10: await physics_frame
		check(pose.active and not pose.rock.visible, "rock stowed before stride takes over")
		for i in 15: await physics_frame
		check(not pose.active and not entry.show_boulder(), "walking takes over and prevents restart")
		maud.stop()
		for i in 30: await physics_frame
		check(pose.available(), "ready again at rest")
		director.reply.emit("maud_pie", "Boulder.")
		check(not pose.active, "speech cooldown")
	maud.set_conversation_target(null)
	director.free()
	var key := InputEventKey.new()
	key.physical_keycode = KEY_B
	key.pressed = true
	check(not mods.route_input(key), "ordinary typing unaffected")
	key = key.duplicate()
	key.shift_pressed = true
	check(mods.route_input(key) and pose.active, "manual gesture")
	maud.set_action_gaze(camera)
	for i in 2: await physics_frame
	check(not pose.active and not entry.show_boulder(), "other interactions take priority")
	maud.set_action_gaze(null)
	camera.position = Vector3(12, 0.8, -1)
	check(not entry.show_boulder(), "distance limit")
	camera.position = Vector3(2, 0.8, -1)
	var game: Node = mods.game
	var actions: Array = mods.filter("vr_action_wheel.actions", [], {"game": game})
	var show := actions.filter(func(item): return item.id == "maud_frock.boulder")
	check(show.size() == 1, "one wheel option")
	if show.size() == 1:
		show[0].run.call()
		check(pose.active, "wheel gesture")
		pose.elapsed = 0.95
		maud.set_desired_velocity(Vector3(0, 0, -0.8))
		for i in 2: await physics_frame
		maud.stop()
		for i in 12: await physics_frame
		check(pose.active and not pose.rock.visible, "brief step during draw keeps Boulder hidden")
		for i in 16: await physics_frame
		check(not pose.active, "stopping mid-step does not resume gesture")
	if not maud.is_in_group("sim_ponies"): maud.add_to_group("sim_ponies")
	maud.set_conversation_target(camera)
	entry._idle_check()
	check(not pose.active, "idle waits for conversation")
	maud.set_conversation_target(null)
	entry._idle_check()
	check(pose.active, "idle gesture")
	check(game.change(maud, "frock", true) and pose.active, "Boulder unaffected by re-dressing")
	pose.elapsed = 5.999
	for i in 2: await physics_frame
	check(not pose.active and not pose.rock.visible, "Boulder put away at natural end")
	camera.free()
	floor_body.free()


func run() -> void:
	if not FileAccess.file_exists("user://.stock-smoke"):
		quit(2)
		return
	var enabled := not "--disabled" in OS.get_cmdline_user_args()
	var mods := root.get_node("Mods")
	check(mods.is_active("maud_frock") == enabled, "pack state")
	var maud: Node = load(BACKGROUND + "maud_pie.tscn").instantiate()
	var sister: Node = load(BACKGROUND + "limestone_pie.tscn").instantiate()
	var original: Node = load(BACKGROUND + "maud_pie_hair.scn").instantiate()
	maud.set_meta("geometry_variant", "existing")
	root.add_child(maud)
	sister.position.x = 3.0
	root.add_child(sister)
	check(sister.find_child("Wear_frock", true, false) == null, "other mare unaffected")
	check(sister.find_child("ShowBoulder", true, false) == null, "no gesture on other mares")
	if not enabled: check(maud.find_child("ShowBoulder", true, false) == null, "gesture disabled")
	var dress := maud.find_child("Wear_frock", true, false) as MeshInstance3D
	check(is_instance_valid(dress) == enabled, "initial outfit")
	var near = load(NEAR)
	var far = load(FAR)
	if enabled and dress != null:
		check_skin(dress, maud)
		check_belt(dress.mesh)
		for suffix in ["", "LOD1"]:
			var part := "MaudPieDevkitMane" + str(suffix)
			var before: Mesh = original.find_child(part, true, false).mesh
			var after: Mesh = maud.hair.find_child(part, true, false).mesh
			var a := before.surface_get_arrays(0)
			var b := after.surface_get_arrays(0)
			for slot in [Mesh.ARRAY_INDEX, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
				check(a[slot] == b[slot], "mane topology, paint and skin " + str(slot))
			var lifts := 0
			var rest: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var fitted: PackedVector3Array = b[Mesh.ARRAY_VERTEX]
			for i in rest.size():
				if rest[i].y > 1.065 and rest[i].z > -0.26:
					if fitted[i].y - rest[i].y > 0.015: lifts += 1
				elif rest[i].y < 0.94 or rest[i].z < -0.39:
					check(fitted[i] == rest[i], "fixed fringe and lower mane")
			check(lifts > 10, "crown lifted " + part)
		var key: String = near.key(maud)
		var far_id: String = far._id(maud)
		var swatch: Texture2D = dress.mesh.surface_get_material(0).get_shader_parameter("base_texture")
		check(not near.build_now(maud).is_empty(), "combined near meshes")
		check(far.sources(maud).any(func(row: Array) -> bool: return row[0] == dress), "far outfit")
		check(far.build_now(maud) != null, "combined far mesh")
		var fixture: Node = load(get_script().resource_path.get_base_dir().path_join("wardrobe_fixture.gd")).new()
		root.add_child(fixture)
		var wardrobe: Node = fixture.wardrobe
		var builder := load("res://world/characters/accessories/pony_wardrobe.gd")
		wardrobe.dress(maud, "maud_pie", "summer")
		check("frock" in builder.situation_line(maud), "AI sees frock")
		check("frock" not in builder.situation_line(sister), "other pony prompt")
		check(not wardrobe.can_give("maud_pie", "wear:frock:0", maud), "personal clothing only")
		check(not wardrobe.wanted("limestone_pie", "summer").has("frock"), "Maud only")
		check(not fixture.change(maud, "frock", true), "already on")
		check(fixture.change(maud, "my_frock", false), "remove frock")
		check(not fixture.change(maud, "frock", false), "already off")
		check(near.key(maud) != key and far._id(maud) != far_id, "independent caches")
		check(str(maud.get_meta("geometry_variant")).begins_with("existing"), "preserved variant")
		check(maud.find_child("Wear_frock", true, false) == null, "removed outfit")
		check("put away" in builder.situation_line(maud), "AI knows it is put away")
		check(not fixture.state.pony_off.has("maud_pie"), "no stock save entry for the frock")
		for suffix in ["", "LOD1"]:
			var part := "MaudPieDevkitMane" + str(suffix)
			check(maud.hair.find_child(part, true, false).mesh != original.find_child(part, true, false).mesh, "mane stays fitted")
		check(wardrobe.give("maud_pie", "wear:scarf:0", maud), "gift while put away")
		wardrobe.dress(maud, "maud_pie", "winter")
		check("scarf" in builder.situation_line(maud) and "put away" in builder.situation_line(maud), "layered prompt")
		check(fixture.change(maud, "scarf", false), "take off scarf")
		check(fixture.change(maud, "dress", true), "put on dress")
		check(wardrobe.taken_off().maud_pie == ["scarf"], "stock choice preserved")
		check(near.key(maud) == key and far._id(maud) == far_id, "restored geometry keys")
		check(maud.find_children("Wear_frock*", "", true, false).size() == 1, "one outfit")
		dress = maud.find_child("Wear_frock", true, false)
		check(dress.mesh.surface_get_material(0).get_shader_parameter("base_texture") == swatch, "near palette reuse")
		check(fixture.change(maud, "frock", false), "second removal")
		await check_boulder(mods, maud)
		fixture.free()
	original.free()
	sister.free()
	maud.free()
	near.discard_pending()
	far.discard_pending()
	print("MAUD_FROCK enabled=", enabled, " failures=", failures)
	quit(1 if failures else 0)
