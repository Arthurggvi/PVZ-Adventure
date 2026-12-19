## 实物接触声只占当前房间的声部，声音和流资源随该房间一起释放。
extends RefCounted

## 当前房间按需装入的短拟音目录。
const ROOT := "res://assets/rift/ui/commerce/sfx/"
## 同一件工具在两种淬质对象上使用同一组破壳声。
const FILES := {"buy":"purchase","upgrade":"hammer","fusion":"fusion","enchant":"inset","extract":"extract","upgrade_book":"quality","upgrade_affix":"quality","reroll":"ratchet","collect_card":"receive","collect_book":"receive"}
## 事件层按材性选择短拟音，接触时刻由工具自身派发。
const EVENTS := {"stamp_locate":"locate","spring_load":"spring","stamp_impact":"stamp","bed_thud":"bed","lever_return":"lever","ammo_return":"ammo","roller_start":"roller_start","roller_feed":"roller_feed","tail_slap":"tail_slap","star_seat":"star_seat","edge_seal":"edge_seal","clasp_open":"clasp_open","paper_peel":"paper_peel","plate_slide":"plate_slide","latch_first":"latch_first","latch_second":"latch_second","book_collect":"book_collect","wedge_scrape":"wedge","tension":"tension","jaw_release":"release","transfer_rub":"transfer","page_settle":"page","clasp_close":"clasp_close","frame_clamp":"frame_clamp","hardware_feed":"hardware_feed","hardware_seat":"hardware_seat","foil_tension":"foil_tension","hot_roll":"hot_roll","foil_peel":"foil_peel","frame_release":"frame_release","paper_feed":"paper_feed","brake_large":"brake_large","brake_small":"brake_small","ink_roll":"ink_roll","proof_drop":"proof_drop","button":"button"}
## 同一批实物短音调出导轨的解锁、摩擦与锁块两层声；不增加常驻音频资源。
const RAIL := {"rail_release":"lever", "rail_slide":"plate_slide", "rail_dock":"latch_first", "rail_lock":"latch_second", "rail_body":"bed"}
## 接触声的相对电平。保留较轻的摩擦前奏，把听感重点留给锁扣、脱片与落锤。
const ACCENT_DB := {"button":3.2, "rail_release":2.1, "rail_slide":1.2, "rail_dock":1.3, "rail_lock":3.6, "rail_body":1.9,
	"stamp_impact":2.4, "bed_thud":1.6, "roller_feed":1.8, "tail_slap":2.4, "star_seat":2.2, "edge_seal":2.1,
	"latch_first":1.2, "latch_second":3.0, "jaw_release":2.5, "frame_clamp":1.5, "hot_roll":2.6,
	"hardware_seat":2.3, "brake_large":2.9, "brake_small":1.9, "proof_drop":2.5}
## 改变播放速度让同段素材有真实的机座轻重区别。
const PITCH := {"rail_release":1.14, "rail_slide":1.14, "rail_dock":1.26, "rail_lock":1.04, "rail_body":.85, "collect_book":.86, "collect_card":1.10}
## 当前工作间按需装入的分层机械、金属、纸与皮革短音。
const EVENT_ROOT := "res://assets/rift/ui/commerce/v3/sfx/"
## 至多四个短声部可重叠，主击、机座和材料可以错时衔接。
const LIMIT := 4
## 声部归属与发声时间戳，单位为毫秒。
const STARTED := &"rift_foley_started"
## 识别同一时间片内重复投递的声音。
const MATERIAL := &"rift_foley_material"
## 铁匠房的独立短音缓存和限额声部，房间释放时一起回收。
const PREPARED := &"rift_foley_prepared"

## [param host] 本房专用节点。复用已导入的短拟音，首次碰撞也不需要同步取声或建播放器。
static func prepare_forge(host: Node) -> void:
	var clips: Dictionary = {} # 铁匠局部的压缩音频，轨道与加工共享文件身份。
	for file: String in EVENTS.values(): # 工序用到的现成短声在房间布置时留一份。
		if not clips.has(file): clips[file] = load(EVENT_ROOT + file + ".ogg") as AudioStream
	host.set_meta(PREPARED, clips)
	for i: int in LIMIT: # 声音播放中也只占四条本地声部。
		var voice := AudioStreamPlayer.new() # 静止时也留作下一下的起音，无需再次挂节点。
		voice.bus = &"SFX"
		voice.set_meta(STARTED, -1)
		host.add_child(voice)

## [param host] 为房间的局部动作节点，[param action] 事件身份，[param intensity] 接触力度；到击点才发声。
static func contact(host: Node, action: String, intensity: float=1.0) -> void:
	if not is_instance_valid(host) or not host.is_inside_tree():
		return
	var recent: bool = EVENTS.has(action) or RAIL.has(action) # 已有的实物声走当代拟音目录。
	var file: String = str(RAIL.get(action, EVENTS.get(action, FILES.get(action, "")))) # 仅允许房间白名单夹具音。
	if file.is_empty(): return
	var now := Time.get_ticks_msec() # 只合并低于听觉分辨间隔的同类重复。
	var bank: Dictionary = host.get_meta(PREPARED, {}) # 商店等调用方仍可临时发声。
	var idle: AudioStreamPlayer # 预分配的空位总是优先使用。
	var oldest: AudioStreamPlayer # 声部满了先替换余下的最长尾音。
	var occupied: int = 0 # 未准备声部的调用方也使用同一上限。
	for child: Node in host.get_children(): # 其他房间和通用界面音量不受占用影响。
		if not child is AudioStreamPlayer or not child.has_meta(STARTED) or child.is_queued_for_deletion():
			continue
		var player := child as AudioStreamPlayer # 可在超过预算时重新分配的声部。
		if not player.playing:
			if idle == null and not bank.is_empty(): idle = player
			continue
		if player.get_meta(MATERIAL, "") == file and now - int(player.get_meta(STARTED)) < 32:
			return
		occupied += 1
		if oldest == null or int(player.get_meta(STARTED)) < int(oldest.get_meta(STARTED)): oldest = player
	var resource: AudioStream = bank.get(file) if recent else null # 已准备的接触声通过缓存直接取用。
	if resource == null: resource = load((EVENT_ROOT if recent else ROOT) + file + ".ogg") as AudioStream
	if resource == null:
		return
	var voice: AudioStreamPlayer = idle # 优先使用本房空位，再考虑补临时声音或回收最早一条。
	if voice == null and occupied < LIMIT:
		voice = AudioStreamPlayer.new()
		voice.bus = &"SFX"
		host.add_child(voice)
		voice.finished.connect(voice.queue_free)
	elif voice == null:
		voice = oldest
		voice.stop()
	voice.set_meta(STARTED, now)
	voice.set_meta(MATERIAL, file)
	voice.volume_db = (-3.2 if recent else -4.5) + float(ACCENT_DB.get(action, 0.0)) + linear_to_db(clampf(intensity, .05, 1.5))
	voice.pitch_scale = float(PITCH.get(action, 1.0))
	voice.stream = resource
	voice.play()
	if action in ["stamp_impact", "upgrade"] and SoundManager.owns_rift_music():
		SoundManager.rift_music.impact()
