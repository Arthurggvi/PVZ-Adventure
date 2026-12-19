## 乔的场景受光适配器；只提交世界光源，不分配视口、材质或跨战斗实体。
extends RefCounted
## 当前表现节点的实例身份；零表示未绑定。
var _owner_id: int = 0
## 绑定时所在角色的身份，用于接收原生死亡信号。
var _character_id: int = 0
## 当前熔炉导演的弱引用，不延长场景生命周期。
var _director_ref: WeakRef

## [param host] 为当前战斗内的表现根；场外、图鉴和非熔炉场景保持无操作。
## 重绑先归还上一个 owner 的租约；世界坐标由调用者提供，不在此缩放。
func bind(host: Node2D, materials: Array[ShaderMaterial] = []) -> void:
	release()
	if not is_instance_valid(host):
		return
	var game: Node = Global.main_game # 只使用既有战斗入口，拒绝其它场景的角色。
	if not is_instance_valid(game) or not game.is_ancestor_of(host):
		return
	var director := game.get_node_or_null("FurnaceDirector") # 本场唯一熔炉导演。
	if director == null or not director.has_method("set_skill_lights"):
		return
	_owner_id = host.get_instance_id()
	_director_ref = weakref(director)
	if director.has_method("register_skill_light_receiver"):
		director.call("register_skill_light_receiver", host, materials, _owner_id)
	host.tree_exiting.connect(release, CONNECT_ONE_SHOT)
	var ancestor: Node = host # 表现根可能位于角色内部，向上寻找真实死亡信号。
	while ancestor != null and ancestor != game:
		if ancestor is Character000Base:
			_character_id = ancestor.get_instance_id()
			var character := ancestor as Character000Base # 明确原生类型后订阅死亡，避免基类属性警告。
			character.signal_character_death.connect(release, CONNECT_ONE_SHOT)
			break
		ancestor = ancestor.get_parent()

## [param sources] 每项为世界像素位置、半径和非负增益；只接收前四项中的有效源。
## [param strain] 为 0～1 的局部场压，只驱动银蓝反光和轻微受力表现。
## 空数组立即归还本角色的光源，但保留绑定，便于下一招继续使用。
func update(sources: Array[Vector4], strain: float = 0.0) -> void:
	var director := _director_ref.get_ref() as Node if _director_ref != null else null # 随场景消亡。
	if is_instance_valid(director) and _owner_id != 0:
		director.call("set_skill_lights", _owner_id, sources, strain)

## 死亡、表现根退出或调用者停止持有时归还自己的租约；重复调用无副作用。
func release() -> void:
	var director := _director_ref.get_ref() as Node if _director_ref != null else null # 可能已先退出。
	if is_instance_valid(director) and _owner_id != 0:
		director.call("clear_skill_lights", _owner_id)
		if director.has_method("unregister_skill_light_receiver"):
			director.call("unregister_skill_light_receiver", _owner_id)
	var owner := instance_from_id(_owner_id) as Node if _owner_id != 0 else null # 不强持有角色。
	if is_instance_valid(owner) and owner.tree_exiting.is_connected(release):
		owner.tree_exiting.disconnect(release)
	var character := instance_from_id(_character_id) as Character000Base if _character_id != 0 else null # 原生死亡源。
	if is_instance_valid(character) and character.signal_character_death.is_connected(release):
		character.signal_character_death.disconnect(release)
	_owner_id = 0
	_character_id = 0
	_director_ref = null
