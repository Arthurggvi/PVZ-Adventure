## NIAGAKCAB 的光学底片。每秒取八次井壁、三维台面与临镜飞翼，倒着读取刚经历的三秒。
## 保留一张循环使用的显存图集，不读回像素、不接触牌栏或输入，也不修改真正的战斗记录。
extends RefCounted

## 机芯走时和可见画幅来自这一次钟楼战斗。
const Tower := preload("res://scripts/adventure/clock_tower/tower.gd")
## 飞翼、临窗的八足另有独立景深，近景不可见时不取上次的陈旧像素。
const Passage := preload("res://scripts/adventure/clock_tower/eternity/near_pass.gd")
## 图集每行和每列的格数。四秒半容纳三秒历史、一秒倒行和余辉。
const GRID := 6
## 底片只在折射和反光中出现。整张图集大小为 2688 × 1512，八位 RGBA 颜色约占 15.5 MiB。
const TILE := Vector2i(448,252)
## 两次正常曝光相隔的演出秒，跨过时刻不补空帧。
const STEP := .125
## 右舷印座的位置是天使离轴时唯一可接管回拨的光心。
const Seals := preload("res://scripts/adventure/clock_tower/eternity/seals.gd")
## 从退回的第二光层里显出入口时钟的真身。
const Ratchet := preload("res://scripts/adventure/clock_tower/eternity/ratchet.gd")
## 逆转时唯一的分度轴。
var reverse: Ratchet
## 这一局正在照明的钟楼。
var hall: Tower
## 真正的近景摄影机。
var foreground: Passage
## 完整特效下才为场内首领分配的唯一一张循环底片。
var roll: SubViewport
## 复用同一个取景矩形，每次恰写一格。
var gate: ColorRect
## 每一格拍下时对应的战斗秒。倍速切换后仍能按战斗档案的原时刻回看。
var stamped := PackedFloat64Array()
## 与本轮生命和位置恢复共用的战斗时刻。逆行三次的节奏仍取演出秒。
var struck := .0
## 记录下一处可覆盖的位置。
var cursor := 0
## 本次有效的底片数。清屏、跳过开场和降低特效后从零重新累积。
var count := 0
## 下一次允许曝光的演出秒。
var next := .0
## 已经脱离植株的原生樱桃烟焰，按各自被扣住的演出秒退回。只持有短命的局部材质。
var embers: Dictionary[ShaderMaterial,float] = {}
## 是否需要在冷却后收回本次的折射参数。
var engaged := false

## [param room] 的光学分层与 [param front] 同步进入同一张底片。
func _init(room: Tower,front: Passage) -> void:
	hall = room
	foreground = front
	stamped.resize(GRID*GRID)

## 仅在开场帷幕已经让开且未使用精简渲染时启用，不增加普通战斗的视口。
func _mount() -> void:
	reverse = Ratchet.new(hall.lift.pivot)
	reverse.root.hide()
	roll = SubViewport.new()
	roll.name = "Afterimage"
	roll.disable_3d = true
	roll.world_2d = World2D.new()
	roll.gui_disable_input = true
	roll.size = TILE*GRID
	roll.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	roll.render_target_update_mode = SubViewport.UPDATE_DISABLED
	hall.add_child(roll)
	gate = ColorRect.new()
	gate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gate.size = TILE
	var emulsion := ShaderMaterial.new() # 只取合成前的原始光，不会把倒影再摄入底片。
	emulsion.shader = preload("res://shaders/adventure/clock_tower/negative.gdshader")
	emulsion.set_shader_parameter("shaft",hall.output.get_shader_parameter("nave"))
	emulsion.set_shader_parameter("board",hall.output.get_shader_parameter("engine"))
	emulsion.set_shader_parameter("air",foreground.texture)
	gate.material = emulsion
	roll.add_child(gate)
	hall.output.set_shader_parameter("negative",roll.get_texture())

## 在演出秒 [param now] 只写进一格，以历史快照使用的战斗秒 [param action] 标记。
## 物理时钟尚未前进时不拍重帧，保证每次插值的时间跨度大于零。
func _photograph(now: float,action: float) -> void:
	if count>0 and action<=stamped[posmod(cursor-1,GRID*GRID)]:
		return
	gate.position = Vector2i(cursor%GRID,cursor/GRID)*TILE
	(gate.material as ShaderMaterial).set_shader_parameter("nearby",foreground.visible)
	roll.render_target_update_mode = SubViewport.UPDATE_ONCE
	stamped[cursor] = action
	cursor = (cursor+1)%(GRID*GRID)
	count = mini(GRID*GRID,count+1)
	next = now+STEP-fmod(maxf(.0,now-next),STEP)

## 为 [param target] 战斗秒找出两张相邻底片，返回格号、混合量和可用程度。短于三秒时不采空白格。
func _read(target: float) -> Vector4:
	if count<2:
		return Vector4.ZERO
	var newer := posmod(cursor-1,GRID*GRID) # 最新的实际曝光。
	for step: int in range(1,count): # 从最新一格开始回走。
		var older := posmod(newer-1,GRID*GRID) # 图集可跨首尾边界。
		if stamped[older]<=target:
			var alpha := clampf(inverse_lerp(stamped[older],stamped[newer],target),.0,1.) # 非等距插值。
			return Vector4(older,newer,alpha,1.)
		newer = older
	return Vector4(newer,newer,.0,1.-smoothstep(.0,.297,stamped[newer]-target))

## 对 [param effects] 里仍在起爆的原版樱桃火团收光。以 [param when] 为第一响，[param axis] 为世界坐标的回拨终点。
## 这里只接管既有表现，不播放第二次爆炸，不以烟团来判断是否激发反击。转职配色与二次爆炸各自保留。
func snuff(effects: Node,when: float,axis: Vector2) -> void:
	if hall.economical or not is_instance_valid(effects):
		return
	for part: Node in effects.get_children(): # 只有脱离引信、由战场接管的显示节点在这一层。
		var blast := part as BombEffectCherryBomb # 其他卡片的伤害和范围标记不动。
		if not is_instance_valid(blast) or blast.is_queued_for_deletion() or not blast.visible or not blast.cherry_presentation:
			continue
		if blast.small_burst or blast.promotion_visual_rank>0 or blast.material!=null or not blast.explosive_font.visible:
			continue
		var at := blast.global_position # 实际引信爆心，和前景材质共用战斗坐标。
		var coal := ShaderMaterial.new() # 同时引爆的不同樱桃沿不同方向收拢。
		coal.shader = preload("res://shaders/adventure/clock_tower/cinder.gdshader")
		coal.set_shader_parameter("journey",Vector4(at.x,at.y,axis.x,axis.y))
		blast.material = coal
		blast.explosive_font.self_modulate.a = .0
		embers[coal] = when

## 按 [param strike] 查询上次反击已收回的三齿。返回零到一的进度，新反击打断的旧投影直接收完。
## 角色与底片共用此读数，避免按渲染帧数和僵尸自身时速分别推进。
func phase(strike: float) -> float:
	if not is_instance_valid(hall) or hall.cathedral==null:
		return 1.
	var dial := hall.cathedral # 即使上一次尚未走完，也从刚刚扣住的齿开始。
	if strike!=dial.turning or dial.previous>=dial.due:
		return 1.
	return clampf(inverse_lerp(dial.previous,dial.due,dial.borrowed),.0,1.)

## [param now] 控制擒纵声与收拢，单位是演出秒。[param action] 是实际入档的战斗秒。
## [param focus] 锁在受击时的主眼或印座，倍速变化不移动这次回放的终点。
func expose(now: float,action: float,focus: Vector2) -> void:
	if hall.economical or hall.obscured:
		if is_instance_valid(roll):
			clear()
		return
	if not is_instance_valid(roll):
		_mount()
	if now>=next:
		_photograph(now,action)
	for coal: ShaderMaterial in embers.keys(): # 两次回拨挨得再近，也不让上次已经熄灭的火团亮回来。
		var age := now-embers[coal] # 从各自的起爆时刻开始计时。
		coal.set_shader_parameter("elapsed",age)
		if age>=.463:
			embers.erase(coal)
	var escapement := hall.cathedral # 连续被反击时仍从上一齿运动到当前终点。
	var t := now-escapement.turning # 从被灰烬击中起算，不随全场逆走。
	if t<.0 or t>1.247:
		if engaged:
			_reset()
		return
	var teeth := phase(escapement.turning)*3. # 当前这次回拨总计三秒。
	reverse.expose(focus,t,teeth,focus==Seals.CENTER)
	var frames := _read(struck-clampf(teeth,.0,3.)) # 由真身经历过的景象向三秒前逆放。
	var winding := Vector4(focus.x,focus.y,t,teeth) # 固定中心，机械台和井壁使用同一把尺。
	hall.output.set_shader_parameter("winding",winding)
	hall.output.set_shader_parameter("frames",frames)
	hall.lift.surface.set_shader_parameter("winding",winding)
	engaged = true

## 仅熄灭倒影，继续记录下一次可能回拨的现场。
func _reset() -> void:
	if reverse!=null and is_instance_valid(reverse.root):
		reverse.root.hide()
	if is_instance_valid(hall):
		hall.output.set_shader_parameter("winding",Vector4.ZERO)
		hall.lift.surface.set_shader_parameter("winding",Vector4.ZERO)
	engaged = false

## 退场与降低特效都释放图集和材质上的纹理引用。允许在舞台拆除期间重复调用。
func clear() -> void:
	for coal: ShaderMaterial in embers: # 提前结束时让火星停在退场态。
		coal.set_shader_parameter("elapsed",1.)
	embers.clear()
	_reset()
	if is_instance_valid(hall):
		hall.output.set_shader_parameter("negative",null)
	if is_instance_valid(roll):
		roll.render_target_update_mode = SubViewport.UPDATE_DISABLED
		roll.queue_free()
	if reverse!=null and is_instance_valid(reverse.root):
		reverse.root.queue_free()
	reverse = null
	roll = null
	gate = null
	cursor = 0
	count = 0
	next = .0
