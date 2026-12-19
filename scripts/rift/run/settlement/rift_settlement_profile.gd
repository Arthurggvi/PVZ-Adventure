## 结算独立数值契约；不接触战场、存档或UI。
extends Resource
class_name RiftSettlementProfile

## 每层十房完成分（Boss之前），及每三层守关者胜利分。
@export var floor_points: Array[int]=[200,700,1400,3300,4250,5200,7800,8500,9100,9700,9850,9950]
@export var boss_points: Array[int]=[2500,7000,9500,10000]
## 构筑归一化参考容量（0至12层）；击破参考采用明确锚点插值。
@export var reference_capacity: Array[int]=[6,10,12,18,20,24,26,30,32,32,34,38,38]
@export var threat_floors: Array[int]=[0,1,3,6,9,12]
@export var reference_threat: Array[float]=[0.0,162.4,1195.8,5921.6,16601.4,35039.8]
## 评价权重、修正上限、参考估值与金币系数。
@export var quality_weights: Array[float]=[0.35,0.40,0.25]
@export var correction_fraction: float=0.14
@export var remaining_fraction: float=0.5
@export var reference_multiplier: float=2.0
@export var star_value: int=10
@export var unit_limit: int=30
@export var coins_per_point: int=5
## 日负荷曲线（前1500分全额）、UTC+8日界、历史摘要保留上限。
@export var daily_free_score: int=1500
@export var daily_minimum: float=0.30
@export var daily_decay: float=0.8
@export var day_offset_seconds: int=28800
@export var history_limit: int=100
## 唯一物品门槛；每项三个整数阈值。
@export var materials: Dictionary={"growth_agent_lv1":[1000,3500,6000],"growth_agent_lv2":[2200,4600,8500],"growth_agent_lv3":[5200,6800,10000]}

## 总分上限保持稳定。
const MAX_SCORE: int=10000
## 每档案、每逻辑日的局外金币硬上限；不参与奖励分和材料计算。
const DAILY_COIN_CAP: int=100000

## 验证已消费的数值和素材无关的物品身份。
func is_valid() -> bool:
	if floor_points.size()!=12 or boss_points.size()!=4 or reference_capacity.size()!=13 or threat_floors.size()!=reference_threat.size() or threat_floors.size()<2 or threat_floors[0]!=0 or threat_floors.back()!=12 or reference_threat[0]!=0.0:
		return false
	var previous: int=0 # 必须按实际房间、Boss顺序递增。
	for index: int in floor_points.size():
		if floor_points[index]<=previous or floor_points[index]>MAX_SCORE:
			return false
		previous=floor_points[index]
		if (index+1)%3==0:
			var score: int=boss_points[index/3]
			if score<=previous or score>MAX_SCORE:
				return false
			previous=score
	if previous!=MAX_SCORE or reference_capacity.min()<=0 or quality_weights.size()!=3 or quality_weights.min()<0.0 or not is_equal_approx(quality_weights[0]+quality_weights[1]+quality_weights[2],1.0):
		return false
	for index: int in range(1,threat_floors.size()):
		if threat_floors[index]<=threat_floors[index-1] or not is_finite(reference_threat[index]) or reference_threat[index]<=reference_threat[index-1]:
			return false
	if not is_finite(correction_fraction) or correction_fraction<0.0 or correction_fraction>0.14 or not is_finite(remaining_fraction) or remaining_fraction<0.0 or remaining_fraction>1.0 or reference_multiplier<=0.0 or not is_finite(reference_multiplier) or star_value<=0 or unit_limit<1 or unit_limit>30 or coins_per_point!=5:
		return false
	if daily_free_score<0 or daily_free_score>MAX_SCORE or not is_finite(daily_minimum) or daily_minimum<=0.0 or daily_minimum>1.0 or not is_finite(daily_decay) or daily_decay<=0.0 or absi(day_offset_seconds)>86400 or history_limit<1 or history_limit>200 or materials.size()!=3:
		return false
	for id: String in ["growth_agent_lv1","growth_agent_lv2","growth_agent_lv3"]:
		var values: Variant=materials.get(id) # 实际冒险物品注册ID。
		if not ItemRegistry.has_item(id) or not values is Array or values.size()!=3:
			return false
		var last: int=0
		for threshold: Variant in values:
			if not PlantCardInstance.is_positive_integer(threshold) or int(threshold)<=last or int(threshold)>MAX_SCORE:
				return false
			last=int(threshold)
	return true

## [param floor_index] 当前层，[param rooms] 本层已推进普通房数，[param bosses] 已击败守关者数。
func progress(floor_index: int,rooms: int,bosses: int) -> int:
	if floor_index>floor_points.size():
		return MAX_SCORE
	var lower: int=0 if floor_index==1 else floor_points[floor_index-2]
	if floor_index>1 and (floor_index-1)%3==0:
		lower=boss_points[(floor_index-1)/3-1]
	if floor_index%3==0 and bosses>=floor_index/3:
		return boss_points[floor_index/3-1]
	return roundi(lerpf(float(lower),float(floor_points[floor_index-1]),clampf(rooms/10.0,0.0,1.0)))

## [param depth] 已推进的等效层数（0至12），参考构筑容量及密度。
func build_reference(depth: float) -> float:
	var f: float=clampf(depth,0.0,12.0)
	var low: int=floori(f)
	var capacity: float=lerpf(reference_capacity[low],reference_capacity[mini(12,low+1)],f-low)
	return capacity*(20.0+2.0*f)

## [param depth] 已推进等效层数；固定参考锚点之间线性插值。
func threat_reference(depth: float) -> float:
	var f: float=clampf(depth,0.0,12.0)
	for index: int in range(1,threat_floors.size()):
		if f<=threat_floors[index]:
			return lerpf(reference_threat[index-1],reference_threat[index],(f-threat_floors[index-1])/float(threat_floors[index]-threat_floors[index-1]))
	return reference_threat.back()

## [param prior_score] 当日此前原始结算分（不受衰减）。
func efficiency(prior_score: int) -> float:
	return daily_minimum+(1.0-daily_minimum)*exp(-daily_decay*maxf(0.0,float(prior_score-daily_free_score)/MAX_SCORE))

## [param raw_score] 原始成绩，[param prior_score] 当日此前原始负荷。
func reward_score(raw_score: int,prior_score: int) -> int:
	return clampi(floori(raw_score*efficiency(prior_score)+0.000000001),0,MAX_SCORE)

## [param coins] 本局原定金币，[param prior_coins] 今日已到账金币；仅截断超额部分。
static func capped_coins(coins: int,prior_coins: int) -> int:
	return mini(coins,maxi(0,DAILY_COIN_CAP-prior_coins))

## [param effective] 有效奖励分；固定门槛而非随机数量。
func rewards(effective: int) -> Dictionary:
	var items: Dictionary={} # 只返回非零数量。
	for id: String in materials:
		var count: int=0
		for threshold: int in materials[id]:
			count+=int(effective>=threshold)
		if count>0:
			items[id]=count
	return {"coins":effective*coins_per_point,"items":items}
