## 只管理本场演员的表现通道。普通裁片共用有方向的底部光，特殊材质保持原样。
extends Node
const ACTOR_SHADER := preload("res://shaders/adventure/wonderland/john_furnace_actor.gdshader") # 双共享材质。
const MAX_ACTORS := 420 # 极端拥挤时保留上限。
const SCAN_INTERVAL := 0.22 # 扫描植物占位的游戏秒数。
var _game: MainGameManager # 唯一真实战场。
var _materials: Array[ShaderMaterial] = [] # 有机和金属各一份。
var _actors: Dictionary = {} # id -> 仅保存登记信息。
var _pending := SCAN_INTERVAL # 首帧刷新。
var _step := 0.0 # 30 Hz 颜色采样时间。
var _effects: Node # 接收真实爆炸和下砸。
var _death: Node # 只接收确认死亡。
var _last_bombs: Dictionary = {} # 防止爆炸信号重复。
var _enabled := true # 特效随局创建和释放。
var installed_count := 0 # 验收统计。
## 默认空；显式剖析才记录扫描与30Hz共享颜色提交。
var _profile: Node
## [param game] 本场，[param disk] 既有盘面纹理；不创建纹理副本。
func configure(game: MainGameManager, disk: Texture2D, effects: Node, death: Node, low: bool) -> void:
	_game = game; _effects = effects; _death = death
	for i in range(2): # 有机 / 铁器。
		var mat := ShaderMaterial.new() # 全场共享。
		mat.shader = ACTOR_SHADER
		mat.set_shader_parameter("disk",disk)
		mat.set_shader_parameter("metal",float(i))
		mat.set_shader_parameter("bend",0.0 if i==1 else (0.45 if low else 1.0))
		_materials.append(mat)
	_game.zombie_manager.signal_zombie_created.connect(_register_zombie)
	for cell: PlantCell in _game.board.cells(): # 及时接住原生引信，扫描仅作恢复和复生兜底。
		cell.signal_plant_create.connect(_on_plant_create)
func _on_plant_create(cell: PlantCell, _species: int) -> void:
	for plant: Plant000Base in cell.living_plants(true):
		if not plant.is_show and not plant.is_being_relocated:
			_register(plant)
## [param zombie] 来自真实出战登记。
func _register_zombie(zombie: Zombie000Base) -> void:
	_register(zombie)
## [param actor] 仅在登记时扫描原始绘制树，不复制任何图集。
func _register(actor: Character000Base) -> void:
	if not is_instance_valid(actor) or actor.is_death or not is_instance_valid(actor.body):
		return
	var id := actor.get_instance_id() # 稳定实例身份。
	if _actors.has(id) or _actors.size() >= MAX_ACTORS:
		return
	var parts := PackedInt64Array() # 只存裁片身份；护甲脱落后不能给强类型变量赋已释放实例。
	for child in actor.body.find_children("*","Sprite2D",true,false): # 登记一次。
		var sprite := child as Sprite2D # 当前骨骼裁片。
		if sprite.texture == null or sprite.region_enabled or sprite.hframes != 1 or sprite.vframes != 1:
			continue
		if sprite.material != null or sprite.use_parent_material or actor.body.material != null:
			continue
		parts.append(sprite.get_instance_id())
	_actors[id] = {"parts":parts,"plant":actor is Plant000Base,"metal":false,"last":Vector2.INF,"wheel":0.0}
	var callback := _on_death.bind(id) # 同一演员重置后不重复订阅。
	if not actor.signal_character_death.is_connected(callback):
		actor.signal_character_death.connect(callback,CONNECT_ONE_SHOT)
	if actor is Zombie000Base:
		var zombie := actor as Zombie000Base # 实际巨人攻击结算信号。
		if zombie.attack_component is AttackComponentZombieGargantuar:
			var smash := _on_smash.bind(id)
			if not zombie.attack_component.signal_smash_completed.is_connected(smash):
				zombie.attack_component.signal_smash_completed.connect(smash)
		if not zombie.signal_zombie_death_residue.is_connected(_death.capture_residue):
			zombie.signal_zombie_death_residue.connect(_death.capture_residue)
	if actor is Plant000Base:
		var bomb := actor.get_node_or_null("BombComponent") as BombComponentBase # 已有引信。
		if bomb != null:
			var fire := _on_bomb.bind(id,bomb.get_instance_id()) # 仅值引用，不使组件自持。
			if not bomb.signal_bomb_once.is_connected(fire):
				bomb.signal_bomb_once.connect(fire)
	_refresh_parts(actor,_actors[id])
## [param actor] 的铁器可能脱落；只接管当前仍无专属材质的普通裁片。
func _refresh_parts(actor: Character000Base, rec: Dictionary) -> void:
	var armored: bool = actor is Zombie000Base and (actor as Zombie000Base).iron_type != Zombie000Base.IronType.Null # 当前铁器存在。
	var armor_sprite: Sprite2D # 同一次材质分类只读取一次当前防具节点。
	if armored and is_instance_valid((actor as Zombie000Base).iron_node):
		var armor_node := (actor as Zombie000Base).iron_node as IronNodeArmor
		if is_instance_valid(armor_node):
			armor_sprite = armor_node.body_armor_sprite
	for identity: int in rec.parts: # 隐藏候选裁片也登记，装备切换不分配。
		var sprite := instance_from_id(identity) as Sprite2D # 脱落或替换的旧裁片安全返回null。
		if not is_instance_valid(sprite):
			continue
		var owned := sprite.material in _materials # 只还原自身材质。
		if not actor.body.show_status_tints or actor.body.material != null or sprite.use_parent_material:
			if owned:
				sprite.material = null
			continue
		if sprite.material != null and not owned:
			continue
		var iron: bool = false # 非装甲角色无需为每个裁片构造名字字符串。
		if armored:
			if sprite == armor_sprite:
				iron = true
			else:
				var name_lower := String(sprite.name).to_lower() # 原生铁器命名规则不变。
				iron = name_lower.contains("bucket") or name_lower.contains("door") or name_lower.contains("helmet") or name_lower.contains("football") or name_lower.contains("armor")
		var wanted: ShaderMaterial = _materials[1 if iron else 0] # 两份材质共享。
		if sprite.material != wanted:
			sprite.material = wanted
			installed_count += 1
## 统一时钟采样；[param density] 与原 V10 粒子池共用峰值。
func advance(delta: float, clock: float, age: float, flash: float, after: float, failure: float, density: float) -> void:
	if not _enabled or _game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		return
	_pending += delta
	var lease: Node = _game.get_node_or_null("FurnaceCinematicPause")
	var frozen: bool = is_instance_valid(lease) and lease.is_active()
	# Registration and death signals remain immediate. Only redundant material classification slows.
	if _pending >= (.65 if frozen else SCAN_INTERVAL):
		var scan_started: int = Time.get_ticks_usec() if _profile != null else 0 # 含登记兜底、分类刷新与退场清理。
		_pending = 0.0
		for cell in _game.board.cells(): # 权威棋盘去重。
			for plant in cell.living_plants(true):
				if not plant.is_show and not plant.is_being_relocated:
					_register(plant)
		for zombie in _game.zombie_manager.all_zombies_1d: # 初始存量与复生。
			_register(zombie)
		for id in _actors.keys():
			var actor := instance_from_id(id) as Character000Base # 不持有跨场实体。
			if not is_instance_valid(actor) or actor.is_death or not actor.is_inside_tree():
				_release(id)
			else:
				_refresh_parts(actor,_actors[id])
		if _profile != null: _profile.call("record", &"actor_scan", Time.get_ticks_usec() - scan_started, 2, 3)
	_step += delta
	if _step < 1.0/30.0:
		return
	var color_started: int = Time.get_ticks_usec() if _profile != null else 0 # 共享材质和演员环境色整批成本。
	var sample := _step # 实际积分秒数。
	_step = 0.0
	for mat in _materials:
		mat.set_shader_parameter("clock",clock); mat.set_shader_parameter("event_age",age); mat.set_shader_parameter("flash",flash)
		mat.set_shader_parameter("failure",failure); mat.set_shader_parameter("density",density)
	for id in _actors.keys():
		var actor := instance_from_id(id) as Character000Base # 本次采样。
		if not is_instance_valid(actor) or actor.is_death or not is_instance_valid(actor.body):
			continue
		var rec: Dictionary = _actors[id] # 位置及轮迹采样。
		var uv := (actor.global_position+Vector2(200,0))/Vector2(1500,750) # 与背景 UV 一致。
		var axis := (uv-Vector2(.58,.43)).dot(Vector2(.454,.891)) # 真实掠射轴。
		var pulse := exp(-0.5*pow((axis-age*.62)/.20,2.0))*exp(-0.5*pow((age+.21)/.54,2.0))
		var warmth := .075+.07*sin(clock*1.4+uv.x*8.0-uv.y*3.4)+pulse*(.30+flash*.30)
		var ambient := .96-.26*failure-.10*after # 留出暖光余量，不把植株整体漂白。
		actor.body.set_environment_color(Color(ambient+warmth,ambient+warmth*.37,ambient-warmth*.24))
		if actor is Zombie013Zamboni:
			var pos := actor.global_position # 真实滚动位置。
			rec.wheel += sample
			if not rec.last.is_finite():
				rec.last = pos
			elif pos.distance_to(rec.last)>2.0 and rec.wheel>.20:
				_effects.emit_contact(pos+Vector2(-16,-3),2)
				rec.wheel = 0.0
				rec.last = pos
	if _profile != null: _profile.call("record", &"actor_color", Time.get_ticks_usec() - color_started, 4, 4)
## [param id] 原生引信已真正触发，不处理仅发出但未爆炸的调用。
func _on_bomb(id: int, bomb_id: int) -> void:
	var bomb := instance_from_id(bomb_id) as BombComponentBase # 不保存自引用。
	if not is_instance_valid(bomb) or not bomb.is_bomb or _last_bombs.has(id):
		return
	var actor := instance_from_id(id) as Character000Base # 实际爆心。
	if is_instance_valid(actor):
		_last_bombs[id] = true
		_effects.emit_contact(actor.global_position,1 if bomb is BombComponentIce else 0)
## 巨人真实下砸完成的接触点。
func _on_smash(target: Character000Base, id: int) -> void:
	var source := instance_from_id(id) as Zombie000Base # 砸击者。
	if is_instance_valid(source) and not source.is_death:
		_effects.emit_contact(target.global_position if is_instance_valid(target) else source.global_position+Vector2(-38,0),0)
## [param id] 原生死亡已发生；动画接续由独立代理负责。
func _on_death(id: int) -> void:
	var actor := instance_from_id(id) as Character000Base # 仅实际死亡对象。
	if is_instance_valid(actor) and actor is Zombie000Base and not actor.retiring_from_battle:
		_death.schedule(actor)
	elif is_instance_valid(actor) and actor is Plant000Base and not actor.has_node("BombComponent"):
		_effects.emit_contact(actor.global_position,3)
	# 原生亡语引信在死亡信号之后才派发；本帧末释放记录。
	_release.call_deferred(id)
## 还原自身通道，不覆盖其它状态或新接管的材质。
func _release(id: int) -> void:
	var rec: Dictionary = _actors.get(id,{}) # 单条记录。
	if rec.is_empty():
		return
	var actor := instance_from_id(id) as Character000Base # 可能已经释放。
	if is_instance_valid(actor):
		var callback := _on_death.bind(id) # 阶段切换仍活着的对象必须取消连接。
		if actor.signal_character_death.is_connected(callback):
			actor.signal_character_death.disconnect(callback)
		var bomb := actor.get_node_or_null("BombComponent") as BombComponentBase # 仅本演员的引信。
		if is_instance_valid(bomb):
			var fire := _on_bomb.bind(id,bomb.get_instance_id())
			if bomb.signal_bomb_once.is_connected(fire):
				bomb.signal_bomb_once.disconnect(fire)
		if is_instance_valid(actor.body):
			actor.body.set_environment_color(Color.WHITE)
	for identity: int in rec.parts: # 只恢复仍存活且仍使用本场共享材质的裁片。
		var sprite := instance_from_id(identity) as Sprite2D # 角色自身可先销毁部分骨骼。
		if is_instance_valid(sprite) and sprite.material in _materials:
			sprite.material = null
	_actors.erase(id); _last_bombs.erase(id)
func reset() -> void:
	for id in _actors.keys(): # 本次战场阶段变化。
		_release(id)
	_pending = SCAN_INTERVAL; _step = 0.0
func _exit_tree() -> void:
	_enabled = false
	reset()
func set_john_visual(light:Vector4,wake:Vector2,shock:Vector4)->void:
	for mat in _materials: # 不创建每演员独立材质。
		mat.set_shader_parameter("john_light",light);mat.set_shader_parameter("john_wake",wake);mat.set_shader_parameter("john_shock",shock)
