extends Node
## 回归探针：菜单三态 + 关卡音乐路由（第一周目不变 / 第二周目新规则）。
##   godot --headless --path . res://tools/menu_music_probe.tscn
##
## 守的是这几条：
##   1. 一周目：初见 stiilCalm（-15 dB）、第一关五颗音符点完只播本关曲
##      SweetTime（不重播 stiilCalm）、关卡默认 SweetTime 跨关连续、
##      「躺下看云」收尾只撤环境层、结束菜单与结尾关同一首（-10 dB）。
##   2. 二周目主界面（SECOND）沿用一周目「宣布家属死亡」那页的 Wane，
##      MissDream 只留给第一关发条拧好之后；从结局页点回菜单时是同一条流
##      连续播放（不换流、不从头播、不启用副声道）。
##   3. 二周目第一关 env_ng_ward 开场 music_db = -60：连主界面带过来的 Wane
##      一起收干净；发条拧好之后才从第一个音起 MissDream（-12 dB，
##      与一周目「放风筝」env_kite_sky 同档；素材已按 SweetTime 的 RMS 归一）。
##      第二关 env_ng_fall 指同一条流、同档电平，连续播不换曲；
##      第三关 env_ng_rescue_v2 才收掉它（详见 tools/ng_music_probe.tscn）。
##   4. 从别的曲子（关卡 / 读档）进二态菜单也照样落到 Wane，走交叉淡化。
##   5. 三态菜单播结尾关《Just a sweet dream》同一首（env_ng_ending 的
##      music_path）；从结尾关直接落进三态菜单时是同一条流连续播放；
##      点「开始陪护」回一态时换成 stiilCalm 且从第一个音起。

const STILL_CALM := "res://assets/audio/bgm_stiilcalm.wav"
const MISS_DREAM := "res://assets/audio/bgm_missdream.wav"
const WANE := "res://assets/audio/bgm_wane.wav"
const ENDING_SONG := "res://assets/audio/bgm_ending_sweetdream.wav"
const NG_WARD_ENV := "res://resources/environments_ng/env_ng_ward.tres"
const NG_ENDING_ENV := "res://resources/environments_ng/env_ng_ending.tres"
const MENU_MUSIC_DB := -15.0
const LATE_MUSIC_DB := -10.0
const THEME_DB := -14.0
const KITCHEN_DB := -16.0
## 与一周目「放风筝」env_kite_sky.music_db 对齐；两份素材 RMS 已归一
const NG_THEME_DB := -12.0
const TOL := 0.6

var _fail: int = 0
var _music: AudioStreamPlayer = null
var _music_fade: AudioStreamPlayer = null
var _still: AudioStream = null
var _miss: AudioStream = null
var _wane: AudioStream = null
var _sweet: AudioStream = null
var _ending: AudioStream = null


func _ready() -> void:
	await get_tree().process_frame
	print("=== 菜单 / 关卡音乐路由回归探针 ===")
	_music = AudioDirector.get("_music") as AudioStreamPlayer
	_music_fade = AudioDirector.get("_music_fade") as AudioStreamPlayer
	_still = AudioDirector.get("_menu_music") as AudioStream
	_miss = AudioDirector.get("_ng_theme_music") as AudioStream
	_wane = AudioDirector.get("_wane") as AudioStream
	_sweet = AudioDirector.get("_music_default") as AudioStream
	_ending = AudioDirector.get("_menu_late_music") as AudioStream
	_check("副声道与四条曲子都加载成功",
			_music != null and _music_fade != null and _still != null
					and _miss != null and _wane != null and _sweet != null
					and _ending != null)
	_check("三态菜单曲 = 结尾关那首", _ending != null
			and _ending.resource_path == ENDING_SONG)
	for p in [STILL_CALM, MISS_DREAM, WANE, ENDING_SONG]:
		_check("音轨已被导入：" + p, ResourceLoader.exists(p))
	print("  INFO  当前菜单态 stage = ", MenuState.stage())

	# ① 一周目开始界面
	AudioDirector.enter_menu(MenuState.FIRST)
	await _settle(2.3)
	_check("一周目菜单播 stiilCalm", _music.stream == _still)
	_check("一周目菜单电平 ≈ -15 dB", _near(AudioDirector.music_db(), MENU_MUSIC_DB),
			"实测 %.1f dB" % AudioDirector.music_db())

	# ② 进第一关（env_room.music_db = -60：静音开场，只有五个单音）。
	#    _stop_music() 是一周目既有的「只 stop、不清 stream」语义，所以这里
	#    不换曲，仍留着菜单那条流。起曲时由 ③ 明确换到本关曲，绝不能把这条
	#    主界面流重播出来 —— 各进场组合另见 tools/mem04_music_probe.tscn。
	var env_room := load("res://resources/environments/env_room.tres") as EnvironmentState
	AudioDirector.apply_environment(env_room)
	_check("进关沿用进场那条流（music_db=-60 的既有语义）",
			_music.stream == _still)
	await _settle(2.3)
	_check("第一关开场静音", AudioDirector.music_db() <= -55.0,
			"实测 %.1f dB" % AudioDirector.music_db())

	# ③ 五颗音符点完，本关曲（env_room.music_path = SweetTime）从第一个音淡入。
	#    真实调用点是 interact_melody.gd::_start_theme() → start_level_music()。
	#    这里不能再用 restart_music()：那只重播声道里留下的 stiilCalm（主界面曲）。
	AudioDirector.start_level_music(THEME_DB, 0.3)
	_check("点完音符换成 SweetTime，没有重播主界面曲", _music.stream == _sweet)
	_check("本关曲从第一个音起", _music.get_playback_position() < 1.0,
			"位置 %.2f s" % _music.get_playback_position())
	await _settle(0.5)
	_check("本关曲停在 -14 dB", _near(AudioDirector.music_db(), THEME_DB),
			"实测 %.1f dB" % AudioDirector.music_db())

	# ④ 第一关 → 第二关：这一关显式指向 SweetTime，按自己的电平淡入
	var env_kitchen := load("res://resources/environments/env_kitchen.tres") as EnvironmentState
	AudioDirector.apply_environment(env_kitchen)
	_check("第二关换成 SweetTime", _music.stream == _sweet)
	await _settle(2.1)
	_check("第二关落在 -16 dB", _near(AudioDirector.music_db(), KITCHEN_DB),
			"实测 %.1f dB" % AudioDirector.music_db())

	# ⑤ 云盖满收尾：只撤环境层，主旋律原地不动
	AudioDirector.keep_music_tail(0.2)
	await _settle(0.4)
	_check("收尾仍是 SweetTime", _music.stream == _sweet)
	_check("收尾不改主旋律电平", _near(AudioDirector.music_db(), KITCHEN_DB),
			"实测 %.1f dB" % AudioDirector.music_db())

	# ⑥ 一周目结局页（宣布家属死亡）：全静之后 Wane 淡入，点一下回二态菜单。
	#    这是「从第一周目连续进入第二周目」的那条路 —— 同一条流不许断。
	AudioDirector.silence_all(0.2)
	await _settle(0.3)
	AudioDirector.play_wane()
	# 真实结局页在「点一下回菜单」之前要等十来秒，Wane 的 4s 淡入早就走完了。
	# 这里也等它走完，才测得到「连续播放」该有的 -15 dB。
	await _settle(4.3)
	_check("结局页播 Wane", _music.stream == _wane and _music.playing)
	var pos_before := _music.get_playback_position()
	AudioDirector.enter_menu(MenuState.SECOND)
	await _settle(0.4)
	_check("二态菜单仍是同一条 Wane（没换成 MissDream）", _music.stream == _wane)
	_check("连续播放：位置继续往前走，没有归零",
			_music.get_playback_position() > pos_before + 0.2,
			"%.2f → %.2f" % [pos_before, _music.get_playback_position()])
	_check("连续播放：没有启用交叉淡化副声道", not _music_fade.playing)
	await _settle(2.1)
	_check("二态菜单电平 ≈ -15 dB", _near(AudioDirector.music_db(), MENU_MUSIC_DB),
			"实测 %.1f dB" % AudioDirector.music_db())
	_check("点「开始陪护」之前 Wane 还在响", _music.playing)

	# ⑦ 点「开始陪护」进二周目第一关：env_ng_ward 的 music_db=-60，
	#    主界面带过来的 Wane 必须一起收掉，发条拧好之前一点音乐都不留。
	var env_ward := load(NG_WARD_ENV) as EnvironmentState
	_check("env_ng_ward 开场 music_db = -60", env_ward != null
			and env_ward.music_db <= -59.5,
			"实测 %.1f" % (env_ward.music_db if env_ward != null else 999.0))
	AudioDirector.apply_environment(env_ward)
	await _settle(1.6)
	_check("第一关开场不继承主界面音乐（已全静）",
			AudioDirector.music_db() <= -55.0 and not _music.playing,
			"实测 %.1f dB / playing=%s" % [AudioDirector.music_db(), _music.playing])

	# ⑧ 发条拧好那一拍才起 MissDream（真实调用点在 interact_ng_musicbox.gd，
	#    这里直接验 AudioDirector 收到的参数与结果）
	AudioDirector.play_music(AudioDirector.NG_THEME_MUSIC_PATH, NG_THEME_DB, 0.3)
	await _settle(0.5)
	_check("发条后换成 MissDream", _music.stream == _miss)
	_check("MissDream 电平 ≈ -12 dB（与放风筝关同档）",
			_near(AudioDirector.music_db(), NG_THEME_DB),
			"实测 %.1f dB" % AudioDirector.music_db())

	# ⑨ 其它方式进二态菜单（读档 / 从关卡退回）：从别的曲子交叉淡化送到 Wane
	AudioDirector.enter_menu(MenuState.FIRST)
	_check("换曲时旧曲子挪进副声道（不硬切）",
			_music_fade.stream == _miss and _music_fade.playing)
	await _settle(2.3)
	_check("一周目初见菜单仍是 stiilCalm", _music.stream == _still)
	AudioDirector.enter_menu(MenuState.SECOND)
	_check("从 stiilCalm 进二态菜单走交叉淡化",
			_music_fade.stream == _still and _music_fade.playing)
	await _settle(2.3)
	_check("任何入口的二态菜单都播 Wane", _music.stream == _wane)
	_check("二态菜单电平 ≈ -15 dB", _near(AudioDirector.music_db(), MENU_MUSIC_DB),
			"实测 %.1f dB" % AudioDirector.music_db())

	# ⑩ 全篇结束的菜单：与结尾关同一首《Just a sweet dream》。
	#    从别的曲子进来（此刻是 Wane）走交叉淡化、落到结尾关同档的 -10 dB。
	AudioDirector.enter_menu(MenuState.THIRD)
	_check("Wane 退场也走副声道", _music_fade.stream == _wane)
	await _settle(2.3)
	_check("结束菜单播结尾关同一首", _music.stream == _ending)
	_check("结束菜单电平 ≈ -10 dB", _near(AudioDirector.music_db(), LATE_MUSIC_DB),
			"实测 %.1f dB" % AudioDirector.music_db())
	await _settle(1.5)
	_check("副声道沉到全静并腾空", not _music_fade.playing and _music_fade.stream == null)

	# ⑪ 结尾关 → 三态菜单：同一条流连续播放（不换流、位置不归零、不动副声道）。
	#    env_ng_ending 与三态菜单指同一条文件，apply_environment 只会早退。
	#    先等 env 那条 3 秒淡入走完：真实流程里结尾关要演好几分钟才回菜单，
	#    探针压缩了时间，不等完会让旧淡入与 ⑫ 的新淡入打架（音量 -10 残留）。
	var env_ending := load(NG_ENDING_ENV) as EnvironmentState
	AudioDirector.apply_environment(env_ending)
	await _settle(3.2)
	_check("结尾关播的就是三态菜单那首", _music.stream == _ending and _music.playing)
	var pos_end := _music.get_playback_position()
	AudioDirector.enter_menu(MenuState.THIRD)
	await _settle(0.4)
	_check("落进三态菜单仍是同一条流", _music.stream == _ending)
	_check("连续播放：位置继续往前走，没有归零",
			_music.get_playback_position() > pos_end + 0.2,
			"%.2f → %.2f" % [pos_end, _music.get_playback_position()])
	_check("连续播放：没有启用交叉淡化副声道", not _music_fade.playing)
	_check("电平留在结尾关的 -10 dB", _near(AudioDirector.music_db(), LATE_MUSIC_DB),
			"实测 %.1f dB" % AudioDirector.music_db())

	# ⑫ 三态点「开始陪护」回一态（_begin_accompany 里那次 enter_menu(FIRST)）：
	#    结尾曲进副声道送走，stiilCalm 从第一个音起，落到 -15 dB。
	AudioDirector.enter_menu(MenuState.FIRST)
	_check("回一态：结尾曲进副声道（不硬切）",
			_music_fade.stream == _ending and _music_fade.playing)
	_check("回一态：换成 stiilCalm 且从头播",
			_music.stream == _still and _music.get_playback_position() < 1.0,
			"位置 %.2f s" % _music.get_playback_position())
	await _settle(2.3)
	_check("一态菜单电平 ≈ -15 dB", _near(AudioDirector.music_db(), MENU_MUSIC_DB),
			"实测 %.1f dB" % AudioDirector.music_db())

	print("")
	print("================ 结果 ================")
	print("菜单 / 关卡音乐路由全部通过。" if _fail == 0 else "失败 %d 条" % _fail)
	get_tree().quit(0 if _fail == 0 else 1)


func _near(got: float, want: float) -> bool:
	return absf(got - want) <= TOL


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("  PASS  ", label, "  ", detail)
	else:
		_fail += 1
		print("  FAIL  ", label, "  ", detail)


func _settle(sec: float) -> void:
	await get_tree().create_timer(sec).timeout
