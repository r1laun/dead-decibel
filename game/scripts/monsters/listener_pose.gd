extends SkeletonModifier3D
## Add the bearing of a real sound or turn to the baked pose. Skeleton3D
## restores the animation after drawing, so these rotations never accumulate.

var bearing := 0.0
var ram := 0.0
var _spine: int
var _neck: int
var _head: int
var _iris: int
var _right_foot: int
var _left_foot: int


func _ready() -> void:
	var skeleton := get_skeleton()
	_spine = skeleton.find_bone("SpineUpper")
	_neck = skeleton.find_bone("Neck")
	_head = skeleton.find_bone("Head")
	_iris = skeleton.find_bone("Iris")
	_right_foot = skeleton.find_bone("Foot.R")
	_left_foot = skeleton.find_bone("Foot.L")


func aperture() -> float:
	return get_skeleton().get_bone_pose_scale(_iris).x if _iris >= 0 else 1.0


func contact_position(right: bool) -> Vector3:
	var skeleton := get_skeleton()
	var bone := _right_foot if right else _left_foot
	if bone < 0:
		return skeleton.global_position
	return skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin


func _turn(skeleton: Skeleton3D, bone: int, yaw: float, pitch: float) -> void:
	if bone < 0:
		return
	var pose := skeleton.get_bone_global_pose(bone)
	pose.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * pose.basis
	skeleton.set_bone_global_pose(bone, pose)


func _process_modification_with_delta(_delta: float) -> void:
	if absf(bearing) + ram < 0.001:
		return
	var skeleton := get_skeleton()
	# The eye leads the collar. On a breach, drive the right pauldron
	# through the doorway but counter-rotate the head to keep the lock.
	_turn(skeleton, _spine, bearing * 0.22 + ram * 0.38, -ram * 0.19)
	_turn(skeleton, _neck, bearing * 0.34 - ram * 0.18, ram * 0.09)
	_turn(skeleton, _head, bearing * 0.44 - ram * 0.20, ram * 0.10)
