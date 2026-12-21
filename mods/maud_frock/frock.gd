extends RefCounted
## All dimensions are in the adult mare's bind space, in metres (+Z toward the tail).
const CEL := preload("res://addons/cel-shader/cel-shader-base.gdshader")
const HULL := preload("res://addons/cel-shader/cel-outline-lit.gdshader")
const CLOTH := Color("58839c")
const BELT := Color("383e42")
const LINE := Color("39576b")
const STEPS := 40
# The near-mesh cache compares texture identity across live off/on cycles.
static var _swatch: ImageTexture
var _bind := {}


func make(body: MeshInstance3D, rig: Skeleton3D) -> ArrayMesh:
	for i in body.skin.get_bind_count():
		var bone := body.skin.get_bind_name(i)
		if bone == &"": bone = rig.get_bone_name(body.skin.get_bind_bone(i))
		_bind[String(bone).trim_prefix("pony_")] = i
	for bone in ["hips", "spine2", "spine3", "neck1", "neck2", "flank_L", "flank_R", "femur_L", "femur_R"]:
		if not _bind.has(bone): return null
	var mesh := ArrayMesh.new()
	_bodice(mesh, body.mesh.surface_get_arrays(0))
	_drape(mesh, false)
	_drape(mesh, true)
	var cloth := ShaderMaterial.new()
	cloth.shader = CEL
	# One stripe across a small swatch. The lit and shadow bands both
	# multiply this texture, including in the game's distant pony atlas.
	if _swatch == null:
		var fabric := Image.create(256, 4, false, Image.FORMAT_RGB8)
		fabric.fill(CLOTH)
		fabric.fill_rect(Rect2i(115, 0, 26, 4), BELT)
		fabric.generate_mipmaps()
		_swatch = ImageTexture.create_from_image(fabric)
	cloth.set_shader_parameter("base_texture", _swatch)
	cloth.set_shader_parameter("color", Color.WHITE)
	cloth.set_shader_parameter("shadow_color", Color("ced8de"))
	cloth.set_shader_parameter("specular", Color(0.04, 0.04, 0.04, 0.1))
	cloth.set_shader_parameter("fresnel", Color(0.04, 0.04, 0.04, 0.1))
	var ink := ShaderMaterial.new()
	ink.shader = HULL
	ink.set_shader_parameter("color", LINE)
	ink.set_shader_parameter("shadow_color", LINE.darkened(0.2))
	ink.set_shader_parameter("outline_width", 0.0035)
	ink.set_shader_parameter("face_viewer", true)
	ink.set_shader_parameter("specular", Color(0.04, 0.04, 0.04, 0.1))
	ink.set_shader_parameter("fresnel", Color(0.04, 0.04, 0.04, 0.1))
	cloth.next_pass = ink
	for i in mesh.get_surface_count(): mesh.surface_set_material(i, cloth)
	return mesh


# Follow the same eight weights as the moving shoulders and forelegs. Retain
# the last crossing row of triangles and bring its edge up to the cuff line.
func _bodice(mesh: ArrayMesh, source: Array) -> void:
	var v: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = source[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = source[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = source[Mesh.ARRAY_WEIGHTS]
	var stride := bones.size() / v.size()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var binds := PackedInt32Array()
	var skin := PackedFloat32Array()
	var indices := PackedInt32Array()
	var used := {}
	var cuffs := {}
	for i in range(0, idx.size(), 3):
		var a := v[idx[i]]
		var b := v[idx[i + 1]]
		var c := v[idx[i + 2]]
		var front := (a.z + b.z + c.z) < 0.30
		var hem := 0.295 if front else 0.328
		if maxf(a.y, maxf(b.y, c.y)) <= hem: continue
		if minf(a.y, minf(b.y, c.y)) > 0.625 and front: continue
		for j in 3:
			var k := idx[i + j]
			if not used.has(k):
				var p := v[k]
				var flare := 1.0 - smoothstep(0.295, 0.39, p.y)
				# Bridge the tight flank crease. Extruding along the two opposing
				# normals here folds the outline through the cloth beside the belt.
				var bridge := (1.0 - smoothstep(0.014, 0.045, absf(p.z - 0.106))) \
						* (1.0 - smoothstep(0.052, 0.09, absf(p.y - 0.49))) \
						* smoothstep(0.060, 0.09, absf(p.x))
				var outward := n[k].lerp(Vector3(signf(p.x), 0, 0), bridge).normalized()
				p += outward * (0.012 + 0.007 * flare)
				p.y = maxf(p.y, hem)
				normals.append(outward)
				binds.append_array(bones.slice(k * stride, (k + 1) * stride))
				skin.append_array(weights.slice(k * stride, (k + 1) * stride))
				used[k] = vertices.size()
				vertices.append(p)
			indices.append(used[k])
		# Roll the exposed sleeve edge inward, retaining each vertex's weights.
		if front and minf(a.y, minf(b.y, c.y)) < hem:
			for j in 3:
				var left: int = used[idx[i + j]]
				var right: int = used[idx[i + (j + 1) % 3]]
				if vertices[left].y > hem + 0.00001 or vertices[right].y > hem + 0.00001: continue
				for k: int in [left, right]:
					if cuffs.has(k): continue
					cuffs[k] = vertices.size()
					vertices.append(vertices[k] - normals[k] * 0.022 + Vector3.DOWN * 0.004)
					normals.append(Vector3.DOWN)
					binds.append_array(binds.slice(k * stride, (k + 1) * stride))
					skin.append_array(skin.slice(k * stride, (k + 1) * stride))
				indices.append_array(PackedInt32Array([right, left, cuffs[left], right, cuffs[left], cuffs[right]]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	# Level the stripe across the withers before the neck bends up. The back
	# stretches lengthwise when sitting, so narrow the print there slightly.
	var uv := PackedVector2Array()
	for p in vertices:
		var back := smoothstep(0.465, 0.585, p.y)
		var center := 0.073 - 0.024 * back
		center += 0.030 * (1.0 - smoothstep(0.38, 0.46, p.y))
		var span := lerpf(0.32, 0.24, back)
		uv.append(Vector2(clampf(0.5 + (p.z - center) / span, 0.05, 0.95), 0.5))
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_BONES] = binds
	arrays[Mesh.ARRAY_WEIGHTS] = skin
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
			Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if stride == 8 else 0)


# Each row describes the width, height, centre and depth of a horizontal
# ellipse. Turn the outer edge back under to give the cloth a rounded lip.
const COLLAR := [
	[0.073, 0.633, -0.094, 0.070],
	[0.086, 0.638, -0.094, 0.083],
	[0.093, 0.632, -0.094, 0.091],
	[0.101, 0.602, -0.094, 0.101],
	[0.113, 0.580, -0.094, 0.112],
	[0.112, 0.574, -0.094, 0.112],
	[0.085, 0.578, -0.094, 0.080],
]
const SKIRT := [
	[0.110, 0.538, 0.178, 0.109],
	[0.135, 0.495, 0.178, 0.133],
	[0.141, 0.460, 0.178, 0.140],
	[0.146, 0.410, 0.182, 0.149],
	[0.154, 0.362, 0.198, 0.151],
	[0.165, 0.322, 0.210, 0.150],
	[0.166, 0.316, 0.210, 0.150],
	[0.159, 0.312, 0.210, 0.143],
]


func _drape(mesh: ArrayMesh, collar: bool) -> void:
	var rows := COLLAR if collar else SKIRT
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in rows.size():
		var r: Array = rows[j]
		for i in STEPS:
			var theta := TAU * i / STEPS
			var x := sin(theta)
			var z := cos(theta)
			var p := Vector3(r[0] * x, r[1], r[2] + r[3] * z)
			if collar:
				p.y += 0.014 * z
				tool.set_bones(PackedInt32Array([_bind.neck1, _bind.neck2, _bind.spine3, 0]))
				tool.set_weights(PackedFloat32Array([0.6, 0.22, 0.18, 0.0]))
			else:
				var side := "_R" if x > 0 else "_L"
				var waist := 1.0 - smoothstep(0.05, 0.18, p.z)
				var leg := smoothstep(0.0, 0.120, absf(p.x)) * (1.0 - waist)
				var thigh := leg * (1.0 - smoothstep(0.32, 0.52, p.y)) * 0.70
				p.y += 0.012 * z * (1.0 - smoothstep(0.32, 0.45, p.y))
				tool.set_bones(PackedInt32Array([_bind.spine2, _bind.hips, _bind["flank" + side], _bind["femur" + side]]))
				tool.set_weights(PackedFloat32Array([waist, 1.0 - waist - leg, leg - thigh, thigh]))
			tool.set_uv(Vector2(0.1, 0.5))
			tool.add_vertex(p)
			if j == 0: continue
			var a := (j - 1) * STEPS + i
			var b := (j - 1) * STEPS + (i + 1) % STEPS
			for k in [a, b, a + STEPS, b, b + STEPS, a + STEPS]: tool.add_index(k)
	tool.generate_normals()
	tool.commit(mesh)
