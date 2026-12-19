## 正式战场的首引导适配；仅使用真实构筑、牌列与预检接口。
extends RefCounted
class_name RiftTutorialBattle

## [param hud] 只在正式档案的乱流战场展示，不干扰探针。
static func active(hud: RiftBattleHud) -> bool:
	return is_instance_valid(hud) and hud._port!=null and is_instance_valid(hud._port._host) and hud._port._host._bridge!=null and hud._port._host._bridge.is_formal()

## [param hud] 当前备战；合法格由原运行时预检，不假定地形和行数。
static func prepare(hud: RiftBattleHud) -> void:
	if not active(hud) or hud._finished or hud._fighting or hud._quick.visible: return
	var state := RiftTutorialProgress.profile()
	var gate := func(): return active(hud) and not hud._fighting and not hud._finished and not hud._quick.visible and hud._port.can_edit_loadout() and not hud._port.modal_open()
	if hud._build.formation().is_empty():
		if not RiftTutorialProgress.pending(state,"rift_deploy"): return
		var lanes: Array[int]=[] # 先展示实际敌军出现的行，再考虑其他合法行。
		for row: Dictionary in hud._port.enemy_preview_rows():
			var lane: int=int(row.get("lane",-1))
			if bool(row.get("lane_known",false)) and lane>=0 and lane not in lanes: lanes.append(lane)
		for lane: int in range(hud._port.game.board.extent.x):
			if lane not in lanes: lanes.append(lane)
		for uid: String in hud._build.base_ids():
			var card: Control=hud._header.roster.token_for(uid)
			if not is_instance_valid(card): continue
			for lane: int in lanes:
				for cell: PlantCell in hud._port.game.board.row_cells(lane):
					if cell.row_col.y>=5 or not hud._port.preview_placement(uid,cell).allowed: continue
					var target := Rect2(hud._port.cell_center(cell.cell_id)-Vector2(24,18),Vector2(48,36))
					RiftTutorialCue.offer(hud._surface,"rift_deploy","拖到前五列",[card,target],true,gate)
					return
		RiftTutorialCue.offer(hud._surface,"rift_deploy","拖到前五列",[hud._header.roster],false,gate)
	else:
		RiftTutorialCue.offer(hud._surface,"rift_start","容量 %d/%d · 开战"%[hud._build.used_capacity(),hud._build.effective_capacity()],[hud._header.start_button],false,gate)

## [param hud] 打开快装后，只在有实际不同且可装的弹药时演示拖入。
static func quick(hud: RiftBattleHud) -> void:
	if not active(hud) or hud._fighting or not hud._quick.visible or not RiftTutorialProgress.pending(RiftTutorialProgress.profile(),"rift_equip"): return
	var uid: String=hud._focused
	var equipped: Array[String]=hud._build.sockets(uid)
	for i: int in mini(equipped.size(),hud._quick.slots.size()):
		for ammo: String in hud._build.projectile_ids():
			if ammo==equipped[i] or not hud._build.can_equip(uid,i,ammo): continue
			var token: Control=hud._quick.ammunition.token_for(ammo)
			if not is_instance_valid(token): continue
			RiftTutorialCue.offer(hud._surface,"rift_equip","拖入弹槽",[token,hud._quick.slots[i]],true,func(): return active(hud) and not hud._fighting and not hud._finished and hud._quick.visible and not hud._quick._closing and not hud._port.modal_open())
			return

## [param hud] 的正式战场已将卡牌部署到 [param to_cell]，空地块表示撤回。
## 快装可以占用唯一的提示位，首放进度以当前档案的成功回执为准，无须部署提示仍在显示。
static func deployed(hud: RiftBattleHud,to_cell: StringName) -> void:
	if not active(hud) or to_cell.is_empty(): return
	if hud._fighting:
		RiftTutorialCue.complete(hud._surface,"rift_ash")
	else:
		RiftTutorialProgress.finish(RiftTutorialProgress.profile(),"rift_deploy")
		prepare(hud)

## [param hud] 原战斗阶段已提交；只在这一刻提示剩余一次性卡。
static func started(hud: RiftBattleHud) -> void:
	if not active(hud): return
	RiftTutorialCue.complete(hud._surface,"rift_start")
	RiftTutorialCue.clear(hud._surface)
	for uid: String in hud._build.base_ids():
		if not bool(hud._build.base_definition(uid).get("ash",false)): continue
		var card: Control=hud._header.ashes.token_for(uid)
		if is_instance_valid(card):
			RiftTutorialCue.offer(hud._surface,"rift_ash","灰烬 · 战中使用",[card],false,func(): return active(hud) and hud._fighting and not hud._finished and not hud._port.modal_open())
			break
