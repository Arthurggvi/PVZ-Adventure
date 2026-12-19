## 钟楼的四秒擒纵记录。物理世界始终向前，回拨只写回指定角色的状态，不调全局时钟。
extends RefCounted

## 每个设备只保存数值，不持有可复活的旧节点。
const Part := preload("res://scripts/adventure/clock_tower/workforce/timepiece.gd")
## 回拨生命时同时归位织布机的损血档位。
const Machine := preload("res://scripts/adventure/clock_tower/workforce/machine.gd")
## 快门间隔。旧档只保留四秒和两帧余量，死亡簿另存三秒。
const STEP := .05
## 关联同一生命的多个短期实例。不会复活正在退场或阵营转换的单位。
const LINE := &"tower_lineage"
## 初次进入的战斗时刻与出生状态。保留至有足够的四秒记录。
var arrivals := {}
## 死亡时间与死亡格，判定局部半径时不用已经回到过去的脚点。
var deceased := {}
## 从旧到新的短队列。只在领主登场后为植物分配场景快照。
var plates: Array[Dictionary] = []
## 取样和死亡登记均使用战斗秒，暂停时完全静止。
var now := .0
## 下一次采样计划。
var shutter := .0
## 同一植物的原生攻击、生产与引信计时器编号，节点不存在即失效。
var clocks := {}
## 调表师造成的减速到期时刻，与投掷装置共用。快照只写入剩余秒数。
var slowed := {}
## 每株植物的枯竭层数。先恢复三秒前的基速，再由本次灰烬回拨各添一层。
var fatigue: Dictionary[int,int] = {}
## [param actor] 为已回到正确位置的本体，[param path] 由旧位置倒排至此，[param revived] 标明是否从尸簿重建。
signal rewound(actor: Zombie000Base, path: PackedVector2Array, revived: bool)

## [param z] 为新生实例或已经恢复血统的复活实例。
static func lineage(z: Zombie000Base) -> int:
	return int(z.get_meta(LINE,z.get_instance_id()))

## 对 [param z] 单独拍出生照，保证出场不足一个采样周期就死亡也有可用生命。
func arrive(z: Zombie000Base) -> void:
	if z.is_death or z.is_hypno or z.has_meta(LINE):
		return
	arrivals[lineage(z)] = {"time":now,"state":_enemy(z)}

## [param z] 可在同帧释放，[param address] 是死亡瞬间脚下的模块位置。
func departed(z: Zombie000Base, address: Vector2i) -> void:
	if z.is_hypno or z.retiring_from_battle:
		return
	deceased[lineage(z)] = {"time":now,"point":address,"at":z.global_position}

## [param delta] 累计有效战斗秒。[param game] 的敌军权威表与 [param actors] 中的植物独立采样。
## [param angel] 在场时额外保存眼睛的生命和当前存活植物，幕次不会被生命回升改写。
func advance(delta: float, game: MainGameManager, actors: Dictionary[int,bool], angel: ZB000Base) -> void:
	now += delta
	if now<shutter:
		return
	shutter = (floorf(now/STEP)+1.)*STEP
	while not plates.is_empty() and now-float(plates[0].time)>4.+STEP*2.:
		plates.pop_front()
	for id: int in deceased.keys(): # 未触发的复活资格严格限时。
		if now-float(deceased[id].time)>3.+STEP:
			deceased.erase(id)
	for id: int in arrivals.keys(): # 老实例以后只需环形记录。
		if now-float(arrivals[id].time)>4.+STEP*2.:
			arrivals.erase(id)
	var enemies := {} # 以血统去重，同一单位的死亡动画不会再被拍入。
	for z: Zombie000Base in game.zombie_manager.all_zombies_1d: # 原生场上敌军，不包括 Boss。
		if living(z) and not z.is_hypno and not z.retiring_from_battle:
			enemies[lineage(z)] = _enemy(z)
	var flora := {} # 植物不重建，实例编号始终唯一。
	var hp := 0 # 无首领的照片不参与首领回拨。
	if living(angel):
		hp = angel.hp_component.curr_hp
		for id: int in actors: # 同格伴生、地刺和外壳按独立生命处理。
			var plant := instance_from_id(id) as Plant000Base # 植物名单不持有节点。
			if living(plant):
				flora[id] = _plant(plant,id)
		for id: int in clocks.keys(): # 死亡或离场即放弃计时器索引。
			if not flora.has(id):
				clocks.erase(id)
	plates.append({"time":now,"enemies":enemies,"plants":flora,"boss":hp})

## [param body] 仍能参与本次镜头，排除死亡动作与即将删去的节点。
static func living(body: Character000Base) -> bool:
	return is_instance_valid(body) and body.is_inside_tree() and body.is_node_ready() and not body.is_death and not body.is_queued_for_deletion()

## [param z] 的数值记录包含血量、护甲阶段、限时冻结和机芯位置。
func _enemy(z: Zombie000Base) -> Dictionary:
	var hp := z.hp_component as HpComponentZombie # 不把临时钟楼免伤烘焙进复生值。
	var stages := z.hp_stage_change_component # 脱落的护具在回拨后可重新出现。
	var part := z.get_node_or_null(^"Timepiece") as Part # 普通敌军没有附加机芯。
	var timers := {} # 仅保存控制剩余时间，不复制触发回调。
	for k: int in z.all_timer: # 空计时器对应从未受到该状态。
		var clock: Timer = z.all_timer[k] # 状态使用战斗秒。
		if is_instance_valid(clock) and clock.time_left>.0:
			timers[k] = clock.time_left
	return {"species":z.zombie_type,"lane":z.lane,"at":z.global_position,"tier":z.adventure_tier_id,
		"health":Vector4i(hp.curr_hp,hp.curr_hp_armor1,hp.curr_hp_armor2,hp.bonus_armor),
		"stages":Vector3i(stages.curr_hp_stage,stages.curr_hp_armor1_stage,stages.curr_hp_armor2_stage),
		"walk":z.influence_speed_factors.get(Character000Base.E_Influence_Speed_Factor.InitRandomSpeed,1.),
		"timers":timers,"cold":z.ice_followup_duration(),"iron":z.iron_type,
		"veil":hp.copy_persistent_health_effects(),"part":part.remember() if part!=null else PackedFloat32Array(),
		"maker":z.get_meta(&"tower_maker",0)}

## 只记 [param p] 已有的原生动作计时器，[param id] 为这株植物的实例编号。
func _plant(p: Plant000Base, id: int) -> Dictionary:
	if not clocks.has(id):
		var list := PackedInt64Array() # 只在首次见到该植物时遍历场景树。
		for node: Node in p.find_children("*","Timer",true,false): # 身体上附着的计时器不引用其他角色。
			if node is SpeedTimer:
				list.append(node.get_instance_id())
		clocks[id] = list
	var timers := {} # 记录本征剩余时间以便恢复后继续接受此刻的时区。
	for key: int in clocks[id]: # 动作组件在植物替换或成熟时可能已销毁。
		var timer := instance_from_id(key) as SpeedTimer # 普通计时器不属于动作时钟。
		if is_instance_valid(timer):
			timers[key] = Vector3(timer.get_base_time_left() if not timer.is_stopped() else .0,timer.base_wait_time,float(timer.manual_paused))
	var hp := p.hp_component as HpComponentPlant # 永久唤醒、特殊植物成长由原生读档处理。
	var cold := Vector2.ZERO # 冰冻和减速的剩余战斗秒。
	for k: int in [Character000Base.E_TimerType.IceDecelerate,Character000Base.E_TimerType.IceFreeze]: # 这两个枚举恰为零和一。
		var t: Timer = p.all_timer[k] # 未受控时节点可以为空。
		if is_instance_valid(t):
			cold[k] = t.time_left
	return {"state":p.gat_save_game_data_plant(),"bonus":hp.bonus_armor,"veil":hp.copy_persistent_health_effects(),
		"timers":timers,"cold":cold,"follow":p.ice_followup_duration(),"shell":hp.ice_shell_hp,
		"delay":maxf(.0,float(slowed.get(id,.0))-now),"fatigue":fatigue.get(id,0)}

## 找到距 [param seconds] 秒前最近的一帧。需要 [param boss] 时不越过首领首次登场。
func _plate(seconds: float, boss: bool) -> Dictionary:
	var oldest := {} # 到塔时间比要求短时使用最早可见帧。
	for i: int in range(plates.size()-1,-1,-1): # 逆序，允许半个采样间隔内向最近快门取整。
		var shot := plates[i] # 快照从不写回。
		if boss and int(shot.boss)==0:
			break
		oldest = shot
		if float(shot.time)<=now-seconds+STEP*.5:
			break
	return oldest

## [param id] 的出生晚于 [param plate] 时回到出生状态。复活过一次的血统也只选取一张照片。
func _find(id: int, plate: Dictionary) -> Dictionary:
	if not plate.is_empty() and plate.enemies.has(id):
		return plate.enemies[id]
	if arrivals.has(id):
		return arrivals[id].state
	for shot: Dictionary in plates: # 复生后又死亡的罕见空档，选最近的后继状态。
		if float(shot.time)>=float(plate.get("time",.0)) and shot.enemies.has(id):
			return shot.enemies[id]
	return {}

## [param game] 的局部回拨以 [param center] 为中心，使用 [param locate] 判定活体当下的格点。
## [param source] 已经停走的怀表保留破碎结果，生命仍能恢复。
func local(game: MainGameManager, center: Vector2i, locate: Callable, source: Zombie000Base) -> void:
	var plate := _plate(4.,false) # 活体只恢复生命，不能重新上紧发条。
	for z: Zombie000Base in game.zombie_manager.all_zombies_1d.duplicate(): # 破甲回调可能改变列表。
		if not living(z) or z.is_hypno or not nearby(center,locate.call(z)):
			continue
		var state := _find(lineage(z),plate) # 只选择同一血统。
		if not state.is_empty():
			_body(z,state)
			rewound.emit(z,PackedVector2Array([z.global_position]),false)
	_revive(game,_plate(3.,false),center,lineage(source))

## 为 [param game] 倒拨三秒，首领 [param angel] 的幕次不倒退。
## [param actors] 中当时没有出生的植株死亡，已经死亡的植株永不复生。
func worldwide(game: MainGameManager, angel: ZB000Base, actors: Dictionary[int,bool]) -> void:
	var plate := _plate(3.,true) # 首领入场前的状态不纳入回拨。
	if plate.is_empty() or not living(angel):
		return
	angel.hp_component.curr_hp = int(plate.boss)
	angel.hp_component.signal_hp_loss.emit(int(plate.boss),false)
	for z: Zombie000Base in game.zombie_manager.all_zombies_1d.duplicate(): # 活体移动回原来的轨道。
		if not living(z) or z.is_hypno:
			continue
		var past := _find(lineage(z),plate) # 仍在原位置出场的新敌军不凭空消失。
		if not past.is_empty():
			_restore(z,past,game,false)
	_revive(game,plate,Vector2i.ZERO,0)
	for id: int in actors.keys(): # 补种后又铲除的植株不会被新建。
		var p := instance_from_id(id) as Plant000Base # 身份与单元格位置解耦。
		if not living(p):
			continue
		if not plate.plants.has(id):
			p.hp_component.Hp_loss_death(false)
		else:
			_restore_plant(p,plate.plants[id])
	game.plant_target_query.invalidate()

## 同一三乘三闭区间由 [param a] 与 [param b] 相对坐标决定。
static func nearby(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x-b.x)<=1 and absi(a.y-b.y)<=1

## 在 [param game] 复生 [param shot] 的死亡者。[param exclude] 非零时只允许死亡于 [param center] 附近的同伴。
func _revive(game: MainGameManager, shot: Dictionary, center: Vector2i, exclude: int) -> void:
	var present := {} # 同一拍有多只怀表破裂也只允许同一血统一次入场。
	for z: Zombie000Base in game.zombie_manager.all_zombies_1d: # 即将处于死亡态的旧对象不算活体。
		if living(z):
			present[lineage(z)] = true
	for id: int in deceased.keys(): # 复生成功时当场划去死亡记录。
		var death: Dictionary = deceased[id] # 死者不需要保留任何节点。
		if now-float(death.time)>3. or present.has(id) or id==exclude:
			continue
		if exclude!=0 and not nearby(center,death.point):
			continue
		var state := _find(id,shot) # 新生后迅速战死的单位恢复出生状态。
		if state.is_empty() or state.health.x<=0:
			continue
		var revived := game.zombie_manager.create_skill_zombie(state.species,state.lane,state.at.x,state.tier,null,
				_tag.bind(id),{Zombie000Base.E_ZInitAttr.AllowsLootDrops:false}) # 不推进自然波次，不二次掉落。
		if living(revived):
			deceased.erase(id)
			_restore(revived,state,game,true)
			rewound.emit(revived,_trace(revived,death.at),true)

## [param z] 在入树前继承 [param id]，不让登记监听器把复生当作首次出生。
func _tag(z: Zombie000Base, id: int) -> void:
	z.set_meta(LINE,id)

## [param z] 同步恢复 [param state] 的本体、两种防具、额外护盾和各自的受损外观。
func _body(z: Zombie000Base, state: Dictionary) -> void:
	var hp := z.hp_component as HpComponentZombie # 先建立物理生命，再恢复挂件。
	var pool: Vector4i = state.health # 同一个生命组件的四个区段。
	hp.curr_hp = clampi(pool.x,1,hp.max_hp)
	if z is Machine and z.zombie_type==Machine.LOOM:
		z.sync_stall_threshold()
	if hp.curr_hp_armor1!=pool.y:
		hp.curr_hp_armor1 = pool.y
		hp.armor_1_control.visible = pool.y>0
	if hp.curr_hp_armor2!=pool.z:
		hp.curr_hp_armor2 = pool.z
		hp.armor_2_control.visible = pool.z>0
	hp.bonus_armor = pool.w
	hp.bonus_armor_changed.emit(pool.w)
	hp.restore_persistent_health_effects(state.veil)
	z.iron_type = state.iron
	z.hp_stage_change_component.restore_body_stages(state.stages)
	var part := z.get_node_or_null(^"Timepiece") as Part # 防具增益与护具完整性同拍改变。
	if part!=null:
		part.synchronize()

## [param z] 从 [param past] 取回轨道、脚点和限时状态，[param game] 负责行挂接。
## [param new_life] 由死亡簿单独负责轨迹。活体回拨不重置自己的设备倒计时。
func _restore(z: Zombie000Base, past: Dictionary, game: MainGameManager, new_life: bool) -> void:
	var origin := z.global_position # 回拨前脚点用于残影。
	z.move_component.cancel_forced_displacement()
	if z.lane!=int(past.lane):
		z.lane = past.lane
		z.signal_lane_update.emit()
		z._reparent_with_action_timers(game.zombie_manager.all_zombie_rows[z.lane])
	z.global_position = past.at
	z.move_component.update_previous_ground_global_x()
	_body(z,past)
	z.clear_timed_controls()
	z.restore_timed_controls(past.timers, past.cold)
	if new_life:
		z.update_speed_factor(past.walk,Character000Base.E_Influence_Speed_Factor.InitRandomSpeed)
		var part := z.get_node_or_null(^"Timepiece") as Part # 掉落后依旧在场的独立座钟不能复制。
		if part!=null:
			part.recall(past.part)
			if past.maker!=0:
				z.set_meta(&"tower_maker",past.maker)
	else:
		rewound.emit(z,_trace(z,origin),false)

## [param z] 已完成回拨，从 [param origin] 向过去取样三秒。存活不满三秒时只沿本次生命的实际足迹。
func _trace(z: Zombie000Base,origin: Vector2) -> PackedVector2Array:
	var path := PackedVector2Array([origin]) # 最近的一端可能是遗体消失的地方。
	if origin.distance_squared_to(z.global_position)<64.:
		return path
	var id := lineage(z) # 复生后实例编号已经变化。
	for i: int in range(plates.size()-1,-1,-1): # 只走过已有的轨迹，不添加额外投影快照。
		var entry := plates[i] # 活体、落钟和复生体共用同一组采样时刻。
		if float(entry.time)<=now-3.:
			break
		if entry.enemies.has(id):
			path.append(entry.enemies[id].at)
	path.append(z.global_position)
	return path

## [param p] 从 [param past] 恢复降速、睡眠、特殊成长、额外生命和各动作剩余本征秒。
func _restore_plant(p: Plant000Base, past: Dictionary) -> void:
	var hp := p.hp_component as HpComponentPlant # 已死亡的植物没有重建路径。
	var identity := p.get_instance_id() # 恢复原始层数，白影在紧接着的回拨加层中统一重绘。
	fatigue[identity] = past.fatigue
	if past.delay>.0 or slowed.has(identity):
		slowed[identity] = now+float(past.delay)
	p.load_game_data_plant(past.state)
	hp.restore_persistent_health_effects(past.veil)
	hp.bonus_armor = int(past.bonus)
	hp.bonus_armor_changed.emit(hp.bonus_armor)
	p.clear_cold()
	if past.shell>0:
		p.apply_hunter_ice_shell(past.shell, past.cold.y, true)
	else:
		p.restore_cold_clocks(past.cold.x, past.cold.y, past.follow)
	for id: int in past.timers: # 已销毁的临时组件不会被重新挂接。
		var clock := instance_from_id(id) as SpeedTimer # 只调当前植物原来就有的动作计时器。
		if not is_instance_valid(clock) or not p.is_ancestor_of(clock):
			continue
		var state: Vector3 = past.timers[id] # 本征剩余秒、周期和手动暂停标志。
		if state.x>.0:
			clock.manual_paused = state.z>.5
			clock.start_scaled(state.x)
			clock.base_wait_time = state.y
		elif not clock.is_stopped():
			clock.stop()
