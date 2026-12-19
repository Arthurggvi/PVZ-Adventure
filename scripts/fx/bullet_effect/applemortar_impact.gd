## 普通苹果保留原版落地爆散，宝石弹以同一落点同步触发碎晶和接触音。
extends BulletEffect000Base

## 源 PAM 仅在接触时实例化；实际受击完成后独立播放。
const VISUAL: PackedScene = preload("res://scenes/bullet/applemortar_impact_visual.tscn")
## 原版普通地表随机命中事件。
const SOUND: AudioStream = preload("res://assets/adventure/plants/applemortar/audio/impact.tres")
## 只有宝石弹命中时才实例化元素碎晶。
const Burst = preload("res://scripts/fx/bullet_effect/apple_gem_burst.gd")
## 低频冲击叠加中低频敲击，约 0.29 秒内衰减完毕，同帧齐射复用这层声音。
const WEIGHT: AudioStream = preload("res://assets/adventure/plants/applemortar/audio/gem_weight.ogg")
## 厚矿物的高频层，岩石开裂后紧跟较低的晶片碰响。
const CLEAVE: AudioStream = preload("res://assets/adventure/plants/applemortar/audio/gem_cleave.ogg")
## 明亮矿物的高频层，裂口更短，碎晶的余响更高。
const CHIME: AudioStream = preload("res://assets/adventure/plants/applemortar/audio/gem_chime.ogg")
## 每种矿物的裂响与音高。直接按弹种选音，避免音效消耗战斗随机数。
const FRACTURE := {
	&"gold": [CHIME, 0.91], &"jade": [CLEAVE, 1.08], &"agate": [CLEAVE, 0.98],
	&"obsidian": [CLEAVE, 0.89], &"aquamarine": [CHIME, 1.03], &"violet": [CLEAVE, 1.15],
	&"diamond": [CHIME, 1.10], &"opal": [CHIME, 0.97],
}

## [param is_boss_hit] 复用既有命中层级，保留扣血前冻结的真实接触位置。
func activate_bullet_effect(is_boss_hit: bool = false) -> void:
	var bullet := owner as Bullet000NormBase # 旧弹释放前取得同一次原生碰撞落点。
	var point: Vector2 = bullet.impact_presentation_position() if is_instance_valid(bullet) and bullet.has_method(&"impact_presentation_position") else global_position
	var kind: StringName = bullet.gem_kind() if is_instance_valid(bullet) and bullet.has_method(&"gem_kind") else &"" # 脱离前读取弹种。
	var spin := bullet.body.global_rotation if not kind.is_empty() else 0.0 # 沿飞行末帧的果肩方向碎裂。
	var height := bullet.bullet_shadow.global_position.y - point.y if not kind.is_empty() else 0.0 # 脱离前保留当前行的地面高度。
	super(is_boss_hit)
	global_position = point
	global_rotation = 0.0
	if not kind.is_empty():
		bullet.release_gem_trail(self)
		var radius := bullet.attack_source.pitch_at(point, bullet.lane) # 点光和实际溅射使用同一格距。
		var phase := fposmod(point.x * 0.13 + point.y * 0.31, TAU) # 固定错位不改变攻击抽签。
		var burst := Burst.new(kind, radius, bullet.splash_contacts, phase, spin, height) # 记录同一次碰撞的几何信息。
		burst.finished.connect(queue_free, CONNECT_ONE_SHOT)
		add_child(burst)
		show()
		_play_crystal(kind)
		return
	var visual := VISUAL.instantiate() as Node2D # 只创建本次原版爆散。
	add_child(visual)
	show()
	var animation := visual.get_node(^"AnimationPlayer") as AnimationPlayer # 播完及时回收。
	animation.animation_finished.connect(queue_free.unbind(1), CONNECT_ONE_SHOT)
	animation.play(&"impact")
	SoundManager.play_world_sfx(SOUND, self, global_position, -10.0, 1.0, &"applemortar_impact")

## [param kind] 只改变高频裂响。两层共用接触帧，录音内的微小时差保留撞击、开裂、晶片落下的先后。
func _play_crystal(kind: StringName) -> void:
	var cut: Array = FRACTURE[kind] # 同材质齐射按原有空间音效池的规则合并。
	SoundManager.play_world_sfx(WEIGHT, self, global_position, -2.7, 1.0, &"applemortar_thump")
	SoundManager.play_world_sfx(cut[0], self, global_position, -5.4, cut[1], &"applemortar_shatter")
