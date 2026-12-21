extends SceneTree
## Compare the same pose with the frock put away and worn.
const SIZE := 820


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	if not FileAccess.file_exists("user://.stock-smoke") or DisplayServer.get_name() == "headless":
		quit(2)
		return
	var mods := root.get_node("Mods")
	if not mods.is_active("maud_frock"):
		quit(3)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(SIZE, SIZE)
	root.content_scale_size = root.size
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	root.add_child(floor_body)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color("eeeae4")
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color.WHITE
	root.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 140, 0)
	root.add_child(sun)
	var maud: Node3D = load("res://world/characters/background/maud_pie.tscn").instantiate()
	var fixture: Node = load(get_script().resource_path.get_base_dir().path_join("wardrobe_fixture.gd")).new()
	root.add_child(fixture)
	root.add_child(maud)
	fixture.wardrobe.dress(maud, "maud_pie", "summer")
	maud.set_near_mesh(false)
	camera.position = Vector3(2, 1, -1)
	camera.look_at(Vector3(0, 0.56, 0))
	for i in 12: await process_frame
	maud.process_mode = Node.PROCESS_MODE_DISABLED
	# Let the release finish applying its initial window and quality settings.
	await shot()
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(SIZE, SIZE)
	root.content_scale_size = root.size
	await shot()
	var sheet := Image.create(SIZE * 2 + 4, SIZE + 404, false, Image.FORMAT_RGB8)
	sheet.fill(Color("ffffff"))
	for column in 2:
		if not fixture.change(maud, "frock", column == 1):
			quit(4)
			return
		camera.size = 1.44
		camera.position = Vector3(2, 0.92, -1.43)
		camera.look_at(Vector3(0, 0.56, 0.176))
		var x := column * (SIZE + 4)
		sheet.blit_rect(await shot(), Rect2i(0, 0, SIZE, SIZE), Vector2i(x, 0))
		camera.size = 0.68
		camera.position = Vector3(0.45, 2.85, 1.8)
		camera.look_at(Vector3(0, 0.89, -0.142))
		sheet.blit_rect(await shot(), Rect2i(0, 210, SIZE, 400), Vector2i(x, SIZE + 4))
	var result := sheet.save_png("user://maud-comparison.png")
	if result == OK:
		camera.size = 0.59
		camera.position = Vector3(-2, 0.82, -1.24)
		camera.look_at(Vector3(0, 0.53, -0.045))
		var detail := await shot()
		result = detail.save_png("user://maud-belt.png")
	if result == OK:
		maud.process_mode = Node.PROCESS_MODE_INHERIT
		maud.set_sim_tier(0)
		for i in 22: await physics_frame
		result = await boulder_view(mods.get_node("maud_frock"), camera)
	if result == OK:
		result = await seated_view(maud, camera)
	fixture.free()
	maud.queue_free()
	for i in 4: await process_frame
	quit(result)


func boulder_view(entry: Node, camera: Camera3D) -> Error:
	camera.size = 1.24
	camera.position = Vector3(-2.0, 0.75, -1.32)
	camera.look_at(Vector3(0, 0.57, -0.04))
	if not entry.show_boulder(): return FAILED
	for i in int(2.2 * Engine.physics_ticks_per_second): await physics_frame
	var frame := await shot()
	var result := frame.save_png("user://maud-boulder.png")
	for i in int(4.0 * Engine.physics_ticks_per_second): await physics_frame
	return result


func seated_view(maud: Node3D, camera: Camera3D) -> Error:
	if not maud.request_posture("sit"): return FAILED
	for i in 340:
		await physics_frame
		if maud.posture.phase == "hold": break
	if maud.posture.phase != "hold": return ERR_TIMEOUT
	for i in 6: await physics_frame
	maud.process_mode = Node.PROCESS_MODE_DISABLED
	camera.size = 0.73
	camera.position = Vector3(0, 0.87, 2.16)
	camera.look_at(Vector3(0, 0.47, 0.16))
	var back := await shot()
	return back.save_png("user://maud-seated.png")


func shot() -> Image:
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	frame.convert(Image.FORMAT_RGB8)
	if frame.get_size() != Vector2i(SIZE, SIZE): frame.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	return frame
