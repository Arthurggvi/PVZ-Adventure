## 在 Shipa 原动画上求解家具动作。坐骨、床面、手掌与喷头均按家园实际米制位置对位。
extends SkeletonModifier3D

## 园丁拿起花壶时才生成工具和水流。
const WateringTool = preload("res://scripts/home/character/home_furniture_watering.gd")
## 坐姿臀部接触面至封板骨盆关节的距离，单位米。
const SEATED_HIP := .082
## 躺姿后腰接触面至骨盆关节的距离，单位米。
const LYING_HIP := .098
## 从腕骨沿手指向前量至掌心的距离，单位米。
const PALM_LENGTH := .028
## 手掌接触面相对掌骨平面的厚度，单位米。
const PALM_DEPTH := .009

## 修改完成时采样的骨架空间地标，供跟拍、接触与道具定位读取。
var points: Dictionary[StringName, Vector3] = {}
## 正在摆姿的 Shipa 骨架。
var _rig: Skeleton3D
## 只缓存本动作实际访问过的关节。
var _bones: Dictionary[StringName, int] = {}
## 左右手各自的指向和拇指侧坐标架，来自手掌至指根的真实偏移。
var _hand_frames: Dictionary[String, Basis] = {}
## 当前家具动作。
var _kind: StringName
## 同一条可逆的进出动作轨迹。
var _weight := 0.0
## 进入家具姿势后经过的秒数。
var _phase := 0.0
## 骨架空间的承重、拍触、出水或注视点。
var _target := Vector3.ZERO
## 第一次从侧边靠床时记下的横向外侧和承重点至床边的距离，随后随动作原路下床。
var _bed_edge := Vector3.ZERO
## 本帧修改前的头部基准朝向，使抬眼能扣除先前已由胸廓完成的前倾量。
var _standing_head := Basis.IDENTITY
## 只在一次浇水期间持有的道具。
var _tool: WateringTool


## 从渲染实际使用的骨架取姿势，而非单独创建一套人体。
func _ready() -> void:
	_rig = get_skeleton()


## 采样 [param kind] 的进出深度 [param weight]、持有秒数 [param phase] 与骨架空间目标 [param target]。
func sample(kind: StringName, weight: float, phase: float, target: Vector3) -> void:
	if _kind != kind:
		clear_pose()
		_kind = kind
		if kind == &"lie":
			var edge := clampf(absf(target.x) - .278, .18, .51) # 入口在禁止脚点内边以外，床垫略窄于床架。
			_bed_edge = Vector3.RIGHT * (-signf(target.x) if absf(target.x) > .04 else 1.0) * edge
		if kind == &"water":
			_tool = WateringTool.new()
			_tool.name = &"HandWateringCan"
			add_child(_tool)
	_weight = weight
	_phase = phase
	_target = target
	active = true


## 释放本次道具及已采样的地标。禁用的修改器不再逐帧处理骨骼。
func clear_pose() -> void:
	active = false
	_kind = &""
	points.clear()
	if _tool != null:
		_tool.hide()
		_tool.queue_free()
		_tool = null


## [param _delta] 是父骨架的更新时间，动作由宿主持有时间确定，暂停或起身时可沿同一路径返回。
func _process_modification_with_delta(_delta: float) -> void:
	_standing_head = _pose(&"C_Head").basis.orthonormalized()
	match _kind:
		&"sit", &"lie":
			_rest_on_furniture()
		&"pat":
			_pat()
		&"water":
			_water()
		&"watch":
			_watch()
	points[&"chest"] = _pose(&"C_UpperChest").origin


## 从站立移重到座面。上床时先在床缘坐实，再分先后提膝、撑手并放低肩背。
func _rest_on_furniture() -> void:
	var lying := _kind == &"lie" # 坐椅止于承重段，上床接着放倒躯干。
	var sit := smoothstep(0.0, .43 if lying else 1.0, _weight) # 臀部下降与膝盖屈曲的共同进度。
	var recline := smoothstep(.40, .96, _weight) if lying else 0.0 # 入床约四成时保留清楚的坐姿。
	var perch := smoothstep(.01, .28, _weight) * (1.0 - smoothstep(.46, .86, _weight)) if lying else 0.0 # 先侧坐床沿，抬脚后转向床尾。
	var facing := Basis(Vector3.UP, signf(_bed_edge.x) * PI * .5 * perch) # 屈膝、鞋底与搭手皆按这次进入的长边转动。
	var breath := sin(_phase * 1.72) * _weight # 承重后背部与手臂一起轻微呼吸。
	var left_foot := _pose(&"L_Foot") # 在移动骨盆之前取原动画的支撑脚及鞋底方向。
	var right_foot := _pose(&"R_Foot") # 两只脚保留各自的细小站姿差异。
	var pelvis := _pose(&"C_Hips") # 当前原动作的骨盆，在这帧重新求解。
	var support_height := lerpf(SEATED_HIP, LYING_HIP, recline) # 臀下缘逐渐换为后腰承重。
	var contact := _target + Vector3.UP * support_height # 完整承重时骨盆在物理表面上方。
	var edge := _bed_edge - _bed_edge.normalized() * .038 if lying else Vector3.ZERO # 两坐骨先落在床沿内侧，鞋仍留在沿外。
	var slide := smoothstep(.46, .91, _weight) if lying else 1.0 # 两脚开始抬起后才向床中移重。
	var hip := pelvis.origin.lerp(contact + edge * (1.0 - slide), sit) # 相对真正的床沿承重，反走时在原侧落脚。
	hip.y = lerpf(pelvis.origin.y, contact.y, sit)
	if not lying:
		hip.y += .059 * smoothstep(.23, .53, _target.y) * sin(PI * sit) # 登上较高坐面时先越过前唇，再把臀部重量交给软垫。
	hip.z += .033 * sin(PI * sit)
	pelvis.origin = hip
	pelvis.basis = facing * Basis(Vector3.RIGHT, -.072 * sit - 1.49 * recline) * pelvis.basis
	_rig.set_bone_global_pose(_bone(&"C_Hips"), pelvis)
	_turn(&"C_Spine", facing.x, .32 * sin(PI * sit) + .12 * recline)
	_turn(&"C_Chest", facing.x, .055 * sit + .055 * recline + .012 * breath)
	_turn(&"C_Neck", facing.x, -.16 * sin(PI * sit) + .28 * recline)
	_turn(&"C_Head", Vector3.FORWARD, .13 * recline)
	_rest_leg(1.0, left_foot, sit, lying, facing)
	_rest_leg(-1.0, right_foot, sit, lying, facing)
	for side: float in [-1.0, 1.0]: # 下坐时双掌先伸出平衡，再分别落到腿面或床上。
		var palm := hip + Vector3(side * .080, .033, .151 + .010 * side) # 膝盖上方，手腕不压到衣料里。
		var fingers := Vector3(-side * .12, -.18, 1.0) # 坐定后手指沿大腿朝前。
		var thumb := Vector3(-side, 0.0, 0.0) # 两只手的拇指各朝身体中心。
		var pole := Vector3(side, -.25, -.35) # 双肘向身侧让开腰身。
		palm += Vector3(side * .031, .102, .043) * sin(PI * sit)
		if lying:
			if side < 0.0:
				palm = hip + Vector3(-.177, -.035, -.066).lerp(Vector3(-.045, .106, -.054), recline)
				fingers = Vector3(-.55, -.44, -.55).lerp(Vector3(.82, -.13, .35), recline)
				thumb = Vector3(.50, .10, -.82).lerp(Vector3(-.18, .10, .93), recline)
			else:
				palm = palm.lerp(hip + Vector3(.131, -.002, .050), recline)
				fingers = fingers.lerp(Vector3(.17, -.05, 1.0), recline)
			pole = pole.lerp(Vector3(side, .22, -.30), recline)
		_place_hand(side, hip + facing * (palm - hip), facing * fingers, facing * thumb, facing * pole, sit)
	points[&"support"] = hip - Vector3.UP * support_height


## 让 [param side] 侧的脚从 [param original] 随 [param sit] 下降。[param lying] 时随 [param facing] 从外侧抬过床沿。
func _rest_leg(side: float, original: Transform3D, sit: float, lying: bool, facing: Basis) -> void:
	var prefix := _side(side) # 此侧的髋、膝和踝共用同一解算平面。
	var low_seat := 1.0 - smoothstep(.13, .33, _target.y) # 矮坐垫上把膝盖放开，脚跟朝前。
	var ankle := _target + Vector3(side * (.067 + .028 * low_seat), 0.0, .249 + .072 * low_seat + .012 * side) # 高座时让胫、踝越出前唇，矮座略伸腿。
	ankle.y = maxf(original.origin.y, _target.y - .247)
	var pole := Vector3(side * .15, .07, 1.0) # 坐姿膝向前，外张少许。
	var lift := 0.0 # 先抬近侧腿，再把另一侧鞋跟收上床。
	if lying:
		var outward := _bed_edge.normalized() # 床垫实际接近的一侧。
		var delay := .072 if side * outward.x > 0.0 else 0.0 # 第一条腿跨过床缘后，另一条腿再跟上。
		var raise := smoothstep(.32 + delay, .60 + delay, _weight) # 高举鞋底以后才踏进床面投影。
		lift = smoothstep(.50 + delay, .85 + delay, _weight)
		var settle := smoothstep(.70 + delay, .94 + delay, _weight) # 横跨结束才把鞋跟放回床上。
		var outside := _target + _bed_edge + outward * .205 + Vector3.BACK * (-side * outward.x * .070) # 侧坐时两条小腿垂在外沿。
		outside.y = ankle.y
		var heel := _target + Vector3(side * .077, .048, .494 if side > 0.0 else .533) # 一膝松弯，另一条腿自然伸展。
		ankle = outside.lerp(heel, lift)
		ankle.y = lerpf(lerpf(outside.y, _target.y + .178, raise), heel.y, settle)
		var tuck := smoothstep(.29 + delay, .49 + delay, _weight) # 膝先向上收，防止脚抬高时膝尖反向折入垫边。
		pole = (facing * pole).lerp(Vector3(side * .23, 1.0, .08), tuck)
	var goal := original.origin.lerp(ankle, sit) # 踝先留在原支点，再随乘坐高度收脚。
	_reach(prefix + "UpperLeg", prefix + "LowerLeg", prefix + "Foot", goal, pole, smoothstep(0.0, .31, sit))
	var toe := -.10 * sit * smoothstep(.34, .57, _target.y) - 1.18 * lift # 悬空略绷脚；仰卧时脚尖朝上。
	var shoe := facing * Basis(Vector3.UP, side * (.053 * sit + .08 * lift)) * Basis(Vector3.RIGHT, toe) * original.basis # 保留鞋底原有微倾。
	_set_basis(prefix + "Foot", shoe)


## 收肘备手，掌面在 .48 和 1.12 秒贴上物件，两次接触之间把手真实收回。
func _pat() -> void:
	var first := smoothstep(.18, .48, _phase) * (1.0 - smoothstep(.52, .80, _phase)) # 首次短促拍触。
	var second := smoothstep(.86, 1.12, _phase) * (1.0 - smoothstep(1.16, 1.43, _phase)) # 第二次轻拍后放下手臂。
	var touch := maxf(first, second) # 同一只手不会在两处同时接触。
	var reach := _weight * (1.0 - smoothstep(1.19, 1.48, _phase)) # 退场时逐渐还给原来的待机摆臂。
	var shoulder := _pose(&"R_UpperArm").origin # 低矮的物件允许屈膝够到掌面。
	var dip := clampf((shoulder.y - _target.y - .17) * .81, 0.0, .24) * reach # 右手向下拍时随真实高度下蹲。
	var high := smoothstep(.89, 1.12, _target.y) * reach # 台面上的小电视用前掌踮起，肩带随之上提。
	var advance := clampf(_target.z - .20, 0.0, .105) * reach + .035 * high # 从脚跟将重心移向机壳。
	_stoop(dip, (.20 + .19 * touch) * reach - .16 * high, high, advance)
	_turn(&"R_Shoulder", Vector3.BACK, -.54 * high)
	_look(_target, reach * .80)
	var normal := _forward_to(_target) # 掌面与正对的物件立面贴合。
	var palm := _target - normal * lerpf(.131, .001, touch) + Vector3.UP * (.035 * (1.0 - touch)) # 触面后撤回十三厘米。
	var fingers := Vector3.UP - normal * .09 + Vector3.LEFT * .10 # 立腕，指尖略向身侧倾。
	_place_hand(-1.0, palm, fingers, normal.cross(Vector3.UP) * -1.0, Vector3(-1.0, -.55, -.14), reach)
	points[&"palm"] = _palm(-1.0)


## 从腰侧提壶，双手共同承担壶重，手腕倾倒后喷口把水送到实际土面。
func _water() -> void:
	var tip := smoothstep(.036, .43, _phase) * (1.0 - smoothstep(1.46, 1.76, _phase)) # 最后一滴离开壶口后才将壶回正。
	var w := _weight # 进出权重同样控制拿壶和托底的程度。
	var dir := _forward_to(_target - Vector3(-.075, 0.0, 0.0)) # 从右侧握点向盆心瞄准。
	var high := smoothstep(.41, .76, _target.y) # 台上小盆的壶身举得更高，减少壶口不必要的下探。
	_stoop(.033 * (1.0 - high) * w, (.19 + .17 * tip) * (1.0 - .56 * high) * w,
			high * .87 * w, high * (.041 + .044 * smoothstep(.42, .70, _target.z)) * w)
	_turn(&"R_Shoulder", Vector3.BACK, -.39 * high * w)
	_look(_target, .83 * w)
	var reach := _target - dir * lerpf(.35, lerpf(.253, .315, high), tip) # 倾倒时按高低盆各自的壶口投影收回手腕。
	reach.y = clampf(_target.y + lerpf(.386 + .065 * tip, .303 + .014 * tip, high), .49, 1.082)
	var carry := _pose(&"C_Hips").origin + Vector3(-.142, -.015, .075) # 先从右手侧提壶，在身体跟前转正。
	var grip := carry.lerp(reach, smoothstep(.04, .93, w)) # 沿手臂可达范围逐渐抬高把手。
	var fingers := Vector3(.65, -.72, .23).lerp(Vector3(.42, -.86, .29), tip) # 四指向壶环内侧收拢。
	_place_hand(-1.0, grip, fingers, dir, Vector3(-1.0, -.47, -.30), w)
	var hand := _palm(-1.0) # 壶柄贴住解算后的掌面，超出臂展时也不会与手分开。
	var rim := Basis(dir, Vector3.UP, dir.cross(Vector3.UP)) # 壶嘴的本地正 X 轴对准泥土。
	var tilt := .07 - lerpf(.97, .75, high) * tip + .010 * sin(_phase * 8.0) * tip # 即便是台盆，莲蓬出水面仍向下。
	var size := .75 * maxf(.001, smoothstep(.02, .42, w)) # 在抬壶过程中从握点显现。
	var basis_at_hand := (rim * Basis(Vector3.BACK, tilt)).scaled_local(Vector3.ONE * size) # 握把为实际转轴。
	var tool_pose := Transform3D(basis_at_hand, hand - basis_at_hand * WateringTool.GRIP) # 反算壶心，倾倒时杜绝滑把。
	var support := tool_pose * WateringTool.BASE # 另一只手真正托住搪瓷壶底。
	_place_hand(1.0, support, Vector3(-.93, .10, .19), dir, Vector3(.85, -.68, -.26), smoothstep(.19, .94, w))
	_curl(-1.0, w * .96)
	_curl(1.0, w * .28)
	points[&"palm"] = hand
	points[&"spout"] = _tool.sample(tool_pose, _target, _phase)


## 保持朝向屏幕的安静姿势，让原有眨眼、胸廓呼吸和不对称的搭手保持可读。
func _watch() -> void:
	var sway := sin(_phase * .89) * .008 # 较慢的换重，不带动双脚平移。
	_turn(&"C_Spine", Vector3.BACK, (.037 + sway) * _weight)
	_turn(&"C_Chest", Vector3.RIGHT, (.058 + .012 * sin(_phase * 1.73)) * _weight)
	_look(_target, _weight)
	var waist := _pose(&"C_Hips").origin # 左腕在围兜旁轻搭，另一只手自然垂落。
	_place_hand(1.0, waist + Vector3(.052, .055, .086), Vector3(-.89, -.34, .30), Vector3(.2, .72, .60),
			Vector3(.84, -.54, -.31), _weight * .83)


## 按 [param depth] 米屈膝、以 [param lean] 弧度前探。[param heel] 会踮起双脚，[param advance] 米为重心前移量。
func _stoop(depth: float, lean: float, heel := 0.0, advance := 0.0) -> void:
	var left := _pose(&"L_Foot") # 先保存左右鞋跟，供下蹲后逆解。
	var right := _pose(&"R_Foot") # 不将前倾传给脚底。
	var hips := _pose(&"C_Hips") # 降髋时微微向后平衡。
	var toe_turn := Basis(Vector3.RIGHT, .88 * heel) # 鞋底绕鞋尖的真实前支点转动，而非整个人抬升。
	var toe_pivot := Vector3(0.0, 0.0, .080) # 实际鞋头在踝骨正前约八厘米处。
	var ankle_lift := toe_pivot - toe_turn * toe_pivot # 保持鞋尖在原地时，踝骨沿弧线自然抬起。
	hips.origin += Vector3(0.0, -depth + ankle_lift.y, -.17 * depth + advance)
	_rig.set_bone_global_pose(_bone(&"C_Hips"), hips)
	for side: float in [-1.0, 1.0]: # 两只膝盖前弯，脚在地坪上不滑动。
		var prefix := _side(side) # 当前侧的腿骨链。
		var foot := left if side > 0.0 else right # 原动画确定的脚印。
		_reach(prefix + "UpperLeg", prefix + "LowerLeg", prefix + "Foot", foot.origin + ankle_lift,
				Vector3(side * .16, .04, 1.0), smoothstep(0.0, .017, maxf(depth, maxf(heel, advance))))
		_set_basis(prefix + "Foot", toe_turn * foot.basis)
	_turn(&"C_Spine", Vector3.RIGHT, lean * .61)
	_turn(&"C_Chest", Vector3.RIGHT, lean * .39)


## 将 [param target] 分摊到胸、颈和头的视线旋转。[param amount] 控制回望原待机的程度。
func _look(target: Vector3, amount: float) -> void:
	var head := _pose(&"C_Head") # 胸部在取水和拍触前已产生一部分转向。
	var head_turn := head.basis.orthonormalized() * _standing_head.transposed() # 从本帧原动作到现在的世界轴转动。
	var eyes := head.origin + head_turn * Vector3(0.0, .115, .065) # 封板脸部实际眼线。
	var sight := target - eyes # 角色站立时正 Z 是视线正前方。
	var forward := head_turn.z # 只补足躯干尚未完成的眼线角度。
	var yaw := (clampf(atan2(sight.x, sight.z), -.82, .82) - atan2(forward.x, forward.z)) * amount # 保留颈部自然活动范围。
	var pitch := (clampf(-atan2(sight.y, Vector2(sight.x, sight.z).length()), -.48, .79) + asin(clampf(forward.y, -1.0, 1.0))) * amount # 离开时逐渐撤销额外俯仰。
	_turn(&"C_UpperChest", Vector3.UP, yaw * .20)
	_turn(&"C_Neck", Vector3.UP, yaw * .41)
	_turn(&"C_Head", Vector3.UP, yaw * .39)
	_turn(&"C_Neck", Vector3.RIGHT, pitch * .45)
	_turn(&"C_Head", Vector3.RIGHT, pitch * .55)


## 将 [param side] 侧掌心送至 [param target]，指向 [param fingers]，拇指边缘靠 [param thumb]。
## [param pole] 指定肘部弯曲方向，[param amount] 从原动画过渡，目标超出臂展时就近够取。
func _place_hand(side: float, target: Vector3, fingers: Vector3, thumb: Vector3, pole: Vector3, amount: float) -> void:
	var prefix := _side(side) # 本侧的手与上、下臂。
	var hand := _pose(prefix + "Hand") # 手臂解算前的原腕姿态保留给过渡。
	var frame := _frame(fingers, thumb) # 由展指方向及拇指侧确定掌面法线。
	var wrist := target - frame.x * PALM_LENGTH - frame.z * (PALM_DEPTH * side) # 逆推出腕骨而不是让腕关节直接戳入物件。
	_reach(prefix + "UpperArm", prefix + "LowerArm", prefix + "Hand", wrist, pole, amount)
	var desired := frame * _hand_frame(prefix).transposed() # 将模型左右掌不同的原始局部轴映射到实际姿态。
	_set_basis(prefix + "Hand", hand.basis.orthonormalized().slerp(desired, amount))


## 返回 [param side] 侧在当前骨姿下真正的掌心接触点。
func _palm(side: float) -> Vector3:
	var prefix := _side(side) # 用同一局部手掌标定实际接触面。
	var hand := _pose(prefix + "Hand") # 右手可能因目标过远停在可达的边缘。
	var frame := hand.basis * _hand_frame(prefix) # 当前实际掌面三轴。
	return hand.origin + frame.x * PALM_LENGTH + frame.z * (PALM_DEPTH * side)


## 让 [param side] 的各指沿真实指根轴围住壶柄，[param amount] 为握紧程度。
func _curl(side: float, amount: float) -> void:
	var prefix := _side(side) # 左手托底，右手扣住圆环。
	var frame := _pose(prefix + "Hand").basis * _hand_frame(prefix) # 掌面的拇指侧也是屈指轴。
	for finger: String in ["Index", "Middle", "Ring", "Little"]: # 一至三节递减，形成包裹壶柄的弧形。
		_turn(prefix + finger + "1", frame.y, -side * .67 * amount)
		_turn(prefix + finger + "2", frame.y, -side * .99 * amount)
		_turn(prefix + finger + "3", frame.y, -side * .48 * amount)
	_turn(prefix + "Thumb1", frame.x, side * .37 * amount)
	_turn(prefix + "Thumb2", frame.y, -side * .33 * amount)


## 根据关节 [param upper]、[param lower]、[param tip] 的实测长度完成双段逆解。
## [param target] 是末端目标，[param pole] 指向弯曲侧，[param amount] 混合局部关节旋转，保留关节长度。
func _reach(upper: StringName, lower: StringName, tip: StringName, target: Vector3, pole: Vector3, amount: float) -> void:
	if amount <= .0001:
		return
	var a := _bone(upper) # 髋或肩关节。
	var b := _bone(lower) # 膝或肘关节。
	var c := _bone(tip) # 踝或腕关节。
	var start := _rig.get_bone_global_pose(a).origin # 整条链的固定端。
	var middle := _rig.get_bone_global_pose(b).origin # 保留原始上段真实长度。
	var end := _rig.get_bone_global_pose(c).origin # 保留原始下段真实长度。
	var upper_length := start.distance_to(middle) # 两段长度均使用本帧原模型的米制骨长。
	var lower_length := middle.distance_to(end) # 允许左右肢体略有不对称。
	var ray := target - start # 沿目标方向截取可达长度。
	var distance := clampf(ray.length(), absf(upper_length - lower_length) + .0001, upper_length + lower_length - .0001) # 可达长度避开完全伸直时的奇点。
	var axis := ray.normalized() if ray.length_squared() > .000001 else Vector3.DOWN # 防止短目标退化。
	var bend := pole.slide(axis) # 选取朝向肘尖或膝尖的分量构成关节平面。
	if bend.length_squared() < .000001:
		bend = Vector3.RIGHT.slide(axis) if absf(axis.x) < .8 else Vector3.UP.slide(axis)
	var along := (upper_length * upper_length - lower_length * lower_length + distance * distance) / (2.0 * distance) # 膝或肘在目标轴上的投影长度。
	var height := sqrt(maxf(0.0, upper_length * upper_length - along * along)) # 余弦定理给出的关节离轴高度。
	var joint := start + axis * along + bend.normalized() * height # 完整支撑姿态下的膝或肘。
	var before_a := _rig.get_bone_pose_rotation(a) # 过渡在各关节的局部坐标中处理。
	var before_b := _rig.get_bone_pose_rotation(b) # 避免外侧轴向在动作刚进入时弹跳。
	_aim(a, b, joint)
	_aim(b, c, start + axis * distance)
	if amount < .99999:
		_rig.set_bone_pose_rotation(a, before_a.slerp(_rig.get_bone_pose_rotation(a), amount))
		_rig.set_bone_pose_rotation(b, before_b.slerp(_rig.get_bone_pose_rotation(b), amount))


## 旋转 [param parent] 使 [param child] 在骨架空间指向 [param target]，保留原动画扭转和骨长。
func _aim(parent: int, child: int, target: Vector3) -> void:
	var pose := _rig.get_bone_global_pose(parent) # 待调整的关节变换。
	var from := (_rig.get_bone_global_pose(child).origin - pose.origin).normalized() # 当前骨段方向。
	var to := (target - pose.origin).normalized() # 解算后的实际骨段方向。
	pose.basis = Basis(Quaternion(from, to)) * pose.basis
	_rig.set_bone_global_pose(parent, pose)


## 返回 [param prefix] 手掌实际局部坐标架，指根中线和食指至小指的宽度来自源骨架。
func _hand_frame(prefix: String) -> Basis:
	if not _hand_frames.has(prefix):
		var along := _rig.get_bone_rest(_bone(prefix + "Middle1")).origin # 腕至中指根。
		var radial := _rig.get_bone_rest(_bone(prefix + "Index1")).origin - _rig.get_bone_rest(_bone(prefix + "Little1")).origin # 从小指根量到拇指侧。
		_hand_frames[prefix] = _frame(along, radial)
	return _hand_frames[prefix]


## 以 [param along] 为指向、[param radial] 为拇指侧，得到可正交旋转的三轴。
func _frame(along: Vector3, radial: Vector3) -> Basis:
	var x := along.normalized() # 掌心朝指根的轴。
	var y := radial.slide(x).normalized() # 掌宽在垂直指向平面的分量。
	return Basis(x, y, x.cross(y))


## 返回对准 [param target] 的水平朝向。重合时沿人物本地正前方。
func _forward_to(target: Vector3) -> Vector3:
	var flat := Vector3(target.x, 0.0, target.z) # 家具身体近侧的水平方位。
	return flat.normalized() if flat.length_squared() > .000001 else Vector3.BACK


## 将 [param id] 在骨架空间绕 [param axis] 旋转 [param angle] 弧度，保留本关节的位置。
func _turn(id: StringName, axis: Vector3, angle: float) -> void:
	var pose := _pose(id) # 已包含该帧上游骨的最终朝向。
	pose.basis = Basis(axis.normalized(), angle) * pose.basis
	_rig.set_bone_global_pose(_bone(id), pose)


## 保留 [param id] 的位置，将腕或鞋的骨架空间朝向放在 [param basis]。
func _set_basis(id: StringName, basis: Basis) -> void:
	var pose := _pose(id) # 只替换朝向，保留逆解末端。
	pose.basis = basis
	_rig.set_bone_global_pose(_bone(id), pose)


## 返回 [param id] 当前的骨架空间变换。
func _pose(id: StringName) -> Transform3D:
	return _rig.get_bone_global_pose(_bone(id))


## 返回源模型中 [param id] 对应的带前缀骨号。
func _bone(id: StringName) -> int:
	if not _bones.has(id):
		_bones[id] = _rig.find_bone("J_Bip_" + String(id))
	return _bones[id]


## 根据 [param side] 返回 Shipa 骨名侧别。模型的正 X 为左手侧。
func _side(side: float) -> String:
	return "L_" if side > 0.0 else "R_"
