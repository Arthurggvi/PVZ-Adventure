## 正式规则的只读教学样本。数值从当前配置和战斗投影读取，排版独立。
extends RefCounted

const MODES := ["forge_star","forge_affix","forge_reroll","forge_quality","capacity","rank"]
const DURATION: float=3.4
const Art=preload("res://scripts/rift/ui/tutorial/rift_tutorial_art.gd")
const Painter=preload("res://scripts/rift/ui/tutorial/rift_tutorial_study_art.gd")
const STURDY: String="classic_sturdy"
const THORNS: String="classic_thorns"

var mode: String
var plant: Texture2D
var stock: Texture2D
var book: Texture2D
var ammo: Texture2D
var socket: Texture2D
var rows: Array=[]
var names: PackedStringArray=[]
var prices: Vector2i=Vector2i(-1,-1)
var limits: Vector2i=Vector2i.ZERO
var cost: Vector2i=Vector2i.ZERO
var threshold: int=0
var grade: int=0

## 仅在翻页时解析一次数据和当前课页纹理。
func setup(value: String,rules: RiftRunRules) -> bool:
	if rules==null or rules.build_catalog==null: return false
	mode=value
	var catalog: RiftBuildCatalog=rules.build_catalog
	var pea: Dictionary=catalog.bases.get("pea",{})
	var payload: Dictionary=catalog.projectiles.get("pea",{})
	if pea.is_empty() or payload.is_empty(): return false
	if mode!="rank":
		stock=load(Art.CARD_FACE) as Texture2D
		plant=Art.texture("base_%d"%int(pea.species))
	if mode in ["forge_star","capacity"]:
		ammo=Art.texture("ammo_pea")
		socket=Art.texture("socket")
	if mode in ["forge_affix","forge_reroll","forge_quality"]: book=Art.texture("book")
	match mode:
		"forge_star":
			var before: Dictionary={"stars":0,"affixes":[]}
			var after: Dictionary={"stars":1,"affixes":[]}
			rows=[["单发伤害",str(roundi(int(payload.damage)*RiftPlantProjection.damage(before))),str(roundi(int(payload.damage)*RiftPlantProjection.damage(after)))],
				["生命上限",percent(RiftPlantProjection.nominal_health(100,before)),percent(RiftPlantProjection.nominal_health(100,after))]]
			if rules.economy!=null and rules.commerce!=null:
				var direct: int=rules.economy.star_price(0)
				prices=Vector2i(direct,rules.commerce.fusion_price(direct,0,0))
		"forge_affix","forge_reroll","forge_quality":
			if not _affix(catalog.affix_catalog): return false
		"capacity":
			if rules.start_profile==null: return false
			cost=Vector2i(int(pea.capacity),int(payload.capacity))
			limits=Vector2i(rules.start_profile.capacity,rules.start_profile.capacity)
		"rank":
			if rules.start_profile==null or rules.level_curve==null: return false
			limits=Vector2i(rules.start_profile.capacity,rules.start_profile.capacity+rules.level_curve.capacity_gain(1))
			threshold=rules.level_curve.threshold(1)
	return true

## 对照真实词条；示例品质与候选资格遵守目录约束。
func _affix(catalog: RiftAffixCatalog) -> bool:
	if catalog==null or catalog.quality_count(STURDY)==0: return false
	var sturdy: Dictionary=catalog.definition_for(STURDY)
	var original: String="+"+percent(float(sturdy.qualities[0].effects.sturdy)*100.0)
	names=PackedStringArray([str(sturdy.name),str(sturdy.name)])
	match mode:
		"forge_affix":
			rows=[["生命上限","+0%",original]]
		"forge_reroll":
			if catalog.quality_count(THORNS)==0 or RiftRarity.tier(catalog.book_score(STURDY,0))!=RiftRarity.tier(catalog.book_score(THORNS,0)): return false
			var thorns: Dictionary=catalog.definition_for(THORNS)
			names[1]=str(thorns.name)
			rows=[["生命上限",original,"+0%"],["反伤","0%",percent(float(thorns.qualities[0].effects.thorns)*100.0)]]
		"forge_quality":
			grade=catalog.next_quality(STURDY,0)
			if grade<0: return false
			rows=[["生命上限",original,"+"+percent(float(sturdy.qualities[grade].effects.sturdy)*100.0)]]
	return true

static func percent(value: float) -> String:
	return ("%.1f"%value).trim_suffix(".0")+"%"

func draw_on(sheet: Control,_font: Font,age: float) -> void:
	Painter.draw_page(sheet,self,age)
