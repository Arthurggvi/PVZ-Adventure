## 堂吉诃德的正义突刺。原作血枪从分层裂纹中升起，实际接触后将硬血震成切面和地表碎浪。
extends Node2D

## 老堂吉诃德原攻击精灵里的主枪。
const FATHER: Texture2D = preload("res://assets/adventure/environment_fx/don_hardblood_father.webp")
## Sancho 原战斗动画里裁切出的侧枪。
const SANCHO: Texture2D = preload("res://assets/adventure/environment_fx/don_hardblood_sancho.webp")
## 深红裂槽、金色边焰和血晶的共享面片。
const Blood = preload("res://scripts/adventure/skills/don_hardblood_art.gd")

## 每次最多三枚按真实时轴调度的突刺。
var _strikes: Array
## 战斗时间轴秒数，不采用全局材质时间。
var _age: float = 0.0
## 突刺计划接触秒数，用于铺垫；爆纹由回执时间单独开启。
var _contact: float
## 由施放器指定的每枚血枪总寿命。
var _lifetime: float

## [param strikes] 为真实落点数据，[param contact]、[param life] 沿用施放器的接触和移除秒数。
func _init(strikes: Array, contact: float, life: float) -> void:
	_strikes = strikes
	_contact = contact
	_lifetime = life

## 将 [param age] 的实际战斗秒同步给地面、枪身及承伤闪面。
func paint(age: float) -> void:
	_age = age
	queue_redraw()

## 底座、原枪与承伤白刃分层，使得枪身不会被铺底的深红色吞没。
func _draw() -> void:
	var ground := Blood.Batch.new() # 所有已入场突刺的裂面合并在枪身后一次绘制。
	for strike: Variant in _strikes: # 最多三处，时间错开。
		var t: float = _age - strike.begin # 当前这一组从实际入场算起。
		if t >= 0.0 and t < _lifetime:
			var contact_age: float = _age - strike.contact_at if strike.visible_contact else -1.0 # 接触回执前不铺闪面。
			_foundation(ground, strike.point, maxf(32.0, strike.pitch.x), t, contact_age, strike.index)
	ground.submit(self)
	var sparks := Blood.Batch.new() # 兵刃上方只保留硬血闪片与实际承伤者反馈。
	for strike: Variant in _strikes: # 同一组按原枪身素材、裂片、受击次序绘制。
		var t: float = _age - strike.begin # 原动画公开时间轴。
		if t < 0.0 or t >= _lifetime:
			continue
		var unit: float = maxf(32.0, strike.pitch.x) # 1 个单位来自原生棋格横距，不依赖设计分辨率。
		var exit: float = 1.0 - smoothstep(_lifetime - 0.38, _lifetime, t) # 枪身与暗地面同步退出。
		var rise: float = smoothstep(_contact - 0.16, _contact, t) * (1.0 - smoothstep(_lifetime - 0.32, _lifetime - 0.07, t)) # 主枪一样按确认时刻刺出。
		if rise > 0.015:
			_draw_lances(strike.point, unit, rise, exit, strike.index)
		if strike.visible_contact:
			var time: float = _age - strike.contact_at # 掉帧跨过计划时刻时仍从原生真实接触开始闪。
			_shatter(sparks, strike.point, unit, time, strike.index)
			for recipient: int in strike.recipients.size(): # 护卫代伤的标记随承伤回执走，护罩吞掉整击没有标。
				Blood.receipt(sparks, strike.recipients[recipient], time, 0.86, recipient + strike.index * 31)
	sparks.submit(self)

## 在 [param point]、[param unit] 的实际落格铺暗漆圆印和渐入裂缝。
## [param time] 是预演秒数，[param contact_age] 在接触前为负数，[param seed_value] 固定裂口折角。
func _foundation(art: Blood.Batch, point: Vector2, unit: float, time: float, contact_age: float, seed_value: int) -> void:
	var wake: float = smoothstep(0.015, _contact - 0.11, time) # 裂槽从靶心张开，枪锋接触前已有清晰预警。
	if wake <= 0.0:
		return
	var exit: float = 1.0 - smoothstep(_lifetime - 0.45, _lifetime, time) # 干涸的尾幕只留暗红。
	var hit: float = (1.0 - smoothstep(0.055, 0.39, contact_age)) if contact_age >= 0.0 else 0.0 # 金白断裂只由实际提交开启。
	var scale := Vector2(unit * 1.21, unit * 0.31) # 漆底近似接地透视。
	var rim: Vector2 = scale * (0.47 + 0.54 * wake) # 扩张到与实际落点相符的地面尺度。
	art.ring(point, rim, -0.40, 5.72, unit * 0.26, Color(Blood.INK, wake * exit * 0.78), 27, unit * 0.045)
	art.ring(point, rim * 0.72, 0.28, 5.62, unit * 0.15, Color(Blood.CRIMSON, wake * exit * 0.75), 23, unit * 0.026)
	art.ring(point, rim * 0.95, 1.72, 3.24, 3.7 + hit * 4.5, Color(Blood.GOLD, wake * exit * (0.5 + hit * 0.44)), 18, unit * 0.022)
	for branch: int in 8: # 固定八支，每一支含两折及一根错位的支刺。
		var angle: float = float(branch) * TAU / 8.0 + float(seed_value) * 0.32 # 同一击从靶心等序展开。
		var spoke: Vector2 = Vector2.from_angle(angle) * scale * wake * (0.54 + 0.63 * absf(sin(float(branch) * 7.23))) # 长短不齐避免圆形模板感。
		var side: Vector2 = spoke.normalized().orthogonal() # 裂缝向各自侧面折偏。
		var shoulder: Vector2 = point + spoke * 0.31 + side * unit * wake * sin(angle * 5.2) * 0.16 # 起裂第一道折角。
		var knee: Vector2 = point + spoke * 0.64 - side * unit * wake * cos(angle * 3.9) * 0.12 # 凸缘第二道折角。
		var tip: Vector2 = point + spoke # 远端最细。
		var splinter: Vector2 = shoulder + (spoke * 0.38 + side * unit * sin(angle * 5.4) * 0.31) # 裂纹侧枝朝远端静止。
		art.thorn(point, knee, 10.0 * wake + 11.0 * hit, Color(Blood.INK, exit * 0.95), Color(Blood.CRIMSON, exit * 0.78))
		art.thorn(shoulder, tip, 7.8 * wake + 6.3 * hit, Color(Blood.INK, exit * 0.89), Color(Blood.VERMILION, exit * 0.74))
		art.fissure(shoulder, knee, 4.0 + 7.0 * hit, Color(Blood.GOLD, exit * (0.28 + hit * 0.70)))
		art.fissure(knee, tip, 2.4 + 5.0 * hit, Color(Blood.VERMILION, exit * (0.47 + hit * 0.5)))
		art.fissure(shoulder, splinter, 4.0 + hit * 5.0, Color(Blood.CRIMSON, exit * (0.6 + hit * 0.36)))
	if contact_age < 0.0 or contact_age >= 0.66:
		return
	var rush: float = 1.0 - pow(1.0 - clampf(contact_age / 0.58, 0.0, 1.0), 2.8) # 接触的一刻外溢猛烈，远端缓落。
	var retreat: float = 1.0 - smoothstep(0.08, 0.66, contact_age) # 波峰移动期间一直留有血色。
	var wake_rim: Vector2 = scale * (0.26 + rush * 1.40) # 冲击在透视底盘上放大。
	art.ring(point, wake_rim, 0.28, 5.79, unit * 0.32 * retreat, Color(Blood.INK, retreat * 0.76), 34, unit * 0.041)
	art.ring(point, wake_rim * 0.99, 0.13, 5.68, unit * 0.17 * retreat, Color(Blood.VERMILION, retreat * 0.96), 30, unit * 0.026)
	art.ring(point, wake_rim * 1.01, 0.74, 3.89, 5.2 * retreat, Color(Blood.IVORY, retreat * (0.45 + hit * 0.52)), 24, unit * 0.018)
	art.ring(point, wake_rim * 0.77, 3.47, 3.7, 4.3, Color(Blood.GOLD, retreat * 0.68), 20, unit * 0.032)

## [param point] 的原作主枪及两枝原作侧枪随 [param rise] 裁切升起。[param unit]、[param opacity]、[param seed_value] 控制剪影比例和角度。
func _draw_lances(point: Vector2, unit: float, rise: float, opacity: float, seed_value: int) -> void:
	var lean: float = float(seed_value - 1) * 0.09 # 略微交错但不改变真实落点。
	_spear(SANCHO, point + Vector2(-unit * 0.42, 4.0), unit * 1.92, rise, -0.46 + lean, opacity)
	_spear(SANCHO, point + Vector2(unit * 0.44, 5.0), unit * 1.96, rise, 0.44 + lean, opacity)
	_spear(FATHER, point, unit * 2.80, rise, -0.12 + lean, opacity)

## 在 [param point] 的真实接触后 [param time] 抛出固定数量的硬血切面。
## [param unit] 为实际地格尺度，[param seed_value] 使三个落点的破碎走势各异。
func _shatter(art: Blood.Batch, point: Vector2, unit: float, time: float, seed_value: int) -> void:
	if time < 0.0 or time >= 0.72:
		return
	var fade: float = 1.0 - smoothstep(0.06, 0.72, time) # 沉重剪影比亮峰多保留几帧。
	var flash: float = 1.0 - smoothstep(0.018, 0.145, time) # 金白横切与原生击中同帧。
	var reach: float = unit * (0.92 + 0.54 * smoothstep(0.0, 0.1, time)) # 横闪扩开后快速沉入血槽。
	art.thorn(point - Vector2(reach, 0.0), point + Vector2(reach, 0.0), unit * 0.41, Color(Blood.CRIMSON, flash * 0.84), Color(Blood.GOLD, flash))
	art.fissure(point, point + Vector2(-reach, -unit * 0.06), unit * 0.19, Color(Blood.IVORY, flash))
	art.fissure(point, point + Vector2(reach, unit * 0.06), unit * 0.19, Color(Blood.IVORY, flash))
	for chip: int in 24: # 原地一次抛出，不生成节点或按帧累积。
		var angle: float = float(chip) * 2.39996 + float(seed_value) * 0.62 # 打散侧飞切面相位。
		var up: float = absf(sin(angle * 1.62)) # 大、小碎片具有不同升力。
		var velocity := Vector2(cos(angle) * unit * (1.20 + up * 2.1), -unit * (0.90 + 4.4 * up)) # 离地速度随左右角度变化。
		var ground: Vector2 = point + Vector2(cos(angle * 1.76) * unit * 0.53, sin(angle * 2.86) * unit * 0.13) # 初始碎片来自裂纹沿线。
		var mid: Vector2 = ground + velocity * (time + 0.015) + Vector2(0.0, unit * 4.7 * time * time) # 重力使锋面后程向下。
		var tangent: Vector2 = (velocity + Vector2(0.0, unit * 9.4 * time)).normalized().rotated(time * sin(angle * 3.6)) # 棱面会沿抛物线翻转。
		var length: float = unit * (0.09 + up * 0.18) * (1.0 - time * 0.61) # 轻碎屑缩得快，重血晶保留刃形。
		var color: Color = Blood.GOLD if chip % 3 == 0 else Blood.VERMILION # 少量暖金突出边光。
		art.thorn(mid - tangent * length * 0.44, mid + tangent * length, length * 0.64, Color(Blood.INK, fade * 0.94), Color(color, fade))
		if chip % 4 == 0:
			art.fissure(mid, mid + tangent * length * 0.84, length * 0.2, Color(Blood.IVORY, fade * 0.88))

## [param texture] 从 [param base] 的地面裁切逐段显露。[param length] 为满高像素，[param amount] 为露出比例，[param angle]、[param alpha] 为朝向和透明度。
func _spear(texture: Texture2D, base: Vector2, length: float, amount: float, angle: float, alpha: float) -> void:
	var source: Vector2 = texture.get_size() # 使用原作裁切纹理自身宽高比。
	var width: float = length * source.x / source.y # 保持原稿枪身轮廓。
	var visible_length: float = length * amount # 裁切露出长度，不压扁或拉宽贴图。
	var target := Rect2(-width * 0.5, -visible_length, width, visible_length) # 枪根固定在真实占格地面。
	var region := Rect2(0.0, 0.0, source.x, source.y * amount) # 先看到原图枪尖，再逐渐看到后截。
	draw_set_transform(base, angle)
	draw_texture_rect_region(texture, target, region, Color(1.0, 0.90, 0.9, alpha))
	draw_set_transform(Vector2.ZERO)
