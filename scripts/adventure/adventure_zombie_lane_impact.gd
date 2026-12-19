## Reusable swept-lane plant impact: vehicles flatten; riders deal numeric damage.
## Traverse grid cells by actual terrain width rather than fixed sprite pixel sizes.
extends RefCounted
class_name AdventureZombieLaneImpact

const Targets = preload("res://scripts/battle/combat_target_query.gd")
const FactionRules = preload("res://scripts/battle/combat_relations.gd")

## [param lane] 是扫掠所在行，[param before_x]、[param after_x] 是实际世界区间。
## [param damage] 用于非必杀扫掠，[param flatten] 标记碾压；[param impacted] 记录本次已击中实体。
## [param attacker] 提供反伤归属。返回此次新增命中的植物数量。
static func hit_plants(lane: int, before_x: float, after_x: float,
        damage: int, flatten: bool, impacted: Dictionary[int, bool], attacker: Character000Base = null) -> int:
    if not flatten and damage <= 0:
        return 0
    var game: MainGameManager = Global.main_game
    if not is_instance_valid(game) or game.board == null:
        return 0
    var count := 0
    var side: int = FactionRules.faction_of(attacker) if is_instance_valid(attacker) else FactionRules.Side.HOSTILE
    if side == FactionRules.Side.FRIENDLY:
        var footprint: Array[PlantCell] = []
        for cell: PlantCell in game.board.row_cells(lane):
            var center: float = cell.global_position.x + cell.size.x * 0.5
            if center >= minf(before_x, after_x) - cell.size.x * 0.5 and center <= maxf(before_x, after_x) + cell.size.x * 0.5:
                footprint.append(cell)
        var scope: CombatHitScope = CombatHitScope.for_plant_attack(attacker, CombatHitScope.PlantImpact.CRUSH if flatten else CombatHitScope.PlantImpact.DIRECT)
        for area: Area2D in Targets.areas_in_cells(game, footprint, side, attacker.get_instance_id()):
            var target := area.owner as Zombie000Base
            if not is_instance_valid(target) or not scope.permits_target(target) or impacted.has(target.get_instance_id()):
                continue
            impacted[target.get_instance_id()] = true
            if attacker is Zombie000Base:
                attacker.hit_as_hypnotized(target, 1800 if flatten else damage, true, true, scope)
            else:
                target.be_attacked_bullet(1800 if flatten else damage, BulletRegistry.AttackMode.Penetration, true, true, 0, -1, null, scope)
            count += 1
        return count
    var crush: CombatHitScope = null # 扫掠真正命中植物时才创建归因。
    # 攻击行由实时棋盘决定；先前登记的种植行只供拓扑查询。
    for cell: PlantCell in game.board.row_cells(lane):
        if not game.board.contains_cell(cell):
            continue
        var center: float = cell.global_position.x + cell.size.x * 0.5
        if center < minf(before_x, after_x) - cell.size.x * 0.5 \
                or center > maxf(before_x, after_x) + cell.size.x * 0.5:
            continue
        for plant: Plant000Base in cell.living_plants(): # 不占种植位的伴生同样参与目标选择或伤害。
            if not is_instance_valid(plant) or not plant.combat_target_active() or (is_instance_valid(attacker) and not FactionRules.can_target(attacker, plant)):
                continue
            var id: int = plant.get_instance_id()
            if impacted.has(id):
                if flatten:
                    plant.show_crush_contact()
                continue
            impacted[id] = true
            if flatten:
                if crush == null:
                    crush = CombatHitScope.for_plant_attack(attacker, CombatHitScope.PlantImpact.CRUSH)
                plant.be_hit_instantly(crush)
            else:
                plant.be_hit_from(damage, attacker, BulletRegistry.AttackMode.Penetration)
            count += 1
    return count
