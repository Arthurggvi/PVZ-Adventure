## 四档工艺样板。颜色只作制材参数，真实评分所选的档位同时决定框型、封边与叶印结构。
extends Resource
class_name RiftFinishProfile

## 权威档位，从普通到传说。
@export var tier:int=0
## 独立印版的键，供卡、弹药及书册复用。
@export var plate:String="cotton"
## 釉面或印刷布的主色。
@export var enamel:Color=Color("635741")
## 银线、旧铜或单叶盲压纤维的反光色。
@export var trim:Color=Color("877b63")
## 抛光断面的色温。
@export var polish:Color=Color("b8a98a")
## 纸芯或夹层侧面的截面颜色。
@export var edge:Color=Color("caba98")
## 卡坯厚度，随夹层数量增加。
@export var caliper:float=.078
## 卡片两端冲成斜切角并滚光；旧式书封与小镶片仍用圆角模。
@export var clipped_corners:bool=false
## 主装饰材料的金属度。
@export var metal:float=.05
## 釉面基材粗糙度。
@export var rough:float=.85
## 档位与资源路径对应；仅在房间访问时加载。
const EDITIONS:=["cotton","argent","violet","gilt"]
## 房间级材质资源目录。
const ROOT:="res://assets/rift/ui/commerce/v3/materials/"

## 房间首次使用后按材料名保留数值小表，不持有纹理、场景或 GPU 网格。
static var _profiles:Dictionary={}

## [param facts] 卡、书或单独嵌片的实际档位，旧版缺失时以普通工艺装裱。
static func resolve(facts:Dictionary)->RiftFinishProfile:
	var selected:int=clampi(int(facts.get("rarity",0)),0,3) # 旧展示回执缺档时使用普通。
	var edition:String=EDITIONS[selected] # 书封及嵌件沿用所属工艺的原金属色。
	if selected==3 and facts.get("kind") in ["base","projectile"]:
		edition="gilt_card"
	if not _profiles.has(edition): _profiles[edition]=load(ROOT+edition+".tres")
	return _profiles[edition]

## [param kind] 被印物品品类，[param rarity] 权威档位；返回可跨物品缓存的印版身份。
static func finish_id(kind:String,rarity:int)->String:
	return kind+"_"+str(EDITIONS[clampi(rarity,0,3)])
