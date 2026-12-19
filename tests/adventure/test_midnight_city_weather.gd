## 阶段雨势与可选表现端的回归测试，不构建城市或写入玩家存档。
extends Node

var _received: Vector2
var _errors: PackedStringArray=[]
func _check(condition: bool,message: String) -> void:
	if not condition:
		_errors.append(message)

func _ready() -> void:
	var stage:=load("res://resources/adventure/stages/midnight_city_boulevard.tres") as StageDefinition
	var normal:=AdventureStageCatalog.find_phase(stage,StagePhaseDefinition.Kind.NORMAL)
	var nightmare:=AdventureStageCatalog.find_phase(stage,StagePhaseDefinition.Kind.NIGHTMARE)
	var grave:=load("res://resources/weather/grave_downstream_nightmare_weather.tres") as WeatherSequence
	_check(normal.weather_sequence.validate().is_empty(),"invalid normal timeline")
	_check(nightmare.weather_sequence.validate().is_empty(),"invalid nightmare timeline")
	_check(normal.weather_sequence.sample(100.0).is_zero_approx(),"normal must be dry")
	var peak:=nightmare.weather_sequence.sample(100.0)
	_check(peak.x>=.60 and peak.x<=.72,"city rain must be substantial")
	_check(peak.x<grave.sample(100.0).x,"city rain must remain below grave storm")
	var director:=BattleWeatherDirector.new()
	var parent:=Node2D.new()
	add_child(parent)
	director.setup(parent,self,null,false)
	director.bind_rain_presentation(_on_strength)
	add_child(director)
	director.play_sequence(normal.weather_sequence)
	_check(_received.is_zero_approx(),"initial normal state not sent")
	director.play_sequence(nightmare.weather_sequence)
	_check(_received.x>0.0 and _received.x<peak.x,"nightmare onset missing")
	director.advance_weather(12.0)
	_check(is_equal_approx(_received.x,.64),"nightmare ramp incorrect")
	director.advance_weather(100.0)
	_check(_received.is_equal_approx(peak),"nightmare hold incorrect")
	_check(director._rain==null,"native rain duplicated by presentation injection")
	director.play_sequence(normal.weather_sequence)
	_check(_received.is_zero_approx() and director.current_strength().is_zero_approx(),"dry transition failed")
	print("MIDNIGHT_WEATHER_TEST peak=",peak," errors=",_errors)
	get_tree().quit(0 if _errors.is_empty() else 1)

func _on_strength(value: Vector2) -> void:
	_received=value
