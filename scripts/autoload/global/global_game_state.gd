extends Node
class_name GlobalGameState

const DEFAULT_COIN_VALUE: int = 0
const DEFAULT_CURR_ALL_LEVEL_STATE_DATA: Dictionary = {}
"""
## 一个关卡的游戏状态的例子
var curr_one_level_state_data:Dictionary = {
	"IsSuccess":false,
	"IsHaveMultiRoundSaveGameData":false,
	"CurrGameRound":1
}
"""
signal coin_value_changed(new_value: int)

var coin_value: int = DEFAULT_COIN_VALUE:
	set(value):
		coin_value = value
		coin_value_changed.emit(coin_value)

var curr_all_level_state_data: Dictionary = DEFAULT_CURR_ALL_LEVEL_STATE_DATA.duplicate(true)
## 上次出战卡片的身份引用，按卡槽顺序保存；不含价格、冷却等运行状态。
var selected_cards: Array[ResourceCardReference] = []
## 玩家冒险库存、卡 UID、地区进度的唯一运行态；与原版选卡模板隔离。
var adventure_state: AdventureState = AdventureState.new()
## 独立乱流持久快照；全局仅保存纯 JSON，不加载模式脚本或资源。
var rift_checkpoint: Dictionary = {}
## Independent ladder snapshot; pure JSON, no mode resources retained.
var ladder_checkpoint: Dictionary = {}
## 每日试炼纯 JSON 快照；不持有任何模式资源。
var daily_trial_checkpoint: Dictionary = {}
## 家园纯 JSON 快照；仅当前档案拥有，不保留三维资源。
var home_checkpoint: Dictionary = {}

## 当前可用僵王角色，普通选卡按此列表筛选；默认包含博士，不受关卡自动出场配置影响。
var curr_zombie_boss: Array[CharacterRegistry.ZombieBossType] = [
	CharacterRegistry.ZombieBossType.ZB001Doctor,
]

var curr_plant :Array[CharacterRegistry.PlantType]= [
	CharacterRegistry.PlantType.P001PeaShooterSingle,
	CharacterRegistry.PlantType.P002SunFlower,
	CharacterRegistry.PlantType.P003CherryBomb,
	CharacterRegistry.PlantType.P004WallNut,
	CharacterRegistry.PlantType.P005PotatoMine,
	CharacterRegistry.PlantType.P006SnowPea,
	CharacterRegistry.PlantType.P007Chomper,
	CharacterRegistry.PlantType.P008PeaShooterDouble,
	CharacterRegistry.PlantType.P009PuffShroom,
	CharacterRegistry.PlantType.P010SunShroom,
	CharacterRegistry.PlantType.P011FumeShroom,
	CharacterRegistry.PlantType.P012GraveBuster,
	CharacterRegistry.PlantType.P013HypnoShroom,
	CharacterRegistry.PlantType.P014ScaredyShroom,
	CharacterRegistry.PlantType.P015IceShroom,
	CharacterRegistry.PlantType.P016DoomShroom,
	CharacterRegistry.PlantType.P017LilyPad,
	CharacterRegistry.PlantType.P018Squash,
	CharacterRegistry.PlantType.P019ThreePeater,
	CharacterRegistry.PlantType.P020TangleKelp,
	CharacterRegistry.PlantType.P021Jalapeno,
	CharacterRegistry.PlantType.P022Caltrop,
	CharacterRegistry.PlantType.P023TorchWood,
	CharacterRegistry.PlantType.P024TallNut,
	CharacterRegistry.PlantType.P025SeaShroom,
	CharacterRegistry.PlantType.P026Plantern,
	CharacterRegistry.PlantType.P027Cactus,
	CharacterRegistry.PlantType.P028Blover,
	CharacterRegistry.PlantType.P029SplitPea,
	CharacterRegistry.PlantType.P030StarFruit,
	CharacterRegistry.PlantType.P031Pumpkin,
	CharacterRegistry.PlantType.P032MagnetShroom,
	CharacterRegistry.PlantType.P033CabbagePult,
	CharacterRegistry.PlantType.P034FlowerPot,
	CharacterRegistry.PlantType.P035CornPult,
	CharacterRegistry.PlantType.P036CoffeeBean,
	CharacterRegistry.PlantType.P037Garlic,
	CharacterRegistry.PlantType.P038UmbrellaLeaf,
	CharacterRegistry.PlantType.P039MariGold,
	CharacterRegistry.PlantType.P040MelonPult,
	CharacterRegistry.PlantType.P041GatlingPea,
	CharacterRegistry.PlantType.P042TwinSunFlower,
	CharacterRegistry.PlantType.P043GloomShroom,
	CharacterRegistry.PlantType.P044Cattail,
	CharacterRegistry.PlantType.P045WinterMelon,
	CharacterRegistry.PlantType.P046GoldMagnet,
	CharacterRegistry.PlantType.P047SpikeRock,
	CharacterRegistry.PlantType.P048CobCannon,
	CharacterRegistry.PlantType.P050LightningReed,
	CharacterRegistry.PlantType.P051Bloomerang,
	CharacterRegistry.PlantType.P052ElectricPeashooter,
	CharacterRegistry.PlantType.P053HeathSeeker,
	CharacterRegistry.PlantType.P054Dandelion,
	CharacterRegistry.PlantType.P055Snapdragon,
	CharacterRegistry.PlantType.P056Citron,
	CharacterRegistry.PlantType.P057MagicShroom,
	CharacterRegistry.PlantType.P058Pamegranate,
	CharacterRegistry.PlantType.P059PepperPult,
	CharacterRegistry.PlantType.P060GoldBloom,
	CharacterRegistry.PlantType.P061TurkeyPult,
	CharacterRegistry.PlantType.P062Sapfling,
	CharacterRegistry.PlantType.P063AppleMortar,
	CharacterRegistry.PlantType.P064Pokra,
	CharacterRegistry.PlantType.P065ThymeWarp,
	CharacterRegistry.PlantType.P1001WallNutBowling,
]

var curr_zombie :Array[CharacterRegistry.ZombieType]= [
	CharacterRegistry.ZombieType.Z001Norm,
	CharacterRegistry.ZombieType.Z002Flag,
	CharacterRegistry.ZombieType.Z003Cone,
	CharacterRegistry.ZombieType.Z004PoleVaulter,
	CharacterRegistry.ZombieType.Z005Bucket,
	CharacterRegistry.ZombieType.Z006Paper,
	CharacterRegistry.ZombieType.Z007ScreenDoor,
	CharacterRegistry.ZombieType.Z008Football,
	CharacterRegistry.ZombieType.Z009Jackson,
	CharacterRegistry.ZombieType.Z010Dancer,
	CharacterRegistry.ZombieType.Z011Duckytube,
	CharacterRegistry.ZombieType.Z012Snorkle,
	CharacterRegistry.ZombieType.Z013Zamboni,
	CharacterRegistry.ZombieType.Z014Bobsled,
	CharacterRegistry.ZombieType.Z015Dolphinrider,
	CharacterRegistry.ZombieType.Z016Jackbox,
	CharacterRegistry.ZombieType.Z017Balloon,
	CharacterRegistry.ZombieType.Z018Digger,
	CharacterRegistry.ZombieType.Z019Pogo,
	CharacterRegistry.ZombieType.Z020Yeti,
	CharacterRegistry.ZombieType.Z021Bungi,
	CharacterRegistry.ZombieType.Z022Ladder,
	CharacterRegistry.ZombieType.Z023Catapult,
	CharacterRegistry.ZombieType.Z024Gargantuar,
	CharacterRegistry.ZombieType.Z025Imp,
	#CharacterRegistry.ZombieType.Z1001BobsledSingle,
]
