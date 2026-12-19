class_name TeammateAim
extends SkeletonModifier3D
## Наклон взгляда напарника поверх анимации: грудь, шея и голова делят
## наклон между собой, правая рука с фонариком доворачивается следом.
## Вращение задаётся в осях скелета (X — ось «вбок» персонажа).

## Наклон взгляда (радианы, плюс — вверх), как Player.pitch.
var pitch := 0.0
var _smooth := 0.0

const SHARE := {"chest": 0.25, "neck": 0.25, "head": 0.4, "upper_arm.R": 0.75}


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_smooth = lerpf(_smooth, pitch, 0.25)
	for bn: String in SHARE:
		var i := sk.find_bone(bn)
		if i < 0:
			continue
		var p := sk.get_bone_parent(i)
		var pb := sk.get_bone_global_pose(p).basis if p >= 0 else Basis()
		# Вверх — голова назад: в осях скелета это вращение вокруг -X
		# (персонаж смотрит в +Z модели).
		var r := Basis(Vector3.RIGHT, -_smooth * SHARE[bn])
		var local := sk.get_bone_pose_rotation(i)
		var delta := Quaternion(pb.inverse() * r * pb)
		sk.set_bone_pose_rotation(i, (delta * local).normalized())
