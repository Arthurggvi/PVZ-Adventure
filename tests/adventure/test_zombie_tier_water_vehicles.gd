## 等阶能力只允许在正式战场中安装；复用真实泳池测试夹具。
extends "res://tests/adventure/test_squash_promotions.gd"

const Z := CharacterRegistry.ZombieType
const SnorkelCases := preload("res://tests/adventure/water_tier_snorkel_cases.gd")
var failed := false
var checks: int = 0

func _run() -> void:
    if not OS.get_user_data_dir().contains("water-tier-audit"):
        get_tree().quit(2)
        return
    Global.save_service.stop_autosave()
    seed(12037)
    if not await _open_board():
        get_tree().quit(2)
        return
    await _test()

## 真实工厂在入树前应用等阶，入树后由当前战场能力安装器完成绑定。
func spawn(species: CharacterRegistry.ZombieType, tier: StringName, row: int, col: int = 6) -> Zombie000Base:
    var cell: PlantCell = _at(row,col)
    var manager: ZombieManager = _game.zombie_manager
    var zombie: Zombie000Base = manager.create_norm_zombie(species,manager.all_zombie_rows[row],{
        Zombie000Base.E_ZInitAttr.Lane:row,
        Zombie000Base.E_ZInitAttr.CurrZombieRowType:cell.get_spawn_terrain_type(),
        Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh:false,
    },cell.get_spawn_global_position(),Callable(),AdventureZombieTierBinding.new(tier))
    check(is_instance_valid(zombie) and zombie.adventure_tier_id==tier and manager.all_zombies_1d.has(zombie), "native tier spawn "+str(species)+"/"+str(tier))
    if is_instance_valid(zombie):
        zombie.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
        zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
        zombie.drop_item_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
    return zombie

func check(ok: bool, reason: String) -> void:
    checks += 1
    if not ok:
        failed = true
        push_error("ZOMBIE_WATER_VEHICLE_FAIL: " + reason)

func _test() -> void:
    for tier: StringName in [&"base", &"veteran", &"elite", &"tier4", &"tier5"]:
        check(AdventureZombieTierTraits.for_spawn(
            CharacterRegistry.ZombieType.Z011Duckytube, tier).is_empty(),
            "duck: no species abilities")

    # Tier-by-tier numerical contract: no silent value drift in the rule catalog.
    var expected: Dictionary = {
        CharacterRegistry.ZombieType.Z012Snorkle: {
            &"veteran": ["dive_speed", 1.3], &"elite": ["armor_per_second", 50],
            &"tier4": ["armor_per_second", 100], &"tier5": ["armor_per_second", 200],
        },
        CharacterRegistry.ZombieType.Z013Zamboni: {
            &"veteran": ["speed_bonus", 0.2], &"elite": ["reduction", 0.2],
            &"tier4": ["speed_bonus", 0.5], &"tier5": ["death_blast", 1800],
        },
        CharacterRegistry.ZombieType.Z014Bobsled: {
            &"veteran": ["speed", 1.1], &"elite": ["degrade_time_scale", 2.0],
            &"tier4": ["degrade_time_scale", 3.0], &"tier5": ["degrade_time_scale", 0.0],
        },
        CharacterRegistry.ZombieType.Z015Dolphinrider: {
            &"veteran": ["ride_reduction", 0.2], &"elite": ["jump_distance_cells", 2],
            &"tier4": ["crush_damage", 300], &"tier5": ["crush_damage", 1800],
        },
    }
    for species: int in expected:
        for tier: StringName in expected[species]:
            var rules: Array[Dictionary] = AdventureZombieTierTraits.for_spawn(species, tier)
            var contract: Array = expected[species][tier]
            check(rules.size() == 1 and is_equal_approx(
                float(rules[0].get(contract[0], -999.0)), float(contract[1])),
                "catalog species/tier boundary: " + str(species) + "/" + str(tier))

    var snorkel: Zombie012Snorkle = spawn(Z.Z012Snorkle,&"tier5",2) as Zombie012Snorkle
    if not is_instance_valid(snorkel):
        get_tree().quit(1)
        return
    await SnorkelCases.verify_dive(self,snorkel)
    await _clear()

    var car: Zombie013Zamboni = spawn(Z.Z013Zamboni,&"tier5",0) as Zombie013Zamboni
    var sled: Zombie014Bobsled = spawn(Z.Z014Bobsled,&"tier4",1) as Zombie014Bobsled
    var rider: Zombie015Dolphinrider = spawn(Z.Z015Dolphinrider,&"tier5",3) as Zombie015Dolphinrider
    var member: Zombie000Base = spawn(Z.Z1001BobsledSingle,&"elite",5)
    if not is_instance_valid(car) or not is_instance_valid(sled) or not is_instance_valid(rider) or not is_instance_valid(member):
        get_tree().quit(1)
        return
    await _frames(4)

    var pressure: AdventureZombieZamboniPressure
    for child: Node in car.get_children():
        if child is AdventureZombieZamboniPressure:
            pressure = child
    check(pressure != null, "Zamboni pressure component installed")
    if pressure != null:
        check(is_equal_approx(car.hp_component.damage_reduction.effective_reduction(), 0.5),
            "fifth Zamboni inherits 50 percent DR")
        check(is_equal_approx(float(car.influence_speed_factors.get(
            Character000Base.E_Influence_Speed_Factor.AdventureTierStance, 1.0)), 2.0),
            "fifth Zamboni starts at double speed")
        pressure._on_hit(0)
        check(is_equal_approx(float(car.influence_speed_factors.get(
            Character000Base.E_Influence_Speed_Factor.AdventureTierStance, 1.0)), 1.99),
            "even a blocked attack decreases Zamboni bonus by one percentage point")
        for i in range(130):
            pressure._on_hit(0)
        check(is_equal_approx(float(car.influence_speed_factors.get(
            Character000Base.E_Influence_Speed_Factor.AdventureTierStance, 1.0)), 1.0),
            "Zamboni speed bonus stops at zero and never becomes a slowdown")
    var explosion: AdventureZombieDeathBurst
    for child: Node in car.get_children():
        if child is AdventureZombieDeathBurst:
            explosion = child
    check(explosion != null and explosion._damage == 1800 and explosion._profile != null,
        "fifth Zamboni death blast reuses generic CombatExplosion")

    check(is_equal_approx(sled.ice_absence_lifespan_multiplier, 3.0),
        "fourth bobsled non-ice decay takes three times the normal time")
    check(is_equal_approx(float(sled.influence_speed_factors.get(
        Character000Base.E_Influence_Speed_Factor.AdventureTierStance, 1.0)), 1.1),
        "sled gains ten percent speed")
    var sledge5: Zombie014Bobsled = spawn(Z.Z014Bobsled,&"tier5",4) as Zombie014Bobsled
    if not is_instance_valid(sledge5):
        get_tree().quit(1)
        return
    await _frames(4)
    check(is_zero_approx(sledge5.ice_absence_lifespan_multiplier),
        "fifth sled ignores missing-ice decay")
    check(is_equal_approx(float(member.influence_speed_factors.get(
        Character000Base.E_Influence_Speed_Factor.AdventureTierStance, 1.0)), 1.1),
        "detached bobsled member inherits speed trait")

    check(rider.jump_component.jump_distance_cells == 3,
        "fifth dolphin leap uses three actual grid cells")
    check(is_equal_approx(rider.hp_component.damage_reduction.effective_reduction(), 0.5),
        "riding dolphin grants fifth-tier 50 percent DR")
    var dolphin_effect: AdventureZombieDolphinLeap
    for child: Node in rider.get_children():
        if child is AdventureZombieDolphinLeap:
            dolphin_effect = child
    check(dolphin_effect != null, "dolphin has one independent leap behavior")
    if dolphin_effect != null:
        dolphin_effect._on_jump_start()
        check(is_zero_approx(rider.hp_component.damage_reduction.effective_reduction()),
            "dolphin's riding-only DR ends when it leaps off")
        check(dolphin_effect._damage == 1800,
            "fifth dolphin crush damage configured at 1800")

    for species: int in [
        CharacterRegistry.ZombieType.Z011Duckytube,
        CharacterRegistry.ZombieType.Z012Snorkle,
        CharacterRegistry.ZombieType.Z013Zamboni,
        CharacterRegistry.ZombieType.Z014Bobsled,
        CharacterRegistry.ZombieType.Z015Dolphinrider]:
        if species == CharacterRegistry.ZombieType.Z011Duckytube:
            continue
        check(not AdventureZombieTierTraits.description_for(species, &"tier5").is_empty(),
            "Almanac entry for vehicle/water tiers")

    await _clear()
    print("ZOMBIE_WATER_VEHICLE_RESULT checks=",checks," status=","FAIL" if failed else "PASS")
    if not failed:
        print("ZOMBIE_WATER_VEHICLE_PASS")
    get_tree().quit(1 if failed else 0)
