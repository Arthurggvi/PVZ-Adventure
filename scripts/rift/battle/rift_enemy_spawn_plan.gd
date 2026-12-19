## 同一个真实遭遇落点投影供备战与创建使用；闪现是出生位置投影，不在入树后瞬移物理体。
extends RefCounted
class_name RiftEnemySpawnPlan

## 原生初始化参数映射，仅实际出生适配器依赖角色类。
const ROCKET_FORMS: Dictionary={"bare":Zombie042RocketZombie.SpawnArmor.Bare,"cone":Zombie042RocketZombie.SpawnArmor.Cone,"bucket":Zombie042RocketZombie.SpawnArmor.Bucket}

## [param game] 真实战场，[param entry] 固定遭遇记录，[param catalog] 敌方词条目录。
## 返回原始位置、真实落点、词条机制和预览信息；不支持的组合拒绝配置而非悄悄失效。
static func project(game: MainGameManager,entry: Dictionary,catalog: RiftEnemyAffixCatalog) -> Dictionary:
	var ids: Variant = entry.get("affixes",[]) # 旧四档敌词条已撤出当前内容版本。
	var rules: Variant = catalog.resolve(ids) # 固定词条按身份解析。
	if rules == null or not RiftThemeTrialEffects.merge(entry,rules):
		return {}
	var lane: int = int(entry.lane) # 已校验实际攻防行。
	var offset: int = int(entry.offset) # 相对最后逻辑列。
	var species: int = int(entry.species) # 原生物种。
	var origin: Vector2 = RiftEncounterDefinition.spawn_position(game,lane,offset) # 原始出场脚点。
	var point: Vector2 = origin # 默认维持原位置。
	var column: int = game.board.extent.y-1+offset # 支持末列外的两个逻辑出场点。
	if rules.has("entry_shift"):
		column -= int(rules.entry_shift) # 前方为植物侧，不能直接越过左侧房屋。
		var cell: PlantCell = game.board.cell_at(Vector2i(lane,column))
		if cell==null or cell.combat_lane!=lane or column<0:
			return {}
		point=cell.get_spawn_global_position()
	if not RiftEnemySpawnTraits.compatible(species,rules):
		return {}
	if rules.has("death_spawn") and not game.zombie_manager.can_spawn_zombie_in_lane(CharacterRegistry.ZombieType.Z001Norm,lane):
		return {} # 不能在不兼容水路静默少生成子体。
	if not origin.is_finite() or not point.is_finite():
		return {}
	var parameters: Dictionary={} # 仅传递原生物种已经支持的初始化字段。
	if species==int(CharacterRegistry.ZombieType.Z042RocketZombie):
		var form: String=str(entry.get("armor_form","")) # 已冻结头盔。
		if not ROCKET_FORMS.has(form):
			return {} # 禁止评分和实际防具分离。
		parameters[Zombie042RocketZombie.SPAWN_ARMOR_OVERRIDE]=ROCKET_FORMS[form]
	if species==40 and bool(entry.get("fixed_lane",false)):
		var cells: Array[PlantCell]=game.board.row_cells(lane)
		if cells.is_empty():
			return {}
		var landing: PlantCell=cells.back() # 原生定点停靠，不触发随机甲板分配。
		parameters[Zombie040TransportAirship.STATION_PITCH_KEY]=game.board.local_pitch(landing).x
		parameters[Zombie040TransportAirship.STATION_DELAY_KEY]=0.0
		point=landing.get_spawn_global_position()
	var names: PackedStringArray=catalog.names(ids)
	var descriptions: PackedStringArray=catalog.descriptions(ids)
	for label: String in entry.get("trial_names",[]):
		names.append("试炼")
		descriptions.append(label)
	return {"origin":origin,"point":point,"column":column,"lane":lane,"rules":rules,"names":names,"descriptions":descriptions,"initial_parameters":parameters}

## [param zombie] 已经过原生初始化的真实出生形态。
static func actual_form(zombie: Zombie000Base) -> String:
	if zombie is Zombie042RocketZombie:
		return str(ROCKET_FORMS.find_key(zombie.spawn_armor))
	if zombie is Zombie031YetiImp and zombie.is_frozen_block():
		return "ice" # 推冰原生回调在统一出生试炼前已经配置冰壳。
	return ""
