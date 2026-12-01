extends Node
## 回归探针：一周目第一关「八音盒 → 五颗音符 → 奶奶选篮子」的音乐路由。
##   godot --headless --path . res://tools/mem04_music_probe.tscn
##
## 守的是这几条（用户报的缺陷）：
##   1. 进关（env_room.music_db = -60）之后八音盒保持无音乐，且沿用进场
##      那条流、不换曲（_stop_music 的既有语义，菜单探针也在守）。
##   2. 点完五颗音符只播本关曲 SweetTime（env_room.music_path），从第一个音
##      淡到 -14 dB；绝不重播主界面的 stiilCalm，也不先响几秒再误切换。
##   3. 首次进入 / 从主题界面进入 / 主题音乐还在副声道里渐弱这三条路，
##      起曲时都不留主题音乐残留、不重叠、不被进关那条延迟 stop 掐掉。
##   4. 重复点音符 / 读档补起 / 外部再喊 finish（都落到 start_level_music）
##      不重头播、不换流、不打断已经响着的本关曲。
##   5. 切到下一关「奶奶选篮子」（env_kitchen）不误切换、不从头播。
##
## 只跑 AudioDirector 这一层：进关的音频路径就是
## start_game → register_level → _apply_environment → apply_environment，
## 与真实装关完全一致，但不必拖着存档 / UI 一起跑。真实点击流程由
## tools/box_probe.tscn 负责，两边各守一半。

const ENV_ROOM := "res://resources/environments/env_room.tres"
const ENV_KITCHEN := "res://resources/environments/env_kitchen.tres"
const STILL_CALM := "res://assets/audio/bgm_stiilcalm.wav"
const SWEET_TIME := "res://assets/audio/bgm_sweettime.wav"
const MENU_DB := -15.0
const THEME_DB := -14.0
const KITCHEN_DB := -16.0
const TOL := 0.8

var _fail: int = 0
var _music: AudioStreamPlayer = null
var _fade: AudioStreamPlayer = null
var _still: AudioStream = null
var _sweet: AudioStream = null


func _ready() -> void:
	await get_tree().process_frame
	print("=== 一周目第一关音乐路由回归探针 ===")
	_music = AudioDirector.get("_music") as AudioStreamPlayer
	_fade = AudioDirector.get("_music_fade") as AudioStreamPlayer
	_still = AudioDirector.get("_menu_music") as AudioStream
	_sweet = AudioDirector.get("_music_default") as AudioStream
	_check("主声道 / 副声道 / 两条曲子都就位",
			_music != null and _fade != null and _still != null and _sweet != null)
	var env_room := load(ENV_ROOM) as EnvironmentState
	var env_kitchen := load(ENV_KITCHEN) as EnvironmentState
	_check("env_room 开场 music_db = -60", env_room != null
			and env_room.music_db <= -59.5,
			"实测 %.1f" % (env_room.music_db if env_room != null else 999.0))
	_check("env_room 指向本关曲 SweetTime", env_room != null
			and env_room.music_path == SWEET_TIME)
	_check("本关曲与默认曲是同一条流", _sweet != null
			and _sweet.resource_path == SWEET_TIME)

	# ---------------------------------------------------------------- ① 首次进入
	# 探针自己就是主场景，AudioDirector 刚 _ready：声道里是默认流、没播过菜单曲。
	AudioDirector.apply_environment(env_room)
	_check("首次进关不换曲（沿用进场那条流）", _music.stream == _sweet)
	await _settle(1.4)
	_check("八音盒开场无音乐、主声道已停",
			AudioDirector.music_db() <= -55.0 and not _music.playing,
			"实测 %.1f dB / playing=%s" % [AudioDirector.music_db(), _music.playing])
	_check("副声道没有主题音乐", not _fade.playing and _fade.stream == null)

	# 五颗音符点完那一拍：只起本关曲
	AudioDirector.start_level_music(THEME_DB, 0.3)
	_check("点完音符起的是 SweetTime，不是主界面曲",
			_music.stream == _sweet and _music.playing)
	_check("从第一个音起", _music.get_playback_position() < 1.0,
			"位置 %.2f s" % _music.get_playback_position())
	await _settle(0.5)
	_check("电平 ≈ -14 dB", _near(AudioDirector.music_db(), THEME_DB),
			"实测 %.1f dB" % AudioDirector.music_db())

	# 重复点击 / 读档补起 / 外部再喊 finish 都会再落到这个接口
	var pos_repeat := _music.get_playback_position()
	for i in 3:
		AudioDirector.start_level_music(THEME_DB, 0.3)
	await _settle(0.4)
	_check("重复起曲不换流、不重头播",
			_music.stream == _sweet and _music.get_playback_position() > pos_repeat + 0.2,
			"%.2f → %.2f" % [pos_repeat, _music.get_playback_position()])
	_check("重复起曲电平不跳变", _near(AudioDirector.music_db(), THEME_DB),
			"实测 %.1f dB" % AudioDirector.music_db())
	_check("重复起曲不带回主题音乐", _fade.stream == null and not _fade.playing)

	# 下一关「奶奶选篮子」：本来就该是同一首，不许误切换 / 从头播
	var pos_kitchen := _music.get_playback_position()
	AudioDirector.apply_environment(env_kitchen)
	_check("切到奶奶选篮子不误切换", _music.stream == _sweet)
	_check("切关不从头播", _music.get_playback_position() >= pos_kitchen,
			"%.2f → %.2f" % [pos_kitchen, _music.get_playback_position()])
	await _settle(2.2)
	_check("第二关落在 -16 dB", _near(AudioDirector.music_db(), KITCHEN_DB),
			"实测 %.1f dB" % AudioDirector.music_db())

	# ---------------------------------------------------------------- ② 从主题界面进入
	AudioDirector.enter_menu(MenuState.FIRST)
	await _settle(2.3)
	_check("主题界面播 stiilCalm 且在 -15 dB",
			_music.stream == _still and _music.playing
					and _near(AudioDirector.music_db(), MENU_DB),
			"实测 %.1f dB" % AudioDirector.music_db())
	AudioDirector.apply_environment(env_room)
	_check("从主题界面进关仍未换曲（既有语义）", _music.stream == _still)
	await _settle(1.5)
	_check("进关后主界面音乐已收干净",
			AudioDirector.music_db() <= -55.0 and not _music.playing,
			"实测 %.1f dB / playing=%s" % [AudioDirector.music_db(), _music.playing])
	AudioDirector.start_level_music(THEME_DB, 0.3)
	_check("点完音符立刻换成 SweetTime（没有数秒主题音乐）",
			_music.stream == _sweet and _music.playing)
	_check("副声道已腾空（主题音乐不重叠）",
			not _fade.playing and _fade.stream == null)
	_check("本关曲从第一个音起", _music.get_playback_position() < 1.0,
			"位置 %.2f s" % _music.get_playback_position())
	await _settle(0.5)
	_check("电平 ≈ -14 dB", _near(AudioDirector.music_db(), THEME_DB),
			"实测 %.1f dB" % AudioDirector.music_db())
	# 旧缺陷正是「先响几秒主题曲、切下一关才换掉」：数秒后仍必须只有本关曲
	await _settle(2.0)
	_check("数秒后没有误切换 / 主题音乐回来",
			_music.stream == _sweet and _near(AudioDirector.music_db(), THEME_DB)
					and not _fade.playing,
			"实测 %.1f dB" % AudioDirector.music_db())
	var pos_more := _music.get_playback_position()
	AudioDirector.start_level_music(THEME_DB, 0.3)
	await _settle(0.3)
	_check("重复点击不打断本关曲",
			_music.stream == _sweet and _music.get_playback_position() > pos_more + 0.1,
			"%.2f → %.2f" % [pos_more, _music.get_playback_position()])

	# ---------------------------------------------------------------- ③ 最紧的时间线
	# 读档恢复 / 玩家手极快：主题音乐还在副声道渐弱、进关淡出也才刚起手，
	# 这一帧就要起本关曲。三样遗留（副声道尾巴、延迟 stop、旧电平补间）
	# 必须一次性清掉，否则会重叠、被掐断、或音量被拉回 -60。
	AudioDirector.enter_menu(MenuState.THIRD)
	await _settle(0.3)
	_check("制造出正在渐弱的副声道", _fade.playing and _fade.stream != null)
	AudioDirector.apply_environment(env_room)
	AudioDirector.start_level_music(THEME_DB, 0.3)
	_check("同一帧起曲：主声道立刻是本关曲",
			_music.stream == _sweet and _music.playing)
	_check("同一帧起曲：副声道被腾空，不重叠",
			not _fade.playing and _fade.stream == null)
	_check("同一帧起曲：没被进关的延迟 stop 掐掉", _music.playing)
	await _settle(1.6)   # 越过进关那条 1.2 秒的延迟 stop 补间
	_check("延迟 stop 之后本关曲仍在响、电平正常",
			_music.playing and _near(AudioDirector.music_db(), THEME_DB),
			"实测 %.1f dB / playing=%s" % [AudioDirector.music_db(), _music.playing])
	_check("全程没有主题音乐残留",
			_music.stream == _sweet and _fade.stream == null and not _fade.playing)
	AudioDirector.apply_environment(env_kitchen)
	_check("再切奶奶选篮子仍是 SweetTime", _music.stream == _sweet)
	await _settle(2.2)
	_check("第二关落在 -16 dB", _near(AudioDirector.music_db(), KITCHEN_DB),
			"实测 %.1f dB" % AudioDirector.music_db())

	print("")
	print("================ 结果 ================")
	print("一周目第一关音乐路由全部通过。" if _fail == 0 else "失败 %d 条" % _fail)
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
