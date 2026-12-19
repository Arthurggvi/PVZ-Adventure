## 房间运行时只核对已解码配方、注册表和真实阵容几何。
## 原生场景组件兼容性由 tests/rift 的全目录出生矩阵验收；实际开战仍完整预检实体。
extends RefCounted

static func validate(deployment: RiftFormationDeployment,build: RiftBuildState,board: BoardRuntime) -> String:
	var seen: Dictionary={}
	for uid: String in build.base_ids():
		var card: Dictionary=build.inventory.card(uid)
		var id: String=str(card.get("definition",""))
		var definition: Dictionary=build.catalog.bases.get(id,{})
		# 实例属性由原卡牌解码器保证合法；此处确认动态槽位、策略和定义身份仍一致。
		if definition.is_empty() or not RiftBaseTraits.valid_slots(definition,card.get("slot_count")) or not RiftFireStrategy.is_valid(card.get("fire_strategy")) or build.sockets(uid).size()!=int(card.get("slot_count",-1)):
			return uid+" / "+id
		if seen.has(id): continue
		seen[id]=true
		var species: int=int(definition.get("species",-1))
		if not RiftBaseSchema.valid(definition) or not CharacterRegistry.PlantInfo.has(species):
			return id
		var info: Dictionary=CharacterRegistry.PlantInfo[species]
		for key: int in [CharacterRegistry.PlantInfoAttribute.PlantScenes,CharacterRegistry.PlantInfoAttribute.PlantConditionResource]:
			var path: String=str(info.get(key,""))
			if path.is_empty() or not ResourceLoader.exists(path): return id+" / "+path
		var ref: ResourceCardReference=ResourceCardReference.create(ResourceCardReference.CardType.Plant,species)
		if AllCards.get_template_path(ref).is_empty(): return id+" / art"
	# 只核对已保存的真实落点；空闲库存不扫描棋盘，不创建探针植物。
	for uid: String in build.formation():
		var cell: PlantCell=board.cell_by_id(build.cell_for(uid))
		if deployment.quote(uid,cell)==null: return uid+" / "+str(build.cell_for(uid))
	return ""
