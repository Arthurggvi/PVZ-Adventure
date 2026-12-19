## 园丁起身时的支撑姿势。双膝收起、双手撑向前方，两脚的中点仍落在原先的支撑面。
extends SkeletonModifier3D

## [param _delta] 为骨架更新的秒数。每帧从原动画计算完整屈膝姿势，由修改器权重控制起立进度。
func _process_modification_with_delta(_delta: float) -> void:
	var rig := get_skeleton() # 所有旋转统一沿整个人物的左右轴，避开左右骨的源轴向差异。
	var soles := _soles(rig) # 记录屈膝前两脚中点，包含正在播放的待机动作。
	for side: String in ["L", "R"]: # 两侧髋膝弯曲相抵，鞋底保持原来的朝向。
		var prefix := "J_Bip_%s_" % side # 对应这侧肩、肘、髋、膝和脚的骨名。
		_turn(rig, prefix + "UpperLeg", -.85)
		_turn(rig, prefix + "LowerLeg", 1.52)
		_turn(rig, prefix + "Foot", -.67)
	_turn(rig, &"J_Bip_C_Chest", .43)
	_turn(rig, &"J_Bip_C_Head", -.21)
	for side: String in ["L", "R"]: # 手向前下方撑住，挺身时逐渐回到原来的摆臂。
		var prefix := "J_Bip_%s_" % side # 此次修改同侧手臂。
		_turn(rig, prefix + "UpperArm", -.58)
		_turn(rig, prefix + "LowerArm", -.45)
	var hips := rig.find_bone(&"J_Bip_C_Hips") # 下压骨盆使弯曲后的双腿仍能着地。
	var pose := rig.get_bone_global_pose(hips) # 使用骨架空间的位移，保留封板模型自身比例。
	pose.origin += soles - _soles(rig)
	rig.set_bone_global_pose(hips, pose)


## 在 [param rig] 的骨架空间里返回两脚踝的中点。
static func _soles(rig: Skeleton3D) -> Vector3:
	var left := rig.get_bone_global_pose(rig.find_bone(&"J_Bip_L_Foot")).origin # 左脚支撑点。
	var right := rig.get_bone_global_pose(rig.find_bone(&"J_Bip_R_Foot")).origin # 右脚支撑点。
	return (left + right) * .5


## 让 [param rig] 上的 [param id] 绕人物左右轴转过 [param radians] 弧度，保留关节位置。
static func _turn(rig: Skeleton3D, id: StringName, radians: float) -> void:
	var bone := rig.find_bone(id) # 封板模型的关节索引。
	var pose := rig.get_bone_global_pose(bone) # 已含上游关节在本帧造成的变化。
	pose.basis = Basis(Vector3.RIGHT, radians) * pose.basis
	rig.set_bone_global_pose(bone, pose)
