extends RefCounted
class_name ConstLevelData

#region 游戏背景
## 游戏场景
enum GameBg {
	FrontDay,
	FrontNight,
	Pool,
	Fog,
	Roof,
	RoofNight
}

## 背景图
const GameBgPathMap: Dictionary[GameBg, String] = {
	GameBg.FrontDay: "res://assets/image/background/background1.jpg",
	GameBg.FrontNight: "res://assets/image/background/background2.jpg",
	GameBg.Pool: "res://assets/image/background/background3.jpg",
	GameBg.Fog: "res://assets/image/background/background4.jpg",
	GameBg.Roof: "res://assets/image/background/background5.jpg",
	GameBg.RoofNight: "res://assets/image/background/background6boss.jpg",
}

## Day/night pool assets: floor, surface, and the native water profile.
const PoolAssetPaths := {
	GameBg.Pool: ["res://assets/image/background/pool_base.jpg", "res://assets/image/background/pool.jpg", "res://resources/water/pool_day.tres"],
	GameBg.Fog: ["res://assets/image/background/pool_base_night.jpg", "res://assets/image/background/pool_night.jpg", "res://resources/water/pool_night.tres"],
}
const FOG_SCENE_PATH := "res://scenes/main_game_bg/fog.tscn"

## [param bg] selects the native board; [param original] enables its background texture.
## Request only the environment assets required by the incoming battle.
static func environment_paths(bg: GameBg, original: bool, fog: bool) -> PackedStringArray:
	var paths := PackedStringArray()
	if original:
		paths.append(GameBgPathMap[bg])
	if PoolAssetPaths.has(bg):
		paths.append_array(PackedStringArray(PoolAssetPaths[bg]))
	if fog:
		paths.append(FOG_SCENE_PATH)
	return paths
#endregion

#region 音乐
enum GameBGM {
	FrontDay,
	FrontNight,
	Pool,
	Fog,
	Roof,
	MiniGame,
	Boss,
	Puzzle,
}

## BGM 资源路径
const GameBGMMap: Dictionary[GameBGM, String] = {
	GameBGM.FrontDay: "res://assets/audio/BGM/front_day.mp3",
	GameBGM.FrontNight: "res://assets/audio/BGM/front_night.mp3",
	GameBGM.Pool: "res://assets/audio/BGM/pool.mp3",
	GameBGM.Fog: "res://assets/audio/BGM/fog.mp3",
	GameBGM.Roof: "res://assets/audio/BGM/roof.mp3",
	GameBGM.MiniGame: "res://assets/audio/BGM/mini_game.mp3",
	GameBGM.Boss: "res://assets/audio/BGM/boss.mp3",
	GameBGM.Puzzle: "res://assets/audio/BGM/puzzle.mp3",
}
#endregion

#region 出怪
## 出怪模式。新增模式追加在末尾，保留关卡资源中已保存的枚举编号。
enum E_MonsterMode {
	Null = 0, ## 不启动自然波次，仍可配置开战时生成的僵王
	Norm = 1, ## 正常出怪模式
	HammerZombie = 2, ## 锤僵尸出怪模式
}
#endregion

#region 卡槽
## 卡槽模式
enum E_CardMode {
	Null,
	Norm,
	ConveyorBelt,
	Coin, ## 金币卡槽(雪人du狗小游戏)
}
#endregion

#region 罐子
## 罐子的生成模式
enum E_PotMode {
	Null, ## 无
	Weight, ## 根据权重随机生成罐子
	Fixd, ## 固定生成，随机位置
}
#endregion
