## 裂荚原生发射时序：独立于动画回调，每个获准弹口只消费其实际待发弹数。
extends Node

## 原素材两个头部的首次离手时刻均约为 1/6 基础秒。
const RELEASE_DELAY: float = 1.0 / 6.0
## 追加豌豆之间的基础秒数；纯后向十发仍在下一轮之前离手。
const SHOT_GAP: float = 0.10
## 转职追加弹的独立伤害权重；每个原生获准弹仍为完整伤害。
const EXTRA_DAMAGE_MULTIPLIER: float = 0.7
## 每颗增弹带动对应头部的短促后坐；只影响世界像素，不改变碰撞。
const RECOIL_PIXELS: float = 2.4
## 后坐回位的基础秒数。
const RECOIL_SECONDS: float = 0.085
## 既有前后头部原素材图层；仅调整未被动画驱动的纹理偏移。
const HEAD_LAYERS := [
	["Anim_face","Idle_mouth","Idle_shoot_blink","Anim_blink"],
	["SplitPea_head","SplitPea_mouth","Idle_SplitPea_shoot_blink","Anim_SplitPea_blink","SplitPea_eyebrows"]
]
## 提供行动门禁、速度及真正的原生发射入口。
var _attack: AttackComponentBulletBase
## 单颗发射函数接收弹口编号及本颗独立伤害权重。
var _fire: Callable
## 已选技能的每轮前后额外发数；普通植株为零。
var _extra: Vector2i = Vector2i.ZERO
## 两头各自的待发记录：Vector2.x 为绝对基础秒数，y 为该颗伤害权重。
var _pending: Array[Array] = [[], []]
## 有待发子弹时累计的基础秒数；队列耗尽后归零。
var _clock: float = 0.0
## 两头剩余后坐强度。
var _recoil: Vector2 = Vector2.ZERO
## 前后原生图层分组，只有转职植株使用增强后坐。
var _head_sprites: Array[Array] = [[], []]
## 原图层偏移，取消时还原。
var _rest_offsets: Dictionary[Sprite2D, Vector2] = {}


## [param events] 是冻结转职，普通裂荚传空数组；[param fire] 复用原生发射。
func configure(attack: AttackComponentBulletBase, events: Array[Dictionary], fire: Callable) -> void:
	_attack = attack
	_fire = fire
	for event: Dictionary in events: # 仅解析本物种增弹事件。
		if event.get("kind") == "split_pea_volley":
			_extra += Vector2i(int(event.get("front", 0)), int(event.get("rear", 0)))


## 无发射任务不逐帧运行；未转职不安装附加表现。
func _ready() -> void:
	set_process(false)
	if _extra == Vector2i.ZERO:
		return
	var stem: Node = _attack.owner.get_node_or_null(^"Body/BodyCorrect/Anim_idle/stem_correct") # 原素材骨架。
	if stem == null:
		return
	for channel: int in range(2): # 两头的反冲互不影响。
		for path: String in HEAD_LAYERS[channel]: # 本头原图层名。
			var sprite := stem.get_node_or_null(NodePath(path)) as Sprite2D # 可缺失图层。
			if sprite != null:
				_head_sprites[channel].append(sprite)
				_rest_offsets[sprite] = sprite.offset


## [param channel] 本次独立索敌成功的头；[param rear_only] 为后头第二次索敌。
## 先冻结本次获准数量，再按逻辑时间逐颗释放；重复/遗漏动画回调不影响数量。
func arm(channel: int, rear_only: bool) -> void:
	var count: int = 1 + _extra.x # 前头每轮只检查一次。
	if channel == 1:
		var first_extra: int = ceili(float(_extra.y) / 2.0) # 奇数增量优先给首批。
		count = 1 + (_extra.y - first_extra if rear_only else first_extra)
	var first_due: float = _clock + RELEASE_DELAY # 首发尽量贴合原生动画离手刻点。
	if not _pending[channel].is_empty():
		# 后头两次索敌各自授权；已有连发尚未结束时顺延新增弹，避免挤成同一颗。
		first_due = maxf(first_due, (_pending[channel].back() as Vector2).x + SHOT_GAP)
	for index: int in range(count): # 每颗独立离手，不用动画触发器累加。
		var weight: float = 1.0 if index == 0 else EXTRA_DAMAGE_MULTIPLIER # 每批第一颗是原生弹。
		_pending[channel].append(Vector2(first_due + float(index) * SHOT_GAP, weight))
	set_process(true)


## 仅存活且允许行动的植株拥有有效发射事务。
func _can_fire() -> bool:
	return is_instance_valid(_attack) and _attack.is_inside_tree() and _attack.is_enabling \
		and is_instance_valid(_attack.owner) and not _attack.owner.is_death \
		and not _attack.owner.is_queued_for_deletion() and _fire.is_valid()


## [param delta] 为游戏秒数；冻结、暂停及零速保留进度，低帧率补齐已到期的有限弹数。
func _process(delta: float) -> void:
	if is_instance_valid(_attack) and is_instance_valid(_attack.owner) and not _attack.owner.is_death and not _attack.owner.phase_allows_attack():
		return # 原生双头未离手额度保持，不在胶片生产新弹。
	if not _can_fire():
		cancel()
		return
	if _attack.owner.is_cold_frozen() or _attack.bullet_attack_cd_timer.paused:
		return
	var elapsed: float = delta * _attack.bullet_attack_cd_timer.speed_scale # 与攻击时钟共用倍率。
	_clock += elapsed
	for channel: int in range(2): # 各头只消费自己获准的弹药。
		_recoil[channel] = maxf(0.0, _recoil[channel] - elapsed / RECOIL_SECONDS)
		while not _pending[channel].is_empty() and (_pending[channel][0] as Vector2).x <= _clock:
			var shot: Vector2 = _pending[channel].pop_front() # 到期时读取冻结的单颗权重。
			_fire.call(channel, shot.y)
			if not _can_fire():
				cancel()
				return
			if not _head_sprites[channel].is_empty():
				_recoil[channel] = 1.0
		_apply_recoil(channel)
	if _pending[0].is_empty() and _pending[1].is_empty() and _recoil == Vector2.ZERO:
		_clock = 0.0
		set_process(false)


## [param channel] 的反冲只改变原始头部纹理偏移，不移动弹口或受击框。
func _apply_recoil(channel: int) -> void:
	for sprite: Sprite2D in _head_sprites[channel]: # 不创建逐弹特效节点。
		if not is_instance_valid(sprite):
			continue
		var direction: float = -1.0 if channel == 0 else 1.0 # 与射击方向相反。
		var motion := Vector2(direction * RECOIL_PIXELS * _recoil[channel] * _recoil[channel], 0.0) # 缓出回位。
		if _recoil[channel] == 0.0:
			sprite.offset = _rest_offsets[sprite]
		elif absf(sprite.global_transform.determinant()) > 0.0001:
			sprite.offset = _rest_offsets[sprite] + sprite.global_transform.affine_inverse().basis_xform(motion)


## 死亡、禁用或离树时丢弃待发弹并还原表现。
func cancel() -> void:
	_pending[0].clear()
	_pending[1].clear()
	_clock = 0.0
	_recoil = Vector2.ZERO
	for channel: int in range(2): # 还原两个头。
		_apply_recoil(channel)
	set_process(false)


## 不允许跨局或离树补发。
func _exit_tree() -> void:
	cancel()
