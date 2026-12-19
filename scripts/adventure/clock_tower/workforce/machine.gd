## 织布机及其同源的报时座钟。共享原生受击、波次、血池与死亡登记，关闭人形啃食。
extends Zombie001Norm

## 两行机身由同一个受击对象表示。同一发射物只结算一次实际命中。
const LOOM := CharacterRegistry.ZombieType.Z065Loom
## 灰烬命中时替代原爆炸伤害的本体生命损失，单位为点。
const ASH_LOSS := 800
## 每损失这么多最大生命百分点，擒纵机构卡住一次。
const STALL_STEP := 30
## 两种停摆共用的战斗秒数，不随报时加速或普通受击的阻尼变化。
const STALL_SECONDS := 2.
## 下一次触发所需的累计损血百分点，超过 100 表示三档均已触发。
var _next_stall := STALL_STEP
## 最近一次击中的机械阻尼余量，单位战斗秒。
var recoil := .0

## 关停行走者的牙齿。机体速度取巨人四秒步幅 124.1 像素的 1.5 倍。
func _ready() -> void:
	super()
	get_node(^"Body/BodyCorrect").hide()
	get_node(^"Body/NodeDrop").hide()
	shadow_off()
	if is_show:
		if zombie_type==LOOM:
			var exhibit: Script = load("res://scripts/adventure/clock_tower/eternity/case.gd") # 仅在实际查看机体时请求陈列箱。
			add_child(exhibit.new())
		return
	attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	if zombie_type==LOOM:
		(hp_component as HpComponentZombie).received_attack.connect(_brake)
		hp_component.signal_hp_loss.connect(_check_stall)
		_fit()
	else:
		move_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
		move_component.update_only_move_speed(.0)

## 投影阴影和实体安装在塔内。下方的普通人形阴影不得重复绘制。
func shadow_off() -> void:
	var patch := get_node_or_null(^"Shadow") as CanvasItem # 部分预览没有影层。
	if patch!=null:
		patch.hide()

## 上缘从首行跨到第二行，下缘从末行跨到倒数第二行。纵向尺寸取当前行中心距。
func _fit() -> void:
	var rows := Global.main_game.zombie_manager.all_zombie_rows # 原生碰撞使用地面脚点，大小由本场间距决定。
	var other := 1 if lane==0 else lane-1 # 另一只支脚。
	if other<0 or other>=rows.size():
		return
	var dy := rows[other].zombie_create_position.global_position.y-rows[lane].zombie_create_position.global_position.y # 有符号高度差。
	var shell := RectangleShape2D.new() # 同一机体共用检测和实伤形状。
	shell.size = Vector2(142.,absf(dy)+42.)
	for part: String in ["HurtBoxDetection","HurtBoxReal","HurtBoxDetectionOnAttack"]: # 按脚点上方的原生子弹高度居中。
		var node := hurt_box_component.get_node_or_null(NodePath(part+"/CollisionShape2D")) as CollisionShape2D # 预览可缺少辅助框。
		if node!=null:
			node.position = Vector2(-8.,dy*.5-48.)
			node.shape = shell

## [param row] 按攻击通道精确筛选，两个逻辑行共享同一生命与索敌编号。
func covers_attack_lane(row: int) -> bool:
	if get_meta(&"tower_climbing",false):
		return false
	return row==lane or (zombie_type==LOOM and row==(1 if lane==0 else lane-1))

## [param is_cherry_bomb] 标记灰烬爆炸，[param fire_based] 只决定死因。非灰烬或座钟保留 [param attack_value] 和 [param armor_multiplier]。
## 与 [param hit_scope] 共用去重记录，向 [param receipt] 回报实损并返回原生击杀对象。免疫、代伤或重复命中不触发停摆。
func be_bomb(attack_value: int,is_cherry_bomb: bool = false,armor_multiplier: float = 1.,
		hit_scope: CombatHitScope = null,receipt: Variant = null,fire_based: bool = true) -> Zombie000Base:
	if zombie_type!=LOOM or not is_cherry_bomb or attack_value<=0 or is_show:
		return super(attack_value,is_cherry_bomb,armor_multiplier,hit_scope,receipt,fire_based)
	var blast := hit_scope.with_added_tags(CombatHitScope.HitTag.EXPLOSION) if hit_scope!=null else CombatHitScope.new() # 同一爆炸的其他目标仍用原伤害。
	var report: Dictionary = receipt if receipt is Dictionary else {} # 只按本次真实扣血停摆。
	blast.adjust_damage = _ash_damage.bind(blast,blast.adjust_damage)
	var casualty := super(attack_value,true,armor_multiplier,blast,report,fire_based) # 原生护卫分流后才决定是否直扣。
	blast.adjust_damage = Callable() # 解除回调对本次命中分支的引用。
	if HpComponent.hit_recipient(report)==self and int(report.get("body_loss",0))>0:
		_stall(STALL_SECONDS)
	return casualty

## [param target] 是护卫分流后的承伤者。代伤时把 [param primary] 和 [param extra] 交回 [param original]。
## 只有本机在独立的 [param blast] 内固定扣除本体生命，保留免疫、存活下限和原生死亡登记。
func _ash_damage(primary: int,extra: int,target: Character000Base,blast: CombatHitScope,original: Callable) -> Vector2i:
	if target!=self:
		return original.call(primary,extra,target) if original.is_valid() else Vector2i(primary,extra)
	blast.direct_health_loss = true
	return Vector2i(ASH_LOSS,0)

## 回拨或复生后的血量只重定位下一档，不重演过去的受击。
func sync_stall_threshold() -> void:
	var lost := hp_component.missing_health_percent() # 只计本体，保留越过阈值后的余量。
	_next_stall = lost-lost%STALL_STEP+STALL_STEP

## [param hp] 是本体结算后的剩余生命，[param _drops] 不影响档位。一击跨越多档时同时消耗，死亡优先。
func _check_stall(hp: int,_drops: bool) -> void:
	if hp<=hp_component.death_hp or hp_component.missing_health_percent()<_next_stall:
		return
	sync_stall_threshold()
	_stall(STALL_SECONDS)

## 内部卡齿不开放外部控制资格。复用原生眩晕时钟和解除流程，[param seconds] 只刷新到较晚的期限。
func _stall(seconds: float) -> void:
	if is_death or is_queued_for_deletion() or seconds<=0.:
		return
	var timer: Timer = all_timer[E_TimerType.Stun] # 暂停、回拨和死亡均能找到同一计时器。
	if timer==null:
		timer = GlobalUtils.create_new_timer_once(self,_end_stun)
		timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
		all_timer[E_TimerType.Stun] = timer
		signal_character_death.connect(_end_stun,CONNECT_ONE_SHOT)
	if timer.time_left>=seconds:
		return
	timer.start(seconds)
	if not is_stunned():
		update_speed_factor(.0,E_Influence_Speed_Factor.Stun)

## [param timers] 中的机体停摆已结算，扣除 [param elapsed] 秒后恢复。座钟沿用原生 [param after_freeze] 等参数。
func restore_timed_controls(timers: Dictionary,after_freeze: float,elapsed: float = 0.) -> void:
	if zombie_type==LOOM:
		_stall(float(timers.get(E_TimerType.Stun,.0))-elapsed)
	else:
		super(timers,after_freeze,elapsed)

## 正常命中 [param raw] 使飞轮立刻落至 20% 步速，重复命中刷新时间，不能相乘锁死。
func _brake(raw: int) -> void:
	if raw>0 and not is_death:
		recoil = 1.
		move_component.update_only_move_speed(.2)

## [param delta] 使用战斗秒。原速、机芯时区和脉冲随后只乘一次。
func _physics_process(delta: float) -> void:
	if recoil>.0 and not is_death and not is_show:
		recoil = maxf(.0,recoil-delta)
		move_component.update_only_move_speed(1.-.8*recoil)

## 固定机座和多行机械都不能搭梯、换行或被强制拉动。
func is_vehicle() -> bool:
	return true

## 外部控制、冻结与行动减速仍然无效，只有机体自身受损可以引起停摆。
func can_receive_control_effects() -> bool:
	return false

## 无生命驾驶者，拒绝阵营翻转。
func can_receive_hypnosis() -> bool:
	return false

## 吹风没有可供抛射的单位。
func accepts_blover_pressure() -> bool:
	return false

## 拒绝整机被一次吞掉，允许大嘴花自行处理未吞食状态。
func be_chomper_eat() -> bool:
	return false

## 使用三维断足和坠落，灰烬伤害仍然走原生血池。
func _preserves_blast_death_animation() -> bool:
	return true
