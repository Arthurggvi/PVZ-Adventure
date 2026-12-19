## 降临后共用一架有阻尼的镜头。声源、结构传力和折光都从同一个碰撞点起算。
extends RefCounted

## 局内两台离屏相机最终共用的平面。
const Tower := preload("res://scripts/adventure/clock_tower/tower.gd")
## 声画与两副夹爪共用的锁销断开时间。
const Shackle := preload("res://scripts/adventure/clock_tower/eternity/shackle.gd")
## 只向神座和七印反射，保持玩家植物与主灯互不干扰。
const Daylight := preload("res://scripts/adventure/clock_tower/eternity/daybreak.gd")
## 位移与光压的相对幅度、波形编号、传播速度（每秒跨过的屏高）、敲击延迟秒。
## 光压编号与 pressure.gdshaderinc 共用。预告只有声音，不触发震动。
const FORCES := {
	&"bell_a":Vector4(.71,1.,2.39,.0),
	&"bell_b":Vector4(.92,1.,2.61,.0),
	&"wake":Vector4(.723,2.,3.71,.0),
	&"ascend":Vector4(.877,3.,2.83,.0),
	&"break":Vector4(1.19,4.,2.54,.0),
	&"pier":Vector4(.546,5.,2.35,.0),
	&"shutter":Vector4(.843,9.,3.219,.0),
	&"plunge":Vector4(1.398,6.,2.42,Shackle.SNAP),
	&"rays":Vector4(.823,7.,2.07,.0),
	&"rewind":Vector4(1.047,8.,2.187,.953),
	&"moor":Vector4(.716,9.,2.42,.0),
	&"finale":Vector4(1.137,10.,1.978,.0)
}
## 与 pressure.gdshaderinc 中的数组长度一致。退场和回溯可以叠在碎石或掠翼上。
const COUNT := 4
## 跟随真实承板的薄片与尘团。
const Filings := preload("res://scripts/adventure/clock_tower/eternity/filings.gd")
## 与机台同一视口，使用甲板深度。
var grit: Filings
## 亮起的铜台等效为一处面积光的中心。只借一个无投影点光，重合时按能量分配位置和色温。
var bounce: OmniLight3D
## 当前是否旁路负载表现。
var quiet := true
## 第一份为归一化落点、起始秒和强度；送着色器前换成相对秒。
var sources := PackedVector4Array()
## 单位方向、传力方式和速度，与 [member sources] 一一对应。
var vectors := PackedVector4Array()
## 供当帧重投影的定长光场。
var projection := PackedVector4Array()
## 只借用本关摄影机，不动通用震动占用的 offset。
var camera: Camera2D
## 进入战斗大景时的像素标定。
var scale := Vector2.ONE
## 包含新增上方留白的世界范围。
var aperture := Rect2()
## 画幅已经被推进，下一次静止须回到原位。
var displaced := false
## 远井、台面共用同一波前。
var surfaces: Array[ShaderMaterial] = []
## 最近一次停顿前是否上传过击波。
var active := false
## 致命一击的舞台秒。尚未敲响的冲击随原声退下，终曲不受影响。
var cutoff := INF

## [param hall] 提供渲染材质和实际画幅；[param view] 已在本局完成扩幅，只取一次标定。
func bind(hall: Tower,view: Camera2D) -> void:
	camera = view
	scale = view.zoom
	aperture = hall.aperture
	surfaces = [hall.output,hall.lift.surface]
	hall.output.set_shader_parameter("bounds",Vector4(aperture.position.x,aperture.position.y,aperture.size.x,aperture.size.y))
	vectors.resize(COUNT)
	projection.resize(COUNT)
	quiet = hall.economical
	grit = Filings.new(hall.lift.motion)
	hall.lift.pivot.add_child(grit)
	bounce = make_bounce()
	bounce.hide()
	hall.lift.pivot.add_child(bounce)

## 创建机台反照灯，实战与降临预绘必须使用同一层位和范围。返回值尚未入树，由调用处挂接和回收。
static func make_bounce() -> OmniLight3D:
	var light := OmniLight3D.new() # 与日照相同的神座和七印受光层。
	light.light_cull_mask = Daylight.MASK|Daylight.SEALS
	light.layers = Daylight.MASK
	light.omni_range = 71.84
	light.omni_attenuation = .436
	return light

## [param cue] 与录音同名；[param at] 在战斗平面，[param axis] 是作用方向；
## [param now] 用舞台秒，让声压不随快进升调。[param weight] 用于六掠逐渐加重。
func excite(cue: StringName,at: Vector2,axis: Vector2,now: float,weight: float) -> void:
	if quiet or not is_instance_valid(camera) or not FORCES.has(cue):
		return
	var spec: Vector4 = FORCES[cue] # 同一座塔的传播与机械响应。
	var center := (at-aperture.position)/aperture.size # 与投影光源一致的原点。
	var direction := axis.normalized() # 保留飞越时的左右方向。
	if sources.size()==COUNT:
		var oldest := 0 # 清出最早传完的余波，保留还在收拢的逆行和即将断开的缆索。
		for i: int in range(1,COUNT): # 延迟落点的顺序和收到命令的顺序可能不同。
			if sources[i].z<sources[oldest].z:
				oldest = i
		_erase(oldest)
	vectors[sources.size()] = Vector4(direction.x,direction.y,spec.y,spec.z)
	sources.append(Vector4(center.x,center.y,now+spec.w,spec.x*weight))
	if is_instance_valid(grit):
		grit.strike(cue,at,direction,now+spec.w,spec.x*weight)

## 同时收回 [param i] 处的落点与方向，着色器仍接收四个槽位。
func _erase(i: int) -> void:
	sources.remove_at(i)
	vectors.remove_at(i)
	vectors.append(Vector4.ZERO)

## 从 [param now] 秒起卸载尚未抵达的冲击，已弹起的碎片和已经敲响的钟自然停下。
func coast(now: float) -> void:
	cutoff = now
	if is_instance_valid(grit):
		grit.coast(now)

## 由冲击后的 [param age] 秒求惯性位移。首次行程约四帧，碰到挡铁后两次回弹，静止处速度归零。
static func stroke(age: float) -> float:
	if age<=.0 or age>=.842:
		return .0
	var strike := 1.537*sin(26.38*age)*exp(-8.53*age) # 主梁回弹比第一次偏转小约三分之二。
	var latch := .192*sin(63.13*age)*exp(-10.73*age) # 铆钉的短行程。
	var tail := .227*sin(13.17*age)*exp(-4.58*age) # 长索缓慢复位。
	return (strike+latch+tail)*smoothstep(.0,.046,age)*(1.-smoothstep(.436,.842,age))

## [param now] 是显示帧时间；[param tension] 表示吸光、长明和逆行阶段；[param eye] 为聚焦的世界坐标。
## [param reduced] 时回正相机并旁路光场。输出仅作用于战场画布，不写入逻辑位置。
func expose(now: float,tension: Vector3,eye: Vector2,reduced: bool) -> void:
	if not is_instance_valid(camera):
		return
	if reduced:
		if not quiet:
			clear()
		quiet = true
		return
	quiet = false
	var displacement := Vector2.ZERO # 实际画面内的惯性位移，单位为世界像素。
	var lift := .0 # 镜头前行距离，以原始视野的倍率表示。
	var fill := .512*tension.y+.298*tension.z # 长明时甲板把瞳光反射回下颌。
	var reflection := (eye+Vector2(.0,349.))*fill # 以实际交互画布为参考的反光中心。
	var silver := .298*tension.z # 逆行与断索是冷光，报时与开眼是铜金。
	var bloom := .0 # 全局散射量；只取最强的单次响应，防止快速战斗叠白。
	for i: int in range(sources.size()-1,-1,-1): # 从末项清退已离开视锥的波。
		if now-sources[i].z>1.146:
			_erase(i)
	for i: int in range(sources.size()): # 两个定长数组的有效槽始终从零开始。
		var front := sources[i] # 传给 GPU 前把绝对秒转换为相对秒。
		var t := now-front.z # 断索和逆行先有负时间的蓄力。
		if front.z>cutoff+.001 and vectors[i].z!=10.:
			front.w *= 1.-smoothstep(.0,.173,now-cutoff)
		front.z = t
		projection[i] = front
		if t<.0:
			continue
		var data := vectors[i] # 只在冲击方向上做主要运动。
		var axis := Vector2(data.x,data.y) # 与声像同向。
		var pass_by := data.z==2. # 扑击是掠过镜头，不是砸停在地面。
		var turn := t*(1.23 if pass_by else .881 if data.z==6. else 1.) # 失重后承重索回摆更慢。
		var recoil := stroke(turn) # 上下以外的小偏角由短轴收束。
		var echo := stroke(turn-.072)*(.117 if pass_by else .216) # 偏心受力的二次响应。
		displacement += (axis*recoil+axis.orthogonal()*echo)*front.w*(5.68 if pass_by else 7.44)
		var inertia := smoothstep(.0,.044,turn)*(1.-smoothstep(.127,.874,turn)) # 短促的冲程与长缓冲。
		lift += front.w*(.0091 if pass_by else .0157)*inertia
		var light := smoothstep(.0,.036,t)*(1.-smoothstep(.041,.461,t)) # 锐边先亮、漫反射后落。
		var flux := front.w*light*(.31 if pass_by else .68 if data.z==5. else 1.) # 拱石和掠翼只留弱反光。
		bloom = maxf(bloom,flux)
		reflection += (aperture.position+Vector2(front.x,front.y)*aperture.size)*flux
		fill += flux
		if pass_by or data.z==6. or data.z==8.:
			silver += flux
	_illuminate(reflection,fill,silver)
	if is_instance_valid(grit):
		grit.expose(now,bloom+.389*tension.y)
	_lens(displacement,lift+.0086*tension.x+.0093*tension.y+.0136*tension.z)
	if sources.is_empty() and tension.is_zero_approx():
		_dim()
		return
	var aim := (eye-aperture.position)/aperture.size # 视线由大眼而来，随真身穿过构架。
	var exposure := Vector4(tension.x,bloom,tension.y,tension.z) # 吸光、散射、照射、逆时。
	for coat: ShaderMaterial in surfaces: # 镜头和机台独立着色，共享原点，前景不采样角色贴图。
		coat.set_shader_parameter("compression",exposure)
		coat.set_shader_parameter("fulcrum",aim)
		coat.set_shader_parameter("wave_count",sources.size())
		if not sources.is_empty():
			coat.set_shader_parameter("impacts",projection)
			coat.set_shader_parameter("propagation",vectors)
	active = true

## 将亮面中心 [param weighted] 除以总照度 [param flux]，以 [param cool] 的占比调色。
## 落在机台与铜钟的共同纵深，近翼、背翼和角膜各自取真实距离与入射角。
func _illuminate(weighted: Vector2,flux: float,cool: float) -> void:
	if not is_instance_valid(bounce):
		return
	bounce.visible = flux>.004
	if not bounce.visible:
		return
	var spot := weighted/flux # 投影到前镜标定的反射点。
	var focal := Daylight.Deck.FOCAL # 与钟腔和封印共享焦距。
	bounce.position = Daylight.Deck.camera()*(Vector3(spot.x-711.,400.-spot.y,-focal)*(47.71/focal))
	bounce.light_color = Color("ffb46c").lerp(Color("96d5ff"),cool/flux)
	bounce.light_energy = 1.73*minf(flux,1.423)

## 将 [param shift] 的惯性行程限制在 [param zoom_in] 的安全裁切量以内。移动和缩放用同一帧更新。
func _lens(shift: Vector2,zoom_in: float) -> void:
	var amount := minf(.042,zoom_in) # 镜片压进与退出各一次，不跟随反冲方向反复拉焦。
	if amount<.00001:
		_restore()
		return
	var limit := aperture.size*.469 # 行程始终小于当帧镜片提供的余幅，留一点边框裕量。
	var travel := shift.limit_length(14.23) # 连续受力时不累加到足以跳过一格。
	var demand := maxf(absf(travel.x)/limit.x,absf(travel.y)/limit.y) # 水平和垂直方向共用一个限幅，保留方向。
	if demand>amount:
		travel *= amount/demand
	var gain := 1.+amount # 相机锚点在左上，抵消变焦造成的单向位移。
	camera.zoom = scale*gain
	camera.global_position = aperture.position+(aperture.size*(amount*.5)-travel)/gain
	camera.force_update_scroll()
	displaced = true

## 最后一帧精确归位，保留原生关卡道具的独立晃动。
func _restore() -> void:
	if not displaced or not is_instance_valid(camera):
		return
	camera.zoom = scale
	camera.global_position = aperture.position
	if camera.is_inside_tree():
		camera.force_update_scroll()
	displaced = false

## 平稳时只清空一次着色器开关。
func _dim() -> void:
	if not active:
		return
	for coat: ShaderMaterial in surfaces: # 着色器参数在本场的子视口之间共享。
		coat.set_shader_parameter("compression",Vector4.ZERO)
		coat.set_shader_parameter("wave_count",0)
	active = false

## 结束、退场或切换简化表现时都能重复调用。
func clear() -> void:
	sources.clear()
	if is_instance_valid(bounce):
		bounce.hide()
	if is_instance_valid(grit):
		grit.clear()
	_dim()
	_restore()

## 首领离场后同局还会显示胜利结算，及时释放机台下的独立实例。
func release() -> void:
	clear()
	if is_instance_valid(grit) and not grit.is_queued_for_deletion():
		grit.queue_free()
	grit = null
	if is_instance_valid(bounce) and not bounce.is_queued_for_deletion():
		bounce.queue_free()
	bounce = null
	camera = null
	surfaces.clear()
