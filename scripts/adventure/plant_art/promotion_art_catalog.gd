## 唯一植物外观适配器目录。战斗与展示共享每个物种的挂点、资源和装配函数。
extends RefCounted

## 单发、双发与裂荚射手共用的转职配件和配色。
const PeaArt = preload("res://scripts/adventure/plant_art/adventure_peashooter_promotion_art.gd")
## 樱桃炸弹与火爆辣椒的共用果实配色入口。
const FruitArt = preload("res://scripts/adventure/plant_art/adventure_fruit_promotion_art.gd")
## 坚果的冬装转职卡面。
const WallnutArt = preload("res://scripts/adventure/plant_art/adventure_wallnut_promotion_art.gd")
## 土豆雷的警示灯和墨镜共用战斗与预览的外观实现。
const PotatoArt = preload("res://scripts/adventure/plant_art/adventure_potato_mine_promotion_art.gd")
## 寒冰射手的冬装转职卡面。
const SnowPeaArt = preload("res://scripts/adventure/plant_art/adventure_snow_pea_promotion_art.gd")
## 小喷菇的逐转帽顶配饰卡面。
const PuffArt = preload("res://scripts/adventure/plant_art/adventure_puff_promotion_art.gd")
## 大喷菇逐阶累加的猫耳、发箍、尾巴和印花。
const FumeArt = preload("res://scripts/adventure/plant_art/adventure_fume_shroom_promotion_art.gd")
## 墓碑吞噬者的草帽与礼帽转职卡面。
const GraveArt = preload("res://scripts/adventure/plant_art/adventure_grave_buster_promotion_art.gd")
## 魅惑菇的棒棒糖、圆眼镜、涂鸦纸条与虹彩卡面。
const HypnoArt = preload("res://scripts/adventure/plant_art/adventure_hypno_shroom_promotion_art.gd")
## 大嘴花逐转叠加的鸭舌帽卡面。
const ChomperArt = preload("res://scripts/adventure/plant_art/adventure_chomper_promotion_art.gd")
## 胆小菇逐转叠加的墨镜、风衣和金链卡面。
const ScaredyArt = preload("res://scripts/adventure/plant_art/adventure_scaredy_promotion_art.gd")
## 寒冰菇逐转佩戴的口罩、墨镜和白帽卡面。
const IceShroomArt = preload("res://scripts/adventure/plant_art/adventure_ice_shroom_promotion_art.gd")
## 毁灭菇卡面与实战本体共用的转职配色。
const DoomShroomArt = preload("res://scripts/adventure/plant_art/adventure_doom_shroom_promotion_art.gd")
## 荷叶卡面与实战共用的虹膜配色。
const LilyPadArt = preload("res://scripts/adventure/plant_art/adventure_lily_pad_promotion_art.gd")
## 窝瓜各转的泡面桶、墨镜、烟和王冠卡面。
const SquashArt = preload("res://scripts/adventure/plant_art/adventure_squash_promotion_art.gd")
## 三线射手三个头的逐转卡面头饰。
const ThreepeaterArt = preload("res://scripts/adventure/plant_art/adventure_threepeater_promotion_art.gd")
## 缠绕水草卡面与实战共用的转职眼色。
const TanglekelpArt = preload("res://scripts/adventure/plant_art/adventure_tanglekelp_promotion_art.gd")
## 地刺卡面与实战共用的尖刺颜色。
const CaltropArt = preload("res://scripts/adventure/plant_art/adventure_caltrop_promotion_art.gd")
## 火炬树桩卡面火焰使用实战色阶。
const TorchwoodArt = preload("res://scripts/adventure/plant_art/adventure_torchwood_promotion_art.gd")
## 高坚果卡面沿用战场的贴壳服饰。
const TallnutArt = preload("res://scripts/adventure/plant_art/adventure_tallnut_promotion_art.gd")
## 路灯花卡面沿用实战玻璃配色。
const PlanternArt = preload("res://scripts/adventure/plant_art/adventure_plantern_promotion_art.gd")
## 仙人掌卡面使用原生骨骼上的针织服饰。
const CactusArt = preload("res://scripts/adventure/plant_art/adventure_cactus_promotion_art.gd")
## 三叶草展示与实战共用叶片色阶。
const BloverArt = preload("res://scripts/adventure/plant_art/adventure_blover_promotion_art.gd")
## 杨桃的单眼表情、耳机和眼镜共用实战挂点。
const StarfruitArt = preload("res://scripts/adventure/plant_art/adventure_starfruit_promotion_art.gd")
## 南瓜卡面、图鉴及实战共用前后壳配色。
const PumpkinArt = preload("res://scripts/adventure/plant_art/adventure_pumpkin_promotion_art.gd")
## 磁力菇的磁铁漆面与实战共用材质。
const MagnetShroomArt = preload("res://scripts/adventure/plant_art/adventure_magnet_shroom_promotion_art.gd")
## 卷心菜投手的配饰与战斗共用脸部挂点。
const CabbagePultArt = preload("res://scripts/adventure/plant_art/adventure_cabbage_pult_promotion_art.gd")
## 玉米投手的卡面、图鉴和实战共用帽子及面部挂点。
const CornPultArt = preload("res://scripts/adventure/plant_art/adventure_corn_pult_promotion_art.gd")
## 咖啡豆的豆壳色由卡面、图鉴及实战共用。
const CoffeeBeanArt = preload("res://scripts/adventure/plant_art/adventure_coffee_bean_promotion_art.gd")
## 大蒜绷带、墨镜、染色和烟共用原生脸部挂点。
const GarlicArt = preload("res://scripts/adventure/plant_art/adventure_garlic_promotion_art.gd")
## 叶子保护伞的转职叶色沿用七片原生动画分件。
const UmbrellaLeafArt = preload("res://scripts/adventure/plant_art/adventure_umbrella_leaf_promotion_art.gd")
## 西瓜投手卡面按冻结转数装配黑白墨镜和礼帽。
const MelonPultArt = preload("res://scripts/adventure/plant_art/adventure_melon_pult_promotion_art.gd")
## 回旋镖射手的静态小像按转数挑选一顶帽子。
const BloomerangArt = preload("res://scripts/adventure/plant_art/adventure_bloomerang_promotion_art.gd")
## 石楠花卡片小像与实战共用花瓣色标。
const HeathSeekerArt = preload("res://scripts/adventure/plant_art/adventure_heath_seeker_promotion_art.gd")
## 蒲公英卡面使用与实战相同的居家配饰裁片。
const DandelionArt = preload("res://scripts/adventure/plant_art/adventure_dandelion_promotion_art.gd")
## 火龙草卡面使用实战同款度假配饰。
const SnapdragonArt = preload("res://scripts/adventure/plant_art/adventure_snapdragon_promotion_art.gd")
## 向日葵转职的分层卡面资源。
const SunflowerArt = preload("res://scripts/adventure/plant_art/adventure_sunflower_promotion_art.gd")
## 阳光菇卡面的菌盖转职配色。
const SunShroomArt = preload("res://scripts/adventure/plant_art/adventure_sun_shroom_promotion_art.gd")
## 闪电芦苇转职的统一配色。
const ReedArt = preload("res://scripts/adventure/plant_art/adventure_lightning_reed_promotion_art.gd")
## 电能豌豆复用闪电芦苇色表，卡面与出战特效按同一转职次数换色。
const ElectricPeaArt = preload("res://scripts/adventure/plant_art/adventure_electric_peashooter_promotion_art.gd")

## 每个稳定物种身份只登记一次。静态、动态图鉴不再维护两份分派表。
const ADAPTERS: Dictionary = {
	PeaArt.PLANT_TYPE: PeaArt,
	PeaArt.REPEATER_TYPE: PeaArt,
	PeaArt.SPLIT_PEA_TYPE: PeaArt,
	FruitArt.CHERRY_TYPE: FruitArt,
	FruitArt.JALAPENO_TYPE: FruitArt,
	WallnutArt.PLANT_TYPE: WallnutArt,
	PotatoArt.PLANT_TYPE: PotatoArt,
	SnowPeaArt.PLANT_TYPE: SnowPeaArt,
	PuffArt.PLANT_TYPE: PuffArt,
	FumeArt.PLANT_TYPE: FumeArt,
	GraveArt.PLANT_TYPE: GraveArt,
	HypnoArt.PLANT_TYPE: HypnoArt,
	ChomperArt.PLANT_TYPE: ChomperArt,
	ScaredyArt.PLANT_TYPE: ScaredyArt,
	IceShroomArt.PLANT_TYPE: IceShroomArt,
	DoomShroomArt.PLANT_TYPE: DoomShroomArt,
	LilyPadArt.PLANT_TYPE: LilyPadArt,
	SquashArt.PLANT_TYPE: SquashArt,
	ThreepeaterArt.PLANT_TYPE: ThreepeaterArt,
	TanglekelpArt.PLANT_TYPE: TanglekelpArt,
	CaltropArt.PLANT_TYPE: CaltropArt,
	TorchwoodArt.PLANT_TYPE: TorchwoodArt,
	TallnutArt.PLANT_TYPE: TallnutArt,
	PlanternArt.PLANT_TYPE: PlanternArt,
	CactusArt.PLANT_TYPE: CactusArt,
	BloverArt.PLANT_TYPE: BloverArt,
	StarfruitArt.PLANT_TYPE: StarfruitArt,
	PumpkinArt.PLANT_TYPE: PumpkinArt,
	MagnetShroomArt.PLANT_TYPE: MagnetShroomArt,
	CabbagePultArt.PLANT_TYPE: CabbagePultArt,
	CornPultArt.PLANT_TYPE: CornPultArt,
	CoffeeBeanArt.PLANT_TYPE: CoffeeBeanArt,
	GarlicArt.PLANT_TYPE: GarlicArt,
	UmbrellaLeafArt.PLANT_TYPE: UmbrellaLeafArt,
	MelonPultArt.PLANT_TYPE: MelonPultArt,
	BloomerangArt.PLANT_TYPE: BloomerangArt,
	HeathSeekerArt.PLANT_TYPE: HeathSeekerArt,
	DandelionArt.PLANT_TYPE: DandelionArt,
	SnapdragonArt.PLANT_TYPE: SnapdragonArt,
	SunflowerArt.SUNFLOWER_TYPE: SunflowerArt,
	SunShroomArt.PLANT_TYPE: SunShroomArt,
	ReedArt.PLANT_TYPE: ReedArt,
	ElectricPeaArt.PLANT_TYPE: ElectricPeaArt,
}

## 返回 [param species] 的静态外观；未定义的物种保留原图。
static func apply_preview(preview: Node2D, species: int, rank: int) -> bool:
	if not ADAPTERS.has(species):
		return true
	var adapter: GDScript = ADAPTERS[species] # 物种适配器本身不持有角色实例。
	if adapter == FruitArt:
		return FruitArt.apply_to_preview(preview, species, rank)
	return adapter.apply_to_preview(preview, rank)


## 返回 [param species] 的动态装配结果，专用挂点逻辑仍由物种适配器所有。
static func apply_body(body: Node2D, species: int, rank: int) -> bool:
	if not ADAPTERS.has(species):
		return true
	var adapter: GDScript = ADAPTERS[species] # 共享唯一物种注册表。
	if adapter == FruitArt:
		return FruitArt.apply_to_body(body, species, rank)
	if adapter == PeaArt:
		return PeaArt.apply_to_body(body, rank, species == PeaArt.SPLIT_PEA_TYPE)
	return adapter.apply_to_body(body, rank)
