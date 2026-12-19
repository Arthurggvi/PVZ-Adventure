## 乔死亡演出的临时混音。通过独立增益压低伴奏，终场由炉膛战局接过曲尾。
extends RefCounted

## 主爆后几秒进入真正的静音，此后仍播放死亡专轨的原生余响。
const FADE_END := 3.60

## 当前演出加到各总线的效果，退场只移除原实例。
var effects: Dictionary = {}
## 终场发起时的战场，避免晚到的音频操作影响菜单或下一场。
var battle: MainGameManager
## 与阶段一同区分同一战场节点的后续挑战。
var round_id: int
## 登记轮次时的冒险阶段。
var phase: StagePhaseDefinition
## 每段音乐只在淡出完成时交接一次。
var handed_off := false

## [param furnace] 是当前战场已有的炉膛导演。独立挂接环境与音乐增益，保留玩家各项音量。
func bind(furnace: Node) -> void:
	battle = furnace.get_parent() as MainGameManager
	if is_instance_valid(battle):
		round_id = battle.curr_game_round
		phase = AdventureSession.get_active_phase(battle.game_para)
	var buses: Array[StringName] = [&"BGM", furnace.call("boss_environment_audio_bus")] # 只处理伴奏与炉膛自身的环境声。
	for bus: StringName in buses: # 跳过没有独占环境总线的场景。
		if bus in [&"SFX", &"Master", &""] or effects.has(bus):
			continue
		var index := AudioServer.get_bus_index(bus) # 总线有效时才安装自己的效果。
		if index < 0:
			continue
		var gain := AudioEffectAmplify.new() # 只在这一次死亡演出内持有。
		gain.volume_db = 0.
		AudioServer.add_bus_effect(index, gain)
		effects[bus] = gain

## [param q] 为和原生音轨同步的演出采样。最后一次屏息以后持续退音，局部死亡照旧恢复到续战音量。
func sample(q: Dictionary) -> void:
	var t: float = q.t # 演出秒数。
	var age: float = q.age # 相对主爆的秒数。
	var terminal_end := bool(q.final) and bool(q.get("terminal_end", false)) # 须由导演确认本轮真实终场，演出长短本身不决定断乐。
	var music: float = (8.+8.*float(q.pressure))*smoothstep(.15,float(q.command)+.6,t) # 伴奏避让量，正 dB。
	if not q.final:
		music *= .64
	music += 26.*float(q.hush)+4.*float(q.jet)
	var ambience: float = 5.*float(q.pressure)+29.*float(q.hush)+5.*smoothstep(0.,.2,age) # 炉膛环境的避让量。
	if terminal_end:
		# 最后一次屏息已经压低伴奏；在爆炸瞬态上维持这个底线，让尾响独自收住。
		var breath := smoothstep(-.60,-.16,age) # 主爆前闭合的音量底线。
		var tail := smoothstep(-.04,FADE_END,age) # 主爆余音之下自然退到近乎不可闻。
		music = maxf(music, 43.*breath+37.*tail)
		ambience = maxf(ambience, 35.*breath+45.*tail)
	elif q.final:
		# 中途召出的乔也可演完全长版本，续战所用的两条总线均平滑归还。
		var recovery := 1.-smoothstep(3.2,6.7,age)
		music *= recovery
		ambience *= recovery
	else:
		music *= 1.-smoothstep(3.2,5.6,age)
	apply_levels(music, ambience, terminal_end and age >= FADE_END)

## [param music] 与 [param ambience] 是两个独立的衰减量（正 dB）。[param finish] 在真终场完成不可闻淡出后按原轮接管曲尾。
func apply_levels(music: float, ambience: float, finish: bool) -> void:
	for bus: StringName in effects: # 精确控制自身的两份效果。
		var effect: AudioEffectAmplify = effects[bus] # 本次演出的增益实例。
		effect.volume_db = -music if bus == &"BGM" else -ambience
	if finish and not handed_off:
		handed_off = true
		if is_instance_valid(battle) and battle.has_method(&"finish_furnace_music"):
			battle.call(&"finish_furnace_music", round_id, phase)

## 中断、离场或正常结束都只释放自己的总线效果，战场已接过的终场静音独立于此对象。
func cleanup() -> void:
	for bus: StringName in effects: # 不影响其他角色、场景及设置面板的效果。
		var index := AudioServer.get_bus_index(bus) # 总线可能已随炉膛一起退出。
		if index < 0:
			continue
		for slot: int in range(AudioServer.get_bus_effect_count(index)-1,-1,-1): # 按资源身份移除，不依赖安装顺序。
			if AudioServer.get_bus_effect(index,slot) == effects[bus]:
				AudioServer.remove_bus_effect(index,slot)
				break
	effects.clear()
	battle = null
	phase = null
