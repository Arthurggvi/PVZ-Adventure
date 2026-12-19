## 原生炉盘与局部技能光适配；自有身体只接收uniform，不替换其姿态shader。
extends RefCounted

const Score = preload("../score.gd")
const NativeLighting = preload("res://scripts/character/zombie_boss/joe/phase_two/lighting.gd")
const BASE_FIELDS := ["clock", "energy", "strain", "light_sources", "light_count",
	"body_feet", "body_world_height", "furnace_disk", "has_furnace",
	"furnace_skill_count", "furnace_skill_sources", "furnace_skill_tints"]
const EM_FIELDS := ["em_active", "em_clock", "em_banks", "em_rows", "em_disk_power",
	"em_alarm", "em_instability", "em_lamps", "storm_fronts", "storm_active"]
var furnace: Node # 真实熔炉导演，负责场景和其它演员受光。
var root: Node2D # game直属接收者根，不能放在死亡角色下面。
var disk: Texture2D # 借用的原炉盘纹理，不复制或新建视口。
var feet: Vector2 # 自有身体真实世界脚点。
var height: float = 270.0 # 与原生Joe一致的世界身高。
var strain: float = 0.0 # 本帧局部应力，由publish_lights提供。
var _native: NativeLighting # 仅终场租用原生紧急照明材质。
var _body: Array[Dictionary] = [] # 自有材质声明的字段及原始uniform值。
var _receivers: Array[Node] = [] # 每组最多八份材质，兼容分段身体与落地残件。
var _zeros4: Array[Vector4] = [] # 固定长度自光槽，保持为零避免重复照明。
var _zeros8: Array[Vector4] = [] # 恢复和清空使用的固定八槽。
var _state: Dictionary = {} # 可只读取用的本帧表面与环境参数。

func bind(game: MainGameManager, body: Node2D, fx_owner: Node2D, continuing: bool) -> void:
	furnace = game.get_node("FurnaceDirector"); root = fx_owner
	disk = furnace.call("john_disk_texture") as Texture2D
	feet = body.global_position
	height = body.global_transform.y.length() * 580.0
	_zeros4.resize(4); _zeros4.fill(Vector4.ZERO)
	_zeros8.resize(8); _zeros8.fill(Vector4.ZERO)
	if not continuing:
		_native = NativeLighting.new()
		_native.bind(game, body)
	sample(0.0, Score.MAIN, continuing)

func configure_body(materials: Array[ShaderMaterial]) -> bool:
	_release_body()
	var unique: Array[ShaderMaterial] = [] # 同一材质不能重复登记两个接收组。
	for material: ShaderMaterial in materials:
		if material == null or material.shader == null or unique.has(material): continue
		var names: Dictionary = {} # 只写着色器确实声明的字段。
		for uniform: Dictionary in material.shader.get_shader_uniform_list():
			names[String(uniform.name)] = true
		for required: String in ["furnace_disk", "has_furnace", "body_feet", "body_world_height", "furnace_skill_count"]:
			if not names.has(required):
				push_error("Joe reconstruction body must include phase_two/joe_light.gdshaderinc: " + required)
				_release_body(); return false
		var saved: Dictionary = {} # 清理时恢复原uniform，不改原姿态字段。
		for key: String in BASE_FIELDS + EM_FIELDS:
			if not names.has(key): continue
			var value: Variant = material.get_shader_parameter(key)
			saved[key] = value.duplicate(true) if value is Array else value
		_body.append({"mat": material, "names": names, "saved": saved})
		unique.append(material)
	if unique.is_empty(): return false
	for start: int in range(0, unique.size(), 8):
		var receiver := Node.new() # 接收者独立于来源身份，允许接住本次彩色主爆。
		receiver.name = "JoeDeathSurfaceReceiver%d" % _receivers.size()
		root.add_child(receiver); _receivers.append(receiver)
		var group: Array[ShaderMaterial] = []
		group.assign(unique.slice(start, mini(start + 8, unique.size())))
		# source_owner_id=0包含本次光；light_count始终零，所以不会叠加两次自光。
		furnace.call("register_skill_light_receiver", receiver, group, 0)
	_push_body()
	return true

func sample(t: float, main_at: float, continuing: bool) -> Dictionary:
	var rows := Vector4.ZERO # 四路紧急灯余电，与正式桥面坐标一致。
	var lamps: Array[Vector4] = [] # 八个灯具的世界位置及功率。
	lamps.resize(8); lamps.fill(Vector4.ZERO)
	var cut: float = smoothstep(main_at + .12, main_at + 2.25, t)
	var pressure:float=smoothstep(3.05,6.30,t)*(1.-smoothstep(6.40,6.56,t))
	if _native != null:
		for row: int in range(4):
			rows[row] = (.18+.45*pressure*(.65+.35*sin(t*7.+row*1.1))) * (1.0 - smoothstep(main_at + .22 + row * .17, main_at + 1.10 + row * .23, t))
		for index: int in range(8):
			var point: Vector2 = _native.points[index] # 原生行高，不重新估计棋盘。
			lamps[index] = Vector4(point.x, point.y, rows[floori(float(index) / 2.0)] * 1.65, 1.0 if index % 2 == 0 else -1.0)
	_state = {"em_active": 0.0 if continuing else 1.0, "em_clock": 41.0 + t,
		"em_banks": Vector4.ONE if continuing else Vector4.ONE * lerpf(.44, .33, cut),
		"em_rows": rows, "em_alarm": 0.0 if continuing else .30 * (1.0 - cut),
		"em_disk_power": 1.0 if continuing else lerpf(.66, .47, cut),
		"em_instability": pressure*.6, "em_lamps": lamps, "storm_fronts": _zeros4, "storm_active": 0.0,
		"furnace_disk": disk, "has_furnace": disk != null, "body_feet": feet,
		"body_world_height": height, "clock": t, "energy": 0.0, "strain": strain,
		"light_count": 0, "light_sources": _zeros4}
	if _native != null:
		for material: ShaderMaterial in _native.materials:
			if is_instance_valid(material):
				for key: String in EM_FIELDS: material.set_shader_parameter(key, _state[key])
	_push_body()
	return _state.duplicate()

func _push_body() -> void:
	for record: Dictionary in _body:
		var material: ShaderMaterial = record.mat # 材质仍由身体节点拥有。
		if not is_instance_valid(material): continue
		for key: String in _state:
			if record.names.has(key): material.set_shader_parameter(key, _state[key])

func _release_body() -> void:
	for receiver: Node in _receivers:
		if not is_instance_valid(receiver): continue
		if is_instance_valid(furnace): furnace.call("unregister_skill_light_receiver", receiver.get_instance_id())
		receiver.queue_free()
	for record: Dictionary in _body:
		var material: ShaderMaterial = record.mat # 先注销池，再归还缓存的原uniform。
		if is_instance_valid(material):
			for key: String in record.saved: material.set_shader_parameter(key, record.saved[key])
	_receivers.clear(); _body.clear()

func restore() -> void:
	_release_body()
	if _native != null: _native.cleanup(); _native = null
	_state.clear(); furnace = null; root = null; disk = null

