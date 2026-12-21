extends RefCounted
## A two-tone grey pebble with a chipped rim and one dark fleck.
const STEPS := 36
const SLATE := Color("394d51")
const GREY := Color("698281")


static func make() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Radius fraction and height in metres. Duplicate the equator for a
	# crisp colour boundary. The top and bottom are flat.
	var rings := [[0.32, -0.021], [0.77, -0.012], [1.0, 0.003],
			[1.0, 0.003], [0.88, 0.013], [0.62, 0.019]]
	for row in rings.size():
		tool.set_color(SLATE if row < 3 else GREY)
		for i in STEPS:
			var angle := TAU * i / STEPS
			var radius: float = rings[row][0] * (1.0 + 0.035 * sin(3.0 * angle))
			var y: float = rings[row][1]
			if row in [2, 3] and i == 28: y -= 0.006
			tool.add_vertex(Vector3(0.043 * radius * cos(angle), y, 0.033 * radius * sin(angle)))
			var a := row * STEPS + i
			var b := row * STEPS + (i + 1) % STEPS
			if row > 0 and row != 3:
				for j in [a - STEPS, b, a, a - STEPS, b - STEPS, b]: tool.add_index(j)
			if i > 0 and i < STEPS - 1:
				if row == 0:
					for j in [0, b, a]: tool.add_index(j)
				if row == rings.size() - 1:
					for j in [a - i, a, b]: tool.add_index(j)
	var base := rings.size() * STEPS
	tool.set_color(SLATE)
	for point: Vector2 in [Vector2(7, -8), Vector2(11, -13), Vector2(17, -12), Vector2(15, -8)]:
		tool.add_vertex(Vector3(point.x, 19.15, point.y) * 0.001)
	for i in [0, 1, 2, 0, 2, 3]: tool.add_index(base + i)
	tool.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	tool.set_material(mat)
	return tool.commit()
