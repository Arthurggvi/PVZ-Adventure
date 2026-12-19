## 乱流程序弹身。只绘制弹体局部轮廓、尾迹及形变；真实运动和碰撞仍由原生组件负责。
extends Node2D
class_name RiftAmmoFlightArt

## 旋转弹身的原生保留绘制命令。
const RotatingArt = preload("res://scripts/rift/battle/rift_ammo_rotating_art.gd")
## 造型类型。
var _skin: String
## 篮中装填态只显示真实弹身，不绘制飞行尾迹或运动方向。
var _held: bool = false
## 本弹显示相位，单位战斗秒。
var _age: float = 0.0
## 真实弹体世界位置，用于计算尾迹方向。
var _previous: Vector2
## 移动方向的角度，局部画布转换后使用。
var _heading: float = 0.0
## 形变画布的刷新节流；真实移动及朝向每帧继续更新。
var _redraw_elapsed: float = 0.0
## 裂甲、吸血造型不含时相，只在引擎失效时重绘。
var _static_shape := false
## 重弹真实弹身素材；加农炮直接使用原生炮弹，不使用卡片缩略图。
var _heavy_texture: Texture2D
## 电弧和种荚仅更新同一画布项的变换；不持有弹体外的对象。
var _spin_item: RID

## [param skin] 已校验造型，[param held] 篮中装填态。两态共用造型，不生成额外素材。
static func make_visual(skin: String, held: bool = false) -> RiftAmmoFlightArt:
	var art := RiftAmmoFlightArt.new() # 同一个绘制器负责弹身与飞行表现。
	art._skin = skin
	art._held = held
	return art

## [param bullet] 离树原生弹体；[param skin] 已校验程序造型。无纹理及额外碰撞体。
static func attach(bullet: Bullet000NormBase, skin: String) -> void:
	var art: RiftAmmoFlightArt = make_visual(skin) # 单画布绘制整个弹体及短尾迹。
	var sprite: CanvasItem = bullet.get_node("Body/BulletBody") as CanvasItem # 仅隐藏原弹身，不替换原生物理。
	sprite.hide()
	bullet.disable_bullet_effect() # 程序弹不出现错误颜色豌豆碎屑；延迟表现无需先构造再禁用。
	bullet.get_node("Body").add_child(art)

## 捕获出生方向；抛射与直射共用画布。
func _ready() -> void:
	_previous = (get_parent() as Node2D).global_position
	_heading = global_rotation
	_static_shape = _skin in ["sunder", "leech", "explosive", "cob_cannon"]
	if _skin == "cob_cannon":
		_heavy_texture = load("res://assets/reanim/CobCannon_cob.png") as Texture2D
	elif _skin == "explosive":
		_heavy_texture = load("res://assets/rift/ui/icons/ammo_explosive.webp") as Texture2D
	if _skin in ["electric", "seed"]:
		_spin_item = RotatingArt.create(get_canvas_item(), _skin)
		RotatingArt.sample(_spin_item, _skin, _age)
	if _held and _static_shape:
		set_process(false) # 篮中静态弹没有任何独立时钟。

## [param delta] 为战斗时间；按真实飞行方向更新尾迹，形变不改变碰撞半径。
func _process(delta: float) -> void:
	if _held and not is_visible_in_tree():
		return # 被篮沿遮挡或空闲时不推进隐藏造型。
	if not _static_shape:
		_age += delta
	if not _held:
		var anchor: Node2D = get_parent() as Node2D # 使用真实弹身位置，不让绘制微动反馈到朝向。
		var at := anchor.global_position # 原生弹口世界坐标只读一次。
		var motion := at - _previous # 原生弹体真实位移。
		if motion.length_squared() > 0.001:
			_heading = motion.angle()
		_previous = at
		var angle := _heading - anchor.global_rotation # 保持原有朝向及追踪语义。
		if rotation != angle:
			rotation = angle
		# 有机微动只改变显示；其余造型不反复写零坐标。
		if _skin == "parasite":
			position.y = sin(_age * 10.0) * 1.2
		elif _skin == "slime":
			position.y = sin(_age * 16.0) * .7
	if _static_shape:
		return
	_redraw_elapsed += delta
	if _redraw_elapsed >= 1.0 / 30.0:
		_redraw_elapsed = fposmod(_redraw_elapsed, 1.0 / 30.0)
		if _spin_item.is_valid():
			RotatingArt.sample(_spin_item, _skin, _age)
		else:
			queue_redraw()

## 使用少量实色轮廓及高光，避免纹理、逐弹粒子系统和 Shader 材质。
func _draw() -> void:
	if _spin_item.is_valid(): # 首帧及引擎可见性失效仍同步至实际绘制相位。
		RotatingArt.sample(_spin_item, _skin, _age)
	match _skin:
		"slime": _draw_slime()
		"parasite": _draw_parasite()
		"spore": _draw_spore()
		"electric": _draw_electric()
		"explosive":
			if _heavy_texture != null:
				draw_texture_rect(_heavy_texture,Rect2(-18,-18,36,36),false)
		"cob_cannon":
			if _heavy_texture != null:
				draw_texture(_heavy_texture,-_heavy_texture.get_size()*0.5) # 原始像素尺寸，不参与卡片排版缩放。
		_: _draw_special()

## 黏液：前端饱满、后方拉丝；飞行时非刚体式呼吸形变。
func _draw_slime() -> void:
	var swell: float = 1.0 + 0.13 * sin(_age * 14.0) # 凝胶受风摆动。
	var points := PackedVector2Array() # 弹身闭合轮廓。
	for index: int in 18: # 有限采样，尾端尖细且连续。
		var a: float = TAU * float(index) / 18.0 # 极角。
		var x: float = cos(a) * (11.0 if _held else (12.0 if cos(a) >= 0.0 else 17.0)) # 装填凝胶保持团状，离手后拉伸。
		var y: float = sin(a) * 8.0 * swell * (0.82 + 0.18 * cos(a)) # 黏液体积感。
		points.append(Vector2(x, y))
	draw_colored_polygon(points, Color("#263b19"))
	var inside := PackedVector2Array() # 黑边内层，不创建另一张贴图。
	for p: Vector2 in points:
		inside.append(p * 0.84)
	draw_colored_polygon(inside, Color("#77b43d"))
	draw_circle(Vector2(3, -3), 4.0, Color("#cbe986"), true, -1, true)
	draw_circle(Vector2(6, -4), 1.8, Color("#efffce"), true, -1, true)
	if _held:
		return # 篮中只有真实凝胶，没有空气尾迹。
	for index: int in 3: # 三粒沿尾端滴落的黏液。
		var age: float = fposmod(_age * 5.0 + float(index) / 3.0, 1.0) # 可循环尾迹相位。
		var p := Vector2(-16.0 - 22.0 * age, sin(_age * 10.0 + index * 1.7) * 4.0 * age)
		draw_circle(p, (1.0 - age) * 3.2, Color(0.49, 0.76, 0.23, 0.7 * (1.0 - age)), true, -1, true)

## 寄生：独立紫褐色种荚、内核及四个不断出入荚膜的孢子；不是黏液的换色版本。
func _draw_parasite() -> void:
	var pulse: float = 1.0 + 0.12 * sin(_age * 9.0) # 有机种荚开合。
	draw_set_transform(Vector2.ZERO, sin(_age * 5.0) * 0.16, Vector2(1.15, 0.85 * pulse))
	draw_circle(Vector2.ZERO, 9.0, Color("#33233c"), true, -1, true)
	draw_circle(Vector2.ZERO, 7.4, Color("#895681"), true, -1, true)
	draw_circle(Vector2(2, -1), 4.7, Color("#ddae77"), true, -1, true)
	draw_arc(Vector2.ZERO, 6.7, 0.6, 4.5, 12, Color("#c78cab"), 1.4, true)
	draw_set_transform(Vector2.ZERO)
	for index: int in 4: # 四个漂浮孢子沿种荚不同高度运动。
		var a: float = _age * 7.0 + TAU * index / 4.0 # 相位。
		var p := Vector2(cos(a) * 14.0 - 6.0, sin(a) * 9.0) # 独立飞行粒点。
		draw_circle(p, 2.7, Color("#43344c"), true, -1, true)
		draw_circle(p, 1.7, Color("#e9bf90"), true, -1, true)
	if _held:
		return # 装填状态保留种荚和环绕颗粒，不产生尾迹。
	for index: int in 3: # 尾部孢尘。
		var t: float = fposmod(_age * 3.5 + index / 3.0, 1.0) # 渐隐相位。
		draw_circle(Vector2(-12.0 - 24.0 * t, sin(t * TAU + index) * 5.0), 2.6 * (1.0 - t), Color(0.77, 0.54, 0.75, 0.55 * (1.0 - t)), true, -1, true)

## 大喷孢子云：紫色喷雾团，不使用透明不可见的原版 fume 判定场景。
func _draw_spore() -> void:
	for index: int in 6: # 有限半透明云团。
		var a: float = TAU * index / 6.0 + _age * 2.0 # 云团相位。
		var p := Vector2(cos(a) * 11.0, sin(a) * 5.0) # 扁长烟团。
		draw_circle(p, 7.0 + 2.0 * sin(a * 2.0), Color(0.62, 0.38, 0.82, 0.48), true, -1, true)
	draw_circle(Vector2.ZERO, 6.5, Color(0.82, 0.66, 0.95, 0.7), true, -1, true)

## 电弹：亮核外层为短折线电弧。
func _draw_electric() -> void:
	draw_circle(Vector2.ZERO, 12.0, Color(0.14, 0.56, 0.92, 0.18), true, -1, true)
	draw_circle(Vector2.ZERO, 7.5, Color("#1d698e"), true, -1, true)
	draw_circle(Vector2(2, -1), 5.3, Color("#a6ecff"), true, -1, true)
	# 四条外弧由原生子画布保留几何，仅按原相位旋转。

## 其余机制弹使用各自清晰剪影：裂甲晶片、易燃种荚、吸血水滴、震荡环。
func _draw_special() -> void:
	match _skin:
		"sunder":
			draw_colored_polygon(PackedVector2Array([Vector2(-14, -3), Vector2(-3, -8), Vector2(12, 0), Vector2(-2, 8)]), Color("#352f2d"))
			draw_colored_polygon(PackedVector2Array([Vector2(-10, -2), Vector2(-3, -5), Vector2(8, 0), Vector2(-2, 5)]), Color("#b8afa1"))
			draw_line(Vector2(-4, 0), Vector2(6, 0), Color("#f1d9b0"), 2.0, true)
		"seed":
			pass # 旋转种荚的全部原始图元由保留画布持有。
		"leech":
			draw_colored_polygon(PackedVector2Array([Vector2(-14, 0), Vector2(-4, -7), Vector2(7, -7), Vector2(10, 0), Vector2(7, 7), Vector2(-4, 7)]), Color("#4e2433"))
			draw_circle(Vector2(2, 0), 6.0, Color("#b54b68"), true, -1, true)
			draw_circle(Vector2(4, -2), 2.8, Color("#f2a4a8"), true, -1, true)
		"shock":
			draw_circle(Vector2.ZERO, 7.5, Color("#8665a3"), true, -1, true)
			draw_circle(Vector2.ZERO, 4.2, Color("#e4d4f0"), true, -1, true)
			draw_arc(Vector2.ZERO, 11.0 + sin(_age * 13.0) * 2.0, -1.25, 1.25, 12, Color("#d3a8f3"), 2.0, true)


## [param what] 为节点销毁通知；低层画布不依赖树内退场顺序。
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _spin_item.is_valid():
		RenderingServer.free_rid(_spin_item)
