## Source-tagged percentage reduction. Separate from fixed block and armor pools.
extends RefCounted
class_name DamageReductionEffect

var _sources: Dictionary[int, float] = {}
## 穿透软上限的特殊光场来源；普通减伤仍继续受原本体软上限约束。
var _uncapped_sources: Dictionary[int, float] = {}
## 最近一次合成的原始减伤值；来源不变时，同一帧的命中共享该值。
var _raw_reduction := 0.0
## 普通本体使用的软上限减伤，只在原始乘积改变时重新计算。
var _effective_reduction := 0.0
## 来源发生变化后，首次结算重新计算原始乘积。
var _needs_reduction_update := false
## 真实减伤百分点的战斗内侵蚀；不改变原来源或允许负减伤。
var _erosion: float = 0.0
## 临时负面效果抑制只跳过侵蚀的生效值，不擦除累计侵蚀。
var erosion_suppressed: bool = false

## 读取当前真正参与减伤结算的侵蚀百分点。
func _effective_erosion() -> float:
    return 0.0 if erosion_suppressed else _erosion
## 全身伤害最后一乘的独立来源，不参与软上限、侵蚀或防具自身减伤。
var _final_multiplier_sources: Dictionary[int, float] = {}
## 只在挂盾或撤盾时重算的剩余伤害乘积，空集合恒为一。
var _final_multiplier: float = 1.0

## [param amount] 累计减伤侵蚀的百分点比例；上限0.75。
func erode(amount: float) -> void:
    if is_finite(amount) and amount>0.0:
        _erosion=minf(0.75,_erosion+amount)

## 返回当前是否存在可净化的减伤侵蚀。
func has_erosion() -> bool:
    return _erosion > 0.0

## 仅清除可净化的减伤侵蚀，不重置各正向防御来源。
func clear_erosion() -> void:
    _erosion=0.0

## 为全身承伤写入 [param source_id] 的 [param multiplier]，0或1仅撤销自己的来源。
## 有效乘数大于0且小于1；非有限值和负数忽略。只供HpComponent.damage_reduction使用。
## 在护甲分流前乘一次，不能同时给armor1/armor2重复挂同一屏障。
func set_final_multiplier_source(source_id: int, multiplier: float) -> void:
    if not is_finite(multiplier) or multiplier < 0.0:
        return
    var changed: bool = false # 相同来源同值不重算缓存，持续帧无需重复调用。
    if multiplier <= 0.0 or multiplier >= 1.0:
        changed = _final_multiplier_sources.erase(source_id)
    elif _final_multiplier_sources.get(source_id, 1.0) != multiplier:
        _final_multiplier_sources[source_id] = multiplier
        changed = true
    if not changed:
        return
    _final_multiplier = 1.0
    for factor: float in _final_multiplier_sources.values(): # 仅来源变化时合成独立剩余伤害。
        _final_multiplier *= factor

## 返回独立全身承伤乘数；不把此值伪装为原生减伤百分点。
func final_multiplier() -> float:
    return _final_multiplier

## 为 [param source_id] 写入 [param reduction] 减伤比例。零或负值撤销来源。
func set_source(source_id: int, reduction: float) -> void:
    if reduction <= 0.0:
        if _sources.erase(source_id):
            _needs_reduction_update = true
    else:
        var bounded: float = clampf(reduction, 0.0, 1.0) # 一次来源最多承担百分之百减伤。
        if _sources.get(source_id, 0.0) != bounded:
            _sources[source_id] = bounded
            _needs_reduction_update = true

## 独立光场专用减伤来源。先让普通减伤按软上限结算，再叠加无软上限的剩余伤害倍率。
## [param source_id] 是效果实例 ID；[param reduction] 为0到1的额外比例，0撤销。
func set_uncapped_source(source_id: int, reduction: float) -> void:
    var bounded: float = clampf(reduction, 0.0, 1.0)
    if bounded <= 0.0:
        if _uncapped_sources.erase(source_id):
            _needs_reduction_update = true
    elif _uncapped_sources.get(source_id, 0.0) != bounded:
        _uncapped_sources[source_id] = bounded
        _needs_reduction_update = true


## Raw multiplicative reduction is used by gear-only resistance. The soft cap
## is reserved for normal body damage and must never weaken a 80%-DR door.
func raw_reduction() -> float:
    if _needs_reduction_update:
        _update_reduction()
    return maxf(0.0,_raw_reduction-_effective_erosion())

func effective_reduction() -> float:
    if _needs_reduction_update:
        _update_reduction()
    return maxf(0.0,_effective_reduction-_effective_erosion())

## 对 [param damage] 应用当前本体减伤；[param independent] 为另有上限的独立免伤。
func reduce(damage: int, independent: float = 0.0) -> int:
    if _needs_reduction_update:
        _update_reduction()
    var reduced: int = maxi(0, roundi(float(damage) * (1.0 - maxf(0.0,_effective_reduction-_effective_erosion())) * (1.0 - independent))) # 先完整保留旧取整结果。
    return reduced if _final_multiplier == 1.0 else maxi(0, roundi(float(reduced) * _final_multiplier))

func reduce_gear(damage: int) -> int:
    return maxi(0, roundi(float(damage) * (1.0 - raw_reduction())))

## 按原顺序合成各来源，同时刷新防具和本体使用的两个减伤值。
func _update_reduction() -> void:
    var remaining := 1.0 # 各减伤来源依次乘入剩余伤害比例。
    for reduction: float in _sources.values(): # 保留原乘积顺序及浮点取整边界。
        remaining *= 1.0 - reduction
    _raw_reduction = 1.0 - remaining
    _effective_reduction = _raw_reduction if _raw_reduction <= 0.7 else minf(0.9, 0.7 + (_raw_reduction - 0.7) * 0.3)
    # 例如光束的90%减伤应真正使250点变为25点，不被70%后软上限降格。
    # 不覆盖普通来源的既有保护，只对剩余伤害额外乘入该来源。
    var special_remaining: float = 1.0
    for special_reduction: float in _uncapped_sources.values():
        special_remaining *= 1.0 - special_reduction
    _effective_reduction = 1.0 - (1.0 - _effective_reduction) * special_remaining
    _raw_reduction = 1.0 - (1.0 - _raw_reduction) * special_remaining
    _needs_reduction_update = false
