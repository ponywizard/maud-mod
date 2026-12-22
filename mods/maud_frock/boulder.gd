extends SkeletonModifier3D
## A visual gesture only. Leave collision, footing and the conversation listener alone.
const ROCK := preload("res://mods/maud_frock/rock.gd")
const PARTS := ["shoulder_R", "upperArm_R", "lowerArm_R", "wrist_R", "hand_R", "finger_R",
		"neck1", "neck2", "head"]
# Rest-relative pitch in degrees. Fold the leg back, then lead with the elbow
# and uncurl the hoof. Reverse the same arc to stow Boulder.
const TUCK := [-12, 9, 72, -61, -69, -46, -2, -2, -3]
const LIFT := [6, 22, 91, -34, -16, -7, -2, -3, -5]
const SHOW := [-3, 14, 92, 8, 8, 20, -4, -5, -9]
const DURATION := 6.0
const WALK_BLEND := 0.4
const STOW_TIME := 0.16
var pony: CharacterBody3D
var rock: MeshInstance3D
var elapsed := 0.0
var _leaving := 0.0
var _mount := -1
var _rest_inverse: Transform3D
var _bones: Array[int] = []
var _poses: Array[Array] = []
var _eyes_at := Vector3.INF
var _previous_target := Vector3.ZERO
var _previous_weight := 0.0


func bind(actor: CharacterBody3D) -> bool:
	var rig := actor.get("skeleton") as Skeleton3D
	var limits = actor.get("joint_limits")
	if rig == null or limits == null or actor.get("eye_motion") == null: return false
	_mount = rig.find_bone("MOUNT_HOOF_FRONT_R")
	if _mount < 0: return false
	_rest_inverse = rig.get_bone_global_rest(_mount).affine_inverse()
	for part: String in PARTS:
		var i := rig.find_bone("pony_" + part)
		if i < 0 or not limits.joints.has(i): return false
		_bones.append(i)
	for frame: Array in [TUCK, LIFT, SHOW]:
		var rotations: Array[Quaternion] = []
		for k in _bones.size():
			var i := _bones[k]
			var joint: Dictionary = limits.joints[i]
			var bend := Basis(Vector3.RIGHT, deg_to_rad(frame[k]))
			if k == 0: bend = Basis(Vector3.BACK, 0.09) * bend
			if k == 8: bend = Basis(Vector3.UP, -0.15) * bend
			var local: Basis = joint.parent.inverse() * bend * joint.parent * joint.rest
			rotations.append(limits.constrain(i, local).get_rotation_quaternion())
		_poses.append(rotations)
	pony = actor
	name = "ShowBoulder"
	active = false
	rig.add_child(self)
	set_physics_process(false)
	return true


func available() -> bool:
	return _free_to_pose() and _standing_nearby()


func _free_to_pose() -> bool:
	if not pony.is_visible_in_tree() or pony.motion_paused or pony.sleeping: return false
	if not pony.grounded() or pony.body_pinned() or pony.has_meta("affection_active"): return false
	if pony.posture != null and pony.posture.active(): return false
	return not is_instance_valid(pony.action_gaze_target) and pony.get("_far") != true


func _standing_nearby() -> bool:
	if pony.velocity.length_squared() > 0.01 or pony._desired.length_squared() > 0.01: return false
	var camera := get_viewport().get_camera_3d()
	return camera != null and camera.global_position.distance_squared_to(pony.global_position) < 36.0


func play() -> bool:
	if active or not available(): return false
	if not is_instance_valid(rock):
		rock = MeshInstance3D.new()
		rock.name = "Boulder"
		rock.mesh = ROCK.make()
		rock.visible = false
		# Outside the skinned model so it cannot enter a combined clothing mesh.
		pony.add_child(rock)
	elapsed = 0.0
	_leaving = 0.0
	active = true
	set_physics_process(true)
	return true


func _physics_process(delta: float) -> void:
	if not _free_to_pose():
		stop()
	elif _leaving > 0.0 or not _standing_nearby():
		# Freeze the gesture phase and ease into the live stride, even for a
		# brief step. Advancing the draw here could bring Boulder back out.
		_leaving += delta
		if _leaving >= WALK_BLEND: stop()
	else:
		elapsed += delta
		if elapsed >= DURATION: stop()


func stop() -> void:
	active = false
	set_physics_process(false)
	if is_instance_valid(rock): rock.hide()
	_release_gaze()


func _release_gaze() -> void:
	if _eyes_at.is_finite() and is_instance_valid(pony.eye_motion) and pony.eye_motion.target_world == _eyes_at:
		pony.eye_motion.target_world = _previous_target
		pony.eye_motion.target_weight = _previous_weight
	_eyes_at = Vector3.INF


func _exit_tree() -> void:
	if is_instance_valid(rock): rock.queue_free()


func _process_modification() -> void:
	var rig := get_skeleton()
	if rig == null or not is_instance_valid(rock): return
	var phase := minf(elapsed, DURATION - elapsed)
	var reach := smoothstep(0.0, 0.65, phase)
	var lift := smoothstep(0.65, 1.28, phase)
	var present := smoothstep(1.23, 1.98, phase)
	var weight := 1.0 - smoothstep(0.0, WALK_BLEND, _leaving)
	for k in _bones.size():
		var i := _bones[k]
		var from: Quaternion = _poses[0][k]
		var target := from.slerp(_poses[1][k], lift).slerp(_poses[2][k], present)
		# Start the elbow first to clear the ground before folding the wrist.
		var blend := smoothstep(0.0, 0.50, phase) if k == 2 else reach
		var q := rig.get_bone_pose_rotation(i).slerp(target, blend * weight)
		var limited: Basis = pony.joint_limits.constrain(i, Basis(q))
		rig.set_bone_pose_rotation(i, limited.get_rotation_quaternion())
	# Stow the rock and return attention before the hoof turns down.
	var holding := 1.0 - smoothstep(0.0, STOW_TIME, _leaving)
	var reveal := smoothstep(1.02, 1.22, phase) * holding
	rock.visible = reveal > 0.001
	if not rock.visible:
		_release_gaze()
		return
	var hoof := rig.get_bone_global_pose(_mount) * _rest_inverse
	# Roll the contact from toe to sole as the wrist turns upward.
	var seat := hoof * Vector3(0.086, 0.038, -0.109).lerp(Vector3(0.086, 0.003, -0.068), present)
	rock.transform = pony.global_transform.affine_inverse() * rig.global_transform \
			* Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * reveal), seat + Vector3.UP * 0.015 * reveal)
	var look := smoothstep(1.0, 1.78, phase) * holding
	# Preserve the live listener, even when two renders share one physics tick.
	_release_gaze()
	var eyes = pony.eye_motion
	_previous_target = eyes.target_world
	_previous_weight = eyes.target_weight
	_eyes_at = eyes.target_world.lerp(rock.global_position, look) if eyes.target_weight > 0.0 else rock.global_position
	eyes.target_world = _eyes_at
	eyes.target_weight = lerpf(eyes.target_weight, 1.0, look)
