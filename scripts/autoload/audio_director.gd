extends Node
## AudioDirector（Autoload）
##
## 分层音频管理：
##   表层（梦）—— music / cicada / 全部 SFX
##   现实层（ICU）—— monitor，永远在，但几乎听不见
##
## 只对外暴露接口：进菜单、进关、播 SFX、现实层脉冲。
## 不写任何剧情判断、不认关卡、不认交互 —— 音量从 EnvironmentState 读。

## 全篇默认主旋律 = SweetTime。关卡表前两大部分都显式指向它，这一份只作兜底：
## 哪关漏配 music_path，也只会落回 SweetTime，不会把开始界面的曲子放出来。
const MUSIC_PATH := "res://assets/audio/bgm_sweettime.wav"
## 一周目（初见）开始界面专用：外部 OST stiilCalm，见 tools/convert_ost_audio.py。
## 素材已按 bgm_sweettime.wav 的 RMS 对齐，所以菜单和关卡可以共用同一档 dB。
const MENU_MUSIC_PATH := "res://assets/audio/bgm_stiilcalm.wav"
## 二周目主题曲 MissDream。外部 OST 原本是 RMS -36 dBFS 的 32bit float WAV，
## 直接拷进项目会比其他曲子轻近 19 dB；现在这份是 16bit PCM、已用
## tools/convert_ost_audio.py 归一到 bgm_sweettime.wav 的 RMS -17.4 dBFS。
## 只在二周目第一关「八音盒发条拧好」之后才起：那一关开场是全静，
## 「待入二周目」的主界面也已改用 Wane（见 enter_menu），不再用这一首。
## 从发条拧好起一路播过第二关（env_ng_fall 指同一条文件、同档 -12 dB，
## 与一周目「放风筝」env_kite_sky 同档；apply_environment 见同一流对象
## 会早退，不换曲也不从头播），到医生办公室 env_ng_office 才收 ——
## 那一镜起换成 Wane（见 WANE_PATH），病房关底医生把爸爸叫走、黑幕落下来，
## 再亮起来就是另一首了。护士站与办公室共用同一份环境，仍继续 Wane，
## 一直到第三关 env_ng_rescue_v2 的 music_db=-60 才彻底收掉，改播抢救曲。
const NG_THEME_MUSIC_PATH := "res://assets/audio/bgm_missdream.wav"
## 一周目结局页（宣布死亡那一页）专用：外部 OST Wane。峰均比偏大，转换时
## 被峰值上限顶住只推到 RMS -21.7（比其余曲子轻约 4 dB）—— 死讯那一页
## 本来就该是最轻的，正好不必再压电平。
## 二周目「医生办公室 + 护士站」也用这一首（env_ng_office.tres 的 music_path）：
## 从大夫开口说死讯那一场起，一直响到护士站结束。
const WANE_PATH := "res://assets/audio/bgm_wane.wav"
## 三态菜单（全篇结束）的主题曲 = 结尾关（ng_05_ending / env_ng_ending.tres）
## 正在播的《Just a sweet dream》。两边必须指同一条文件：结尾关黑场直接
## 落进三态菜单，同一条流才能不换曲、不从头播、一路连续
## （见 enter_menu 的 keep_continuous）。要换三态菜单的曲子，
## 这条常量与那个 .tres 的 music_path 一起改。
const MENU_LATE_MUSIC_PATH := "res://assets/audio/bgm_ending_sweetdream.wav"
## 第三关「睡吧」3.2–3.6 的旋律：与 MENU_MUSIC_PATH 是**同一首曲子**的钢琴版。
## 两版等长同速（51.429s）、起点对齐、按同一 RMS 归一（见 tools/convert_ost_audio.py
## 的 --ref / --limit，实测 LUFS 只差 0.68 dB）—— 这两条前提正是「发条拧满那一拍
## 无缝换乐器」能成立的全部依据：同位置接上就是同一小节，不必对拍，也不必交叉淡化。
## 3.6 拧满之后换成八音盒版，即这一关原本就在用的 MENU_MUSIC_PATH。
const STAGE3_PIANO_PATH := "res://assets/audio/bgm_stiilcalm_piano.wav"
## 菜单电平：与进关后的 -14 ~ -16 dB 同一档；旧菜单的 -30 dB 差了 15 dB。
const MENU_MUSIC_DB := -15.0
## 三态菜单电平：与结尾关 env_ng_ending.music_db 同档 —— 结尾关黑场落进
## 菜单时同一条流连续播放，电平不许在换场处跳变。
const MENU_LATE_MUSIC_DB := -10.0
const CICADA_PATH := "res://assets/audio/amb_cicada.wav"
const MONITOR_PATH := "res://assets/audio/amb_monitor.wav"
## 第四层：风。只有第七关（公园）在「风」被选出来之后才把它淡进来，
## 别的关卡进场时会被 apply_environment() 收回去 —— 所以它不会跟着玩家走出公园。
const WIND_PATH := "res://assets/audio/amb_wind.ogg"

const SFX_NAMES: Array[StringName] = [
	&"lid", &"chime", &"paper", &"clip", &"whoosh", &"cloud", &"glitch", &"menu_note",
	&"beep", &"cloth",
	# 旧版第一关五个八分音符的占位单音（C5 D5 E5 G5 A5）。正式流程已换成本页底下
	# 那组 start/ 素材，这几条留在库里，别处想用一记八音盒单音时还能直接取。
	&"note_1", &"note_2", &"note_3", &"note_4", &"note_5",
	# 第七关：风起来的那一下（素材是 .ogg，见 _load_audio）
	&"wind_gust",
	# 第三大关「睡吧」：药瓶 / 瓶盖 / 吞咽 / 糖纸 / 上发条 / 开关 / 哭声 / 气音 / 凉意
	&"rattle", &"cap", &"swallow", &"wrapper", &"windkey",
	&"switch", &"sob", &"breath", &"cool",
	# 黑屏转结局那一下的冲击（低频下潜 + 撞击 + 耳鸣尾）
	&"impact",
	# 第二周目：病房里的手（全部另录，不沿用上面任何一条）
	&"ng_lid", &"ng_windkey", &"ng_water", &"ng_wipe",
	&"ng_clip", &"ng_clip_close", &"ng_sheet", &"ng_breath",
	&"ng_pick", &"ng_snap", &"ng_miss", &"ng_tick", &"ng_beep",
	# 第二周目：病房里的秋天（全部另录，与第一关不共用一条）
	&"ng_wind_out", &"ng_kid_call", &"ng_reel", &"ng_lock",
	&"ng_sanitizer", &"ng_alarm", &"ng_steps", &"ng_pump",
	&"ng_candy", &"ng_zip", &"ng_chair", &"ng_door",
	&"ng_flow", &"ng_cloth", &"ng_drip",
	# 第二周目：第三关的抢救（标签 / 抽屉 / 推车 / 注射器 / 推注 / 时间章 / 床帘）
	&"ng_label", &"ng_drawer", &"ng_cart", &"ng_syringe",
	&"ng_push", &"ng_stamp", &"ng_curtain",
	# 掰开安瓿瓶：外部 CC0 素材，见 tools/convert_glass_sfx.py
	&"ng_glass",
	# 八音盒关正式开场素材：开盒一声 + 五个音（C E G A G，第五颗复用 G）
	&"open_musicbox", &"note_c", &"note_e", &"note_g", &"note_a",
	# 二周目第二关：爸爸的叹气（素材是 mp3，见 _load_audio）
	&"ng_sigh",
	# 二周目护士站缴费：银行卡推进窗口后机器那一记「嘀」
	# （外部 CC0 素材，见 tools/convert_card_sfx.py）
	&"ng_card",
	# 二周目第三关监护仪：点错旋钮的拒绝音 / 第三次点对的确认音
	# （外部 CC0 素材，见 tools/convert_monitor_sfx.py）
	&"ng_error", &"ng_confirm",
	# 第二轮推车陷阱重推成功：合成素材（正弦双音 G4->C5，见 tools/convert_cart_reward.py）
	&"ng_reward",
	# 第一周目做风筝：涂色 / 剪纸 / 上胶 / 收线绷断。原先只在 .tres 里写了 ID、
	# 表里没注册也没有文件，四步全静默；素材是 Freesound CC0 实录音，见对照表。
	&"paint", &"snip", &"glue", &"snap",
	# 二周目第三关判死：从音乐最高音那一记起，心跳一记比一记慢、一记比一记轻，
	# 到黑屏前自己停掉（外部 CC0 素材，见 tools/convert_heartbeat_sfx.py）
	&"ng_heartbeat",
]

## 上面那五个不走 assets/audio/sfx_<id>.wav，而是 start/ 里的正式素材。
##
## 源文件是 32bit float、响度比项目其余音效轻 20 dB 以上，末尾还拖着几秒近静音；
## tools/convert_start_audio.py 把它们对齐成 16bit PCM 放在 start/godot/ 下，
## 原始 float WAV 保留不动。于是这里只需按普通音效的 dB 播，不必额外推音量。
## 换正式素材时覆盖 start/ 里的源文件再重跑那个脚本，路径不用改。
const START_SFX_PATHS: Dictionary = {
	&"open_musicbox": "res://assets/audio/start/godot/openMusicBox.wav",
	&"note_c": "res://assets/audio/start/godot/C.wav",
	&"note_e": "res://assets/audio/start/godot/E.wav",
	&"note_g": "res://assets/audio/start/godot/G.wav",
	&"note_a": "res://assets/audio/start/godot/A.wav",
}

## 个别音效自己的电平
const SFX_VOL_DB := {&"glitch": -11.0, &"menu_note": -19.0, &"paper": -11.0,
		&"beep": -16.0, &"cloth": -13.0, &"wind_gust": -12.0,
		&"note_1": -7.0, &"note_2": -7.0, &"note_3": -7.0,
		&"note_4": -7.0, &"note_5": -6.5,
		&"rattle": -13.0, &"cap": -14.0, &"swallow": -12.0, &"wrapper": -15.0,
		&"windkey": -12.0, &"switch": -14.0, &"sob": -14.0,
		&"breath": -19.0, &"cool": -16.0,
	# 全片最响的一记。它响在「全静」之后，所以 -7dB 比任何一段音乐都靠前
	&"impact": -7.0,
	# 二周目：都很轻，ICU 里没有一样东西是"响"的
	&"ng_lid": -19.0, &"ng_windkey": -20.0, &"ng_water": -18.0,
	&"ng_wipe": -21.0, &"ng_clip": -20.0, &"ng_clip_close": -19.0,
	&"ng_sheet": -17.0, &"ng_breath": -18.0,
	&"ng_pick": -24.0, &"ng_snap": -20.0, &"ng_miss": -27.0,
	&"ng_tick": -17.0, &"ng_beep": -21.0,
	# 第二关：窗外的东西可以稍响一点，屋子里的都很轻
	&"ng_wind_out": -15.0, &"ng_kid_call": -23.0, &"ng_reel": -24.0,
	&"ng_lock": -20.0, &"ng_sanitizer": -21.0, &"ng_alarm": -13.0,
	&"ng_steps": -18.0, &"ng_pump": -24.0, &"ng_candy": -19.0,
	&"ng_zip": -20.0, &"ng_chair": -19.0, &"ng_door": -17.0,
	&"ng_flow": -14.0, &"ng_cloth": -18.0, &"ng_drip": -26.0,
	# 第三关：ICU 里最响的一样东西是推车和抽屉，但也不能真响
	&"ng_label": -25.0, &"ng_drawer": -19.0, &"ng_cart": -20.0,
	&"ng_syringe": -22.0, &"ng_push": -20.0, &"ng_stamp": -15.0,
	&"ng_curtain": -19.0,
	# 判死心跳：素材按「单记峰值归一化到 -1dBFS」生成（整段 RMS 对齐会把
	# 断续的心跳本身压没，2026-12-01 用户反馈听不见后重做）。配合 stage 判死
	# 时把曲尾音乐渐弱让位到 -12dB，这里 -4dB 保证第一记贴脸、末记将没没。
	&"ng_heartbeat": -4.0,
	# 八音盒关：与旧占位音符 (note_1..5) 同一档，素材本身已在转换时对齐响度
	&"open_musicbox": -6.0, &"note_c": -7.0, &"note_e": -7.0,
	&"note_g": -7.0, &"note_a": -7.0,
	# 二周目第二关：叹气是收尾前最后一声人声，轻，但要比环境声先被听见
	&"ng_sigh": -14.0,
	# 刷卡提示音：素材主体只有 0.08 秒（峰值 -9.7dB、RMS -23dB），
	# 折算成实际主体约 -28dB —— 比同门 ng_snap（呼叫处 -18）抬 3dB，
	# 因为它是这镜唯一的「钱交上了」的凭据；再响就成 UI 提示音了。
	&"ng_card": -15.0,
	# 掰开安瓿瓶的那一记：素材峰值顶着 -4dB（瞬态重、RMS 偏低），
	# 折算回来要比同门音效高 2dB，才和 ng_lid 一样「脆」
	&"ng_glass": -17.0,
	# 第一周目风筝四步（素材已在转换时对齐响度，按 paper / cloth 同档）
	&"paint": -11.0, &"snip": -11.0, &"glue": -13.0, &"snap": -11.0,
	# 第三关监护仪那台机器自己的两记反馈（外部 CC0 素材，见 tools/convert_monitor_sfx.py）
	# 拒绝音是「两下短哔」，主体只有 0.22 秒，比同门的 ng_snap 还要抬一档才听得见；
	# 确认音亮在「仪器终于活了」那一下，是全关唯一一次正反馈，给到 -9。
	# 注意播放点传的是显式 dB（interact_ng_rescue01 的 SFX_DB 低到 -20，套上去等于没声），
	# 这里只是让这张表保持可信，别拿它当唯一真值。
	&"ng_error": -11.0, &"ng_confirm": -9.0,
	# 推车重推成功的奖励音：合成时已压掉高次谐波，本就柔，别再抬太响
	&"ng_reward": -12.0}

## 玩家可调音量走三条总线：
##   Music   八音盒主旋律
##   Ambient 蝉鸣 / ICU 监护仪（跟着「音乐」滑杆一起走）
##   SFX     全部音效
## 关卡里写好的 dB 是「混音设计」，总线音量只是玩家乘上去的系数。
const BUS_MUSIC := &"Music"
const BUS_AMBIENT := &"Ambient"
const BUS_SFX := &"SFX"

## 旧曲子在副声道里退场的时间：比菜单曲 2 秒的进场长 —— 上一首沉得比
## 下一首升得慢，余韵才送得完，听感是「送走」而不是「掐断」。
const MUSIC_FADE_OUT := 3.5
## 「同一首、换乐器」那条接缝的长度 —— 与 MUSIC_FADE_OUT 恰好相反：
## 两版位置是接上的，只差这么一点让旧版退干净。取 80ms（约五个混音块）：
## 短到听不出两条旋律并行，长到足够盖住 stop/play 的缓冲边界，不会留下断口或咔声。
const MUSIC_SWAP_XFADE := 0.08
const POOL_SIZE := 6

var _music: AudioStreamPlayer
## 主旋律的副声道：只在「换曲但不许硬切」的场合借用 —— 旧曲子挪到这里
## 从原播放位置接着放，一边沉下去，新曲子一边在主声道升起来（交叉淡化）。
var _music_fade: AudioStreamPlayer
## 副声道那条下沉补间：同一个属性只允许一条补间活着（见 fade_wind 的教训）
var _music_fade_tw: Tween = null
var _cicada: AudioStreamPlayer
var _monitor: AudioStreamPlayer
## 风：一条独立的循环层（第七关专用，见 WIND_PATH）
var _wind: AudioStreamPlayer
## 风的音量补间 —— 和别的层分开存，才不会跟音乐 / 蝉鸣抢同一条 tween
var _wind_tw: Tween = null
## 主旋律音高补间：逐帧连续推音高时不能一条一条地叠，见 set_music_pitch
var _music_pitch_tw: Tween = null
## 「收干净再腾空」那条补间的把手：停到 -60 之后才真正 stop() + 清空 stream。
## 中途要是又起了一首（play_music / start_level_music），这条必须被掐掉，
## 否则它会把新曲子停掉。
var _music_stop_tw: Tween = null
## 主声道电平补间的把手。fade_player() 以前每调用一次就新建一条，菜单淡入
## 没走完就进关、进关淡出没走完就起关卡曲时，两条补间会抢同一个 volume_db，
## 把电平顶在半路（听感就是主题音乐残留 / 关卡曲迟迟起不来）。
## 同一个属性只允许一条补间活着 —— 见 fade_wind 的教训。
var _music_vol_tw: Tween = null
## 关卡自带的环境层（冬夜卧室）：由 EnvironmentState.amb_path 指定，留空就不存在。
## 单独一条，是因为「蝉鸣」属于夏天院子的那条叙事线，不能拿它去顶别的季节。
var _amb: AudioStreamPlayer
## 全篇默认主旋律（SweetTime）。关卡用 EnvironmentState.music_path 覆盖它，
## 换关时靠这一份把默认曲子放回去。
var _music_default: AudioStream = null
## 本关环境指定的主旋律。apply_environment() 只**记下来**，不因此换流：
## music_db = -60 的关卡（一周目第一关、二周目第一关、「睡吧」3.1）进场
## 保持「沿用进场那条流、只 stop」的既有语义，等关卡自己在该起的一拍
## 调 start_level_music() 时，才按这份记录把本关曲子从第一个音放出来。
## 这样起的曲子只认 env.music_path，绝不会重播主界面带过来的那条流。
var _level_music: AudioStream = null
## 本关曲子已经起过一次吗：每次换关重置。重复点音符 / 读档补起 / 外部
## 再喊 finish 都不许把它掐回第一个音，也不许重新触发主题界面的曲子。
var _level_music_started: bool = false
## 菜单专用的两条曲子，与关卡默认曲分开存 —— 菜单音乐绝不能被关卡借用。
## （三态那条是唯一例外：它同时就是结尾关的曲子，见 MENU_LATE_MUSIC_PATH。）
var _menu_music: AudioStream = null
var _menu_late_music: AudioStream = null
## 二周目主题曲：只由第一关发条拧好之后起，菜单不再用它。
var _ng_theme_music: AudioStream = null
## 一周目结局页（宣布死亡）专用的一条；「待入二周目」的主界面现在也沿用这一首，
## 所以从死讯那一页点回菜单时是同一条流继续走，不换曲、不从头播。
var _wane: AudioStream = null
## 按路径缓存加载过的流：同一关反复进出不必重读盘
var _stream_cache: Dictionary = {}

var _pool: Array[AudioStreamPlayer] = []
var _pool_idx: int = 0
var _bank: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	_music = _make_player(MUSIC_PATH, true, -60.0, BUS_MUSIC)
	_music_default = _music.stream
	# 副声道平时是哑的，只在交叉淡化那一拍被填进旧曲子
	_music_fade = _make_player("", true, -60.0, BUS_MUSIC)
	_menu_music = _load_stream(MENU_MUSIC_PATH)
	_ng_theme_music = _load_stream(NG_THEME_MUSIC_PATH)
	_menu_late_music = _load_stream(MENU_LATE_MUSIC_PATH)
	_wane = _load_stream(WANE_PATH)
	_cicada = _make_player(CICADA_PATH, true, -60.0, BUS_AMBIENT)
	_monitor = _make_player(MONITOR_PATH, true, -60.0, BUS_AMBIENT)
	_wind = _make_player(WIND_PATH, true, -60.0, BUS_AMBIENT)
	# 关卡自带环境层：没有指定文件时就是一个静音的哑声道
	_amb = _make_player("", true, -60.0, BUS_AMBIENT)

	for n in SFX_NAMES:
		var stream := _load_sfx(n)
		if stream != null:
			_bank[n] = stream

	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		p.bus = BUS_SFX
		add_child(p)
		_pool.append(p)


# ---------------------------------------------------------------- 场景切换

## 进开始界面：现实层彻底不在场，只留一条主旋律。
## stage 取 MenuState.FIRST / SECOND / THIRD，判定只在 MenuState 一处，这里只认结果：
##   初见 —— stiilCalm；待入二周目 —— Wane（一周目「宣布家属死亡」那一页的曲子）；
##   全篇结束 —— 《Just a sweet dream》，与结尾关同一首（见 MENU_LATE_MUSIC_PATH）。
## 初见 / 待入二周目两首外部 OST 已按 SweetTime 的 RMS 对齐，共用 -15 dB；
## 三态沿用结尾关自己的 -10 dB，换场不响度跳变。
## 所有进入主界面的入口（首次进场 / 结局页点回来 / 从梦里退回 / 读档）都走这里，
## 所以「二 / 三态用哪首」只在这一处改就能全覆盖。从关卡回来时只要不是同一首
## 就得真的换曲，否则主菜单会一直哼着上一关的摇篮曲 / 病房曲；
## 恰好就是同一首（结局页 Wane → 二态、结尾关 → 三态）则反过来不许换，
## 见下面的 keep_continuous。
func enter_menu(stage: int = MenuState.THIRD) -> void:
	fade_player(_monitor, -60.0, 1.2)
	fade_player(_cicada, -60.0, 1.2)
	var menu_stream := _menu_late_music
	var db := MENU_LATE_MUSIC_DB
	if stage == MenuState.FIRST:
		menu_stream = _menu_music
		db = MENU_MUSIC_DB
	elif stage == MenuState.SECOND:
		# 二周目主界面沿用「宣布家属死亡」那一页的 Wane，不再用 MissDream。
		# 从结局页直接点回来时，_music.stream 正是这条 _wane：下面的判断会认出
		# 「同一首」而不换流、不重播，播放位置一路连续到点「开始陪护」之后；
		# 从别的曲子（关卡 / 读档）进来则照常交叉淡化送到 Wane。
		menu_stream = _wane
		db = MENU_MUSIC_DB
	if menu_stream == null:
		menu_stream = _music_default
	# 二 / 三态菜单从各自的前置场景直接落回来时，那条流正是同一条正在响的曲子
	# （结局页 Wane → 二态；结尾关《Just a sweet dream》→ 三态）：不换流、
	# 不从头播，也别再叠一条音量补间去抢上一幕还没走完的淡入 —— 两条
	# tween 写同一个 volume_db 会把电平卡在半路。让它自己继续走。
	# 只管 SECOND / THIRD：一态的菜单行为保持原样。
	var keep_continuous := (stage == MenuState.SECOND or stage == MenuState.THIRD) \
			and menu_stream == _music.stream and _music.playing \
			and _music.volume_db > -59.0
	# 上一首还在响的曲子不许被硬切：挪进副声道交叉淡化，旧的沉下去、
	# 新的升起来；已经静掉的（二周目收尾那一路）没有可送的东西，
	# 仍走原来的换曲淡入。若新旧本就是同一条流（结局页 Wane → 二态菜单、
	# 结尾关 → 三态菜单），条件不成立，_use_music() 直接返回 —— 这正是
	# 「连续播放」要的结果。
	if menu_stream != _music.stream and _music.stream != null \
			and _music.playing and _music.volume_db > -55.0:
		_crossfade_music(menu_stream)
	else:
		_use_music(menu_stream)
	if not keep_continuous:
		fade_player(_music, db, 2.0)
	fade_player(_amb, -60.0, 1.2)
	fade_wind(-60.0, 0.8)


## 按 EnvironmentState 交叉淡入各层
func apply_environment(env: EnvironmentState) -> void:
	if env == null:
		return
	var dur := env.fade
	# 本关该播哪一条，先记下来（只记、不换流）。下面静音开场那一支仍走
	# _stop_music()，不碰 _music.stream ——「换关沿用进场那条流」是既有语义，
	# 菜单 / 关卡音乐路由探针在守，别顺手改掉。
	_level_music = _music_for(env)
	_level_music_started = false
	_use_amb(env)
	_use_monitor(env)
	# music_db 落到 -60 = 这一关开场不要音乐（一周目第一关五颗音符点完之前、
	# 二周目第一关发条拧满之前、「睡吧」3.1 的黑场）。这时候把主声道收干净，
	# 关卡自己在该起的一拍调 start_level_music() / play_music() ——
	# 曲子才会从第一个音起，不会接在一条静音音轨已经跑掉的位置上开口。
	if env.music_db <= -59.5:
		_stop_music(minf(dur, 1.2))
	else:
		_use_music(_level_music)
		fade_player(_music, env.music_db, dur)
	fade_player(_cicada, env.cicada_db, dur)
	fade_player(_monitor, env.monitor_db, dur)
	fade_player(_amb, env.amb_db if not env.amb_path.strip_edges().is_empty() else -60.0,
			minf(dur, 2.0))
	# 风不属于任何一关的环境配置：每一关进场先把它收掉，
	# 想要风的关卡（公园）自己在合适的时候再把它淡回来。
	fade_wind(-60.0, minf(dur, 1.2))

	if _monitor.stream != null:
		var target: float = env.monitor_pitch
		var tw := create_tween()
		tw.tween_property(_monitor, "pitch_scale", target, dur)
	# 只把音高归位，不动播放位置：同一首（SweetTime）跨关要连续放，
	# 真的换了曲子时 _use_music() 自己会从第一个音起。
	_reset_music_pitch()


func end_card() -> void:
	fade_player(_cicada, -60.0, 4.0)
	fade_player(_music, -26.0, 5.0)


func stop_surface(fade: float = 1.5) -> void:
	fade_player(_cicada, -60.0, fade)
	fade_player(_music, -60.0, fade)


## 全部收掉（黑屏那一下用）：一条补间管所有层，别让谁慢半拍还留着声。
## 副声道可能还驮着半沉的旧曲子（交叉淡化的尾巴），也一并带走。
func silence_all(fade: float = 1.6) -> void:
	_sink_music_fade(fade)
	for p in [_music, _cicada, _monitor, _amb]:
		fade_player(p as AudioStreamPlayer, -60.0, fade)
	fade_wind(-60.0, minf(fade, 1.0))


## 一周目结局页：黑里只剩下这一首（外部 OST Wane）。
## 调用前先 silence_all() 收干净 —— 策划书要求黑屏段先全静，Wane 跟着
## 「黑白现实」的显影一起淡进来，正好落在死讯被看见的那一拍。
## 素材本身就比常规曲子轻约 4 dB，所以电平取常规档、不另压 —— 落下来
## 自然是耳语的音量。
## 二周目主界面现在也沿用这一首（enter_menu(SECOND)）：从这一页点回菜单是
## 同一条流继续走，一直播到玩家点「开始陪护」、关卡自己把音乐收掉为止。
func play_wane(db: float = MENU_MUSIC_DB, fade: float = 4.0) -> void:
	if _wane == null:
		return
	_use_music(_wane)
	fade_player(_music, db, fade)


# ---------------------------------------------------------------- 关卡自带音轨

## 交叉淡化：旧曲子挪到副声道、**从原播放位置**接着放，用 MUSIC_FADE_OUT 秒
## 沉到全静；新曲子照常走 _use_music()（从第一个音起）再由调用方淡入。
## 两拍重叠就是连续的过带 —— 从别的曲子回到菜单时靠它，别的换曲不绕这条路。
func _crossfade_music(new_stream: AudioStream) -> void:
	if _music_fade == null or _music == null:
		_use_music(new_stream)
		return
	_music_fade.stream = _music.stream
	_music_fade.pitch_scale = _music.pitch_scale
	_music_fade.volume_db = _music.volume_db
	_music_fade.play(_music.get_playback_position())
	_use_music(new_stream)
	_sink_music_fade(MUSIC_FADE_OUT)


## 副声道的退场：沉到全静就把声道腾空。交叉淡化走 3.5 秒慢慢送，
## silence_all 黑屏那一拍则跟着整场的节奏一起收 —— 两处共用这一份。
func _sink_music_fade(fade: float) -> void:
	if _music_fade == null or _music_fade.stream == null:
		return
	if _music_fade_tw != null and _music_fade_tw.is_valid():
		_music_fade_tw.kill()
	# 回调只捕获这个局部变量，不碰成员 —— lambda 一引用 _music_fade 就会
	# 连带捕获整个 AudioDirector，和挂在它下面的 Tween 结成环，退出时泄漏。
	var fade_ch := _music_fade
	_music_fade_tw = create_tween()
	_music_fade_tw.tween_property(fade_ch, "volume_db", -60.0, maxf(fade, 0.01)) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_music_fade_tw.tween_callback(func() -> void:
		if fade_ch != null:
			if fade_ch.volume_db <= -59.0:
				fade_ch.stop()
			fade_ch.stream = null)


## 这一关该用哪条主旋律：EnvironmentState.music_path 有值就用它，否则回全篇默认 SweetTime。
## 默认曲不再是菜单那只八音盒 —— 关卡里任何一拍都不该冒出开始界面的音乐。
func _music_for(env: EnvironmentState) -> AudioStream:
	var path := env.music_path.strip_edges()
	# 指回默认曲时直接用 _music 正在放的那一个流对象：_use_music() 靠「同一个对象」
	# 判断要不要从头播，两次 load() 万一不是同一实例，切关就会被掐回第一个音。
	if path.is_empty() or path == MUSIC_PATH:
		return _music_default
	var s := _load_stream(path)
	return s if s != null else _music_default


func _load_stream(path: String) -> AudioStream:
	if path.is_empty():
		return null
	if _stream_cache.has(path):
		return _stream_cache[path] as AudioStream
	if not ResourceLoader.exists(path):
		push_warning("[AudioDirector] 找不到音轨：" + path)
		_stream_cache[path] = null
		return null
	var s := load(path) as AudioStream
	if s != null:
		_set_loop(s)
	_stream_cache[path] = s
	return s


## 换主旋律（同一首就不动，避免每进一关都把曲子掐回开头）。
## 注意这是「硬切」：音量当场砸回 -60、从第一个音重放，淡入交给调用方。
## 还在响的旧曲子要体面退场时，走 _crossfade_music()，不走这里。
func _use_music(stream: AudioStream) -> void:
	if stream == null or _music == null:
		return
	if _music.stream == stream:
		return
	# 上一关可能还留着一条「慢慢沉下去」的音高补间：不先收掉，它会把新曲子
	# 从原速又拖回旧速度（回主菜单时最明显）。
	if _music_pitch_tw != null and _music_pitch_tw.is_valid():
		_music_pitch_tw.kill()
	# 同理：上一条「收干净再腾空」的补间还挂着的话，新曲子一起来就会被它停掉。
	if _music_stop_tw != null and _music_stop_tw.is_valid():
		_music_stop_tw.kill()
	_music.stream = stream
	_music.volume_db = -60.0
	_music.pitch_scale = 1.0
	_music.play(0.0)


## 关卡中途起一条曲子：开场先静、某一段才进的段落走这条（「睡吧」3.2 起 StillCalm 钢琴版）。
## 路径与电平都由调用方给 —— 这里不认关卡，只管换曲与淡入。
## 静着的时候直接换（从头起），上一首还在响（> -55 dB）就交叉淡化送走，不留硬切的尾巴。
func play_music(path: String, db: float, fade: float) -> void:
	var s := _load_stream(path)
	if s == null or _music == null:
		return
	if _music.stream != null and _music.stream != s \
			and _music.playing and _music.volume_db > -55.0:
		_crossfade_music(s)
	else:
		_use_music(s)
	fade_player(_music, db, fade)


## 开场静音的关卡，中途起**这一关自己那条曲子**。
##
## 与 play_music() 的分工：play_music() 是「换成另一首」，旧曲还在响时要体面
## 退场（挪进副声道交叉淡化）；这里是「本关本来就该放这首，前面只是故意静音」，
## 而声道里留下的往往是**主界面那条流**（一周目初见是 stiilCalm）。它不属于
## 这一关，不许被 restart_music() 重播出来，也不许进副声道再送 3.5 秒 ——
## 那正是「先响几秒主题界面音乐，到下一关才切成关卡曲」的成因。
##
## 起曲前把三样遗留一次性收干净：延迟 stop 的补间、副声道里主题音乐的
## 渐弱尾巴、以及抢着写 volume_db 的旧电平补间（fade_player 会接手）。
## 然后按 env.music_path 指定的那条流从第一个音放起，淡到调用方给的电平。
##
## 幂等：本关曲子已经起过就什么都不做。重复点音符、读档状态补起、外部
## 直接 finish 三条路都可能再喊一次，谁都不许把它掐回开头或换回流。
func start_level_music(db: float, fade: float) -> void:
	if _music == null:
		return
	var s := _level_music
	if s == null:
		s = _music_default
	if s == null:
		return
	if _level_music_started and _music.stream == s and _music.playing:
		return
	# 进关时那条「淡到 -60 再 stop」的定时器还挂着的话，会在半路把刚起的
	# 曲子停掉（读档恢复尤其容易撞上，那里进关与起曲几乎同一帧）。
	if _music_stop_tw != null and _music_stop_tw.is_valid():
		_music_stop_tw.kill()
	# 主界面换曲时驮在副声道里的渐弱尾巴：硬腾空，一帧都不许和关卡曲叠着响。
	if _music_fade != null:
		if _music_fade_tw != null and _music_fade_tw.is_valid():
			_music_fade_tw.kill()
		_music_fade.stop()
		_music_fade.stream = null
		_music_fade.volume_db = -60.0
	_use_music(s)
	_music.play(0.0)
	fade_player(_music, db, fade)
	_level_music_started = true


## 同一首曲子**从第 0 秒重放**（哪怕已经在放的就是它）。
##
## 关卡内「整段重来」必须走这条：play_music() 见到同一个 stream 会走
## _use_music 的「已经是这首了」早退，播放位置被下一轮继承 —— 上一轮淡到 -60
## 只是听不见，流其实还在往前走。于是新的一轮一开场，音乐已经在中后段，
## 而视觉仍按「起拍 + N 秒」计时，事件就全堆到音乐结束之后去了。
## 这条把流真的打回 0，并重铺一次淡入。
##
## from 非 0 时从该秒起播（默认 0 = 老行为，所有既有调用点都不受影响）。
## 抢救关第二阶段要用它**跳过曲子开头的静音前奏**：起播那一帧就是有声的那一帧，
## 画面事件才能和「音乐真正响起来」落在同一帧（见 ng_rescue01_stage._run_round）。
func replay_music(path: String, db: float, fade: float, from: float = 0.0) -> void:
	var s := _load_stream(path)
	if s == null or _music == null:
		return
	# 副声道里要是还压着上一首的尾巴，先收掉，免得两首叠在一起
	if _music_fade != null:
		if _music_fade_tw != null and _music_fade_tw.is_valid():
			_music_fade_tw.kill()
		_music_fade.stop()
		_music_fade.stream = null
		_music_fade.volume_db = -60.0
	if _music_pitch_tw != null and _music_pitch_tw.is_valid():
		_music_pitch_tw.kill()
	if _music_stop_tw != null and _music_stop_tw.is_valid():
		_music_stop_tw.kill()
	_music.stream = s
	_music.pitch_scale = 1.0
	_music.volume_db = -60.0
	_music.play(maxf(from, 0.0))
	fade_player(_music, db, fade)


## 主旋律此刻的播放位置（秒）。
##
## 关卡里凡是要「踩音乐某一拍」的判定都用它，**不要用自己累计的计时器**：
## 起播被推迟、重来一次、缓冲抖动都会累积成偏差，而且偏差一旦发生就再也对不上。
func music_position() -> float:
	if _music == null or not _music.playing:
		return 0.0
	return _music.get_playback_position()


## 主旋律当前这条素材的总长（秒）。
## 抢救关失败重置要等本轮曲子放到尾再进黑屏，尾点只能问素材本身，
## 不能写死秒数 —— 换曲后旧常量会立刻变成「提前掐断」。
func music_length() -> float:
	if _music == null or _music.stream == null:
		return 0.0
	return _music.stream.get_length()


## 同一首曲子的**另一个演奏版本**之间换色（第三关：钢琴版 → 八音盒版）。
##
## 与 play_music() / _crossfade_music() 的分工要说清：
##   换一首别的曲子 —— 新曲从第一个音起，旧曲进副声道送 3.5 秒；
##   换同一首的乐器 —— 两版等长同速，新曲必须**从旧曲此刻的播放位置**接上，
##   这样小节、拍点、气口全部对得上，换的只是音色，不是「从头再来一遍」。
## 正因为它接的是同一个位置，新旧两轨在接缝处天然同相、同拍，重叠只需
## MUSIC_SWAP_XFADE 那么长（80ms）：够盖住缓冲边界不留断口，短到听不出双旋律。
##
## 音高的走向不归这里管：新轨钉在旧轨此刻的 pitch 上，之后要不要接着变，
## 由调用方在 swap **之后**再 set_music_pitch() 定。
func swap_music_at(path: String, db: float, xfade: float = MUSIC_SWAP_XFADE) -> void:
	var s := _load_stream(path)
	if s == null or _music == null:
		return
	if _music.stream == s:
		# 已经是这一版了：只当一次电平调整，不从中间重来
		fade_player(_music, db, maxf(xfade, 0.05))
		return
	# 这三个值必须在换 stream 之前取 —— play() 之后 _music 就换人了
	var pos := _music.get_playback_position()
	var pitch := _music.pitch_scale
	var from_db := _music.volume_db
	# 旧轨挪进副声道，从**同一个位置、同一个音高**接着走：它只负责接完这一小段
	if _music_fade != null:
		if _music_fade_tw != null and _music_fade_tw.is_valid():
			_music_fade_tw.kill()
		_music_fade.stream = _music.stream
		_music_fade.pitch_scale = pitch
		_music_fade.volume_db = from_db
		_music_fade.play(pos)
	# 交接音高补间的把手：还挂着的话它会把新轨拖向旧目标（比如上弦前的 1.0），
	# 这一拍的正确做法是先钉在当前值，再由调用方决定往哪儿走。
	if _music_pitch_tw != null and _music_pitch_tw.is_valid():
		_music_pitch_tw.kill()
	_music.stream = s
	_music.pitch_scale = pitch
	_music.volume_db = from_db
	_music.play(pos)
	# 副声道 80ms 退干净；新轨若本来就该换一档电平，跟着这一小段一起走完
	_sink_music_fade(xfade)
	if not is_equal_approx(from_db, db):
		fade_player(_music, db, maxf(xfade, 0.05))


## 把主旋律收掉（music_db = -60 的关卡进场走这条）。
## 只 stop()，不腾空 stream：这是「换关沿用进场那条流」的既有语义，
## 菜单 / 关卡音乐路由探针在守它；第三关「睡吧」中途还要靠
## set_music_volume() / restart_music() 把声道里那条曲子调回来。
## 一周目第一关不在此列：进场时声道里是主界面的 stiilCalm，起曲必须走
## start_level_music() 明确换到本关曲，绝不能 restart_music() 重播它。
## 二周目第一关也走这条：发条拧好之前一点背景音乐都不留。
## stop() 会把播放位置归回 0，所以下次 play() 仍从第一个音起。
func _stop_music(fade: float) -> void:
	if _music == null:
		return
	_sink_music_fade(fade)
	var ch := _music
	fade_player(ch, -60.0, fade)
	if _music_stop_tw != null and _music_stop_tw.is_valid():
		_music_stop_tw.kill()
	# 回调只认这个局部变量，不碰成员 —— 见 _sink_music_fade 里的同类提醒。
	_music_stop_tw = create_tween()
	_music_stop_tw.tween_interval(maxf(fade, 0.01))
	_music_stop_tw.tween_callback(func() -> void:
		# 这半秒里要是有人把音乐又调了起来（set_music_volume），就别停它
		if ch != null and ch.volume_db <= -55.0:
			ch.stop())


## 换关卡自带的环境层
func _use_amb(env: EnvironmentState) -> void:
	if _amb == null:
		return
	var path := env.amb_path.strip_edges()
	if path.is_empty():
		return
	var s := _load_stream(path)
	if s == null or _amb.stream == s:
		return
	_amb.stream = s
	_amb.volume_db = -60.0
	_amb.play(0.0)


## 换掉现实层的音轨（留空 = 沿用它自己原来那条）。
## 二周目的监护仪是另录的一条：更慢、更远，不能直接沿用一周目那声「滴」。
func _use_monitor(env: EnvironmentState) -> void:
	if _monitor == null:
		return
	var path := env.monitor_path.strip_edges()
	if path.is_empty():
		return
	var s := _load_stream(path)
	if s == null or _monitor.stream == s:
		return
	_monitor.stream = s
	_monitor.volume_db = -60.0
	_monitor.play(0.0)


func _reset_music_pitch() -> void:
	if _music_pitch_tw != null and _music_pitch_tw.is_valid():
		_music_pitch_tw.kill()
	if _music != null:
		_music.pitch_scale = 1.0


## 主旋律音高（< 1 = 越转越慢）。第三关的八音盒上发条，就靠它。
##
## dur <= 0 表示「立刻到位」：给「每帧跟着转角连续推」的调用走这条路 ——
## 否则一秒会建出六十条补间，互相抢同一个 pitch_scale，听感就成了台阶。
## 给 dur 的时候也先把上一条 kill 掉：同一个属性只允许一条补间活着。
func set_music_pitch(pitch: float, dur: float = 1.0) -> void:
	if _music == null or _music.stream == null:
		return
	var target := clampf(pitch, 0.4, 1.6)
	if _music_pitch_tw != null and _music_pitch_tw.is_valid():
		_music_pitch_tw.kill()
	if dur <= 0.0:
		_music.pitch_scale = target
		return
	_music_pitch_tw = create_tween()
	_music_pitch_tw.tween_property(_music, "pitch_scale", target, dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## 从头再放一遍（八音盒开始上弦时，旋律要从第一个音起）
func restart_music() -> void:
	if _music == null or _music.stream == null:
		return
	_music.play(0.0)


## 主旋律当前电平（调试与关卡判断用）
func music_db() -> float:
	return _music.volume_db if _music != null else -60.0


## 现实层单独推到某个电平。第三关「每转一圈，监护仪更靠前」用它，
## 而不是走 clue_pulse 那种「抬一下再落回去」的脉冲。
func set_monitor_db(db: float, dur: float = 1.0) -> void:
	if _monitor == null or _monitor.stream == null:
		return
	fade_player(_monitor, clampf(db, -60.0, 6.0), dur)


## 现实层音高（< 1 = 「滴……滴……」的间隔变长）
func set_monitor_pitch(pitch: float, dur: float = 1.0) -> void:
	if _monitor == null or _monitor.stream == null:
		return
	var target := clampf(pitch, 0.4, 1.6)
	var tw := create_tween()
	tw.tween_property(_monitor, "pitch_scale", target, maxf(dur, 0.01)) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## 关卡自带环境层的电平（第三关：八音盒上满之后，房间声退到几乎听不见）
func set_amb_db(db: float, dur: float = 1.0) -> void:
	if _amb == null or _amb.stream == null:
		return
	fade_player(_amb, clampf(db, -60.0, 0.0), dur)


# ---------------------------------------------------------------- SFX

## 播一记音效。db 传 NaN 表示「用这个音效自己的默认电平」，
## 传具体数值则覆盖（比如开场那几声「滴」要一声比一声轻）。
func play_sfx(id: StringName, db: float = NAN) -> void:
	if not _bank.has(id):
		return
	var p: AudioStreamPlayer = _pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _pool.size()
	p.stream = _bank[id]
	p.volume_db = float(SFX_VOL_DB.get(id, -9.0)) if is_nan(db) else db
	p.play()


## 停掉指定音效所有正在播的实例。判死回环进黑屏时用它收心跳 ——
## 心跳本身做成 5.8 秒会自己停，但某轮曲尾偏短时不能让它漏进重来那一轮。
func stop_sfx(id: StringName) -> void:
	var stream: AudioStream = _bank.get(id)
	if stream == null:
		return
	for p in _pool:
		if p.stream == stream and p.playing:
			p.stop()


## 菜单点击：极轻的一记八音盒单音，只走表层，绝不触碰现实层
func play_menu_tap() -> void:
	play_sfx(&"menu_note" if _bank.has(&"menu_note") else &"chime")


## 临时把环境层压下去（只读面板"按住听气流"时，屋里要让位给呼吸机）。
## 记住压低之前的电平，restore_amb 才还得到原处 —— 不要写死一个 dB 再还原。
var _amb_home: float = -60.0
var _amb_ducked: bool = false


func duck_amb(db: float, dur: float = 0.6) -> void:
	if _amb == null:
		return
	if not _amb_ducked:
		_amb_home = _amb.volume_db
		_amb_ducked = true
	fade_player(_amb, db, dur)


func restore_amb(dur: float = 0.8) -> void:
	if _amb == null or not _amb_ducked:
		return
	_amb_ducked = false
	fade_player(_amb, _amb_home, dur)


func set_music_volume(db: float, dur: float = 1.0) -> void:
	fade_player(_music, db, dur)


## 关卡中途把主旋律**真正收掉**（渐弱到 -60 再 stop、播放位置归零）。
## set_music_volume(-60) 只是把电平按下去，流还在原地无声地往前跑；
## 抢救关每轮交互做完要的是「阶段之间一点音乐不留」——必须 stop。
## 内部走 _stop_music()：连副声道里可能驮着的旧曲尾巴一起送走。
func stop_music(fade: float = 1.2) -> void:
	_stop_music(fade)


## 只把院子的蝉鸣收掉，八音盒留在原地（策划书 4:25–4:40 的「只留音乐盒」）
func fade_cicada(to_db: float = -60.0, dur: float = 2.4) -> void:
	fade_player(_cicada, to_db, dur)


## 「躺下看云」收尾（策划书 4:25–4:40）：只把环境声一层层撤干净，主旋律原地不动。
##
## 以前这里会 _use_music(_music_default) 换回八音盒、再跳到倒数 5 秒 ——
## 那只八音盒正是开始界面的曲子，于是关卡之间会插进一段「主界面音乐」，
## 白光过后下一关又把它掐掉换回 SweetTime，接缝非常明显。
## 现在不换曲、不从头、不改电平：SweetTime 一路连续穿过云盖满与转场。
func keep_music_tail(fade: float = 2.6) -> void:
	fade_player(_cicada, -60.0, fade)
	fade_player(_monitor, -60.0, fade)
	fade_player(_amb, -60.0, fade)
	fade_wind(-60.0, minf(fade, 1.2))


## 现实层的听觉锚点：指尖夹上血氧夹的瞬间，监护仪悄悄抬一点，再落回去
func clue_pulse() -> void:
	if _monitor.stream == null:
		return
	var base: float = _monitor.volume_db
	fade_player(_monitor, base + 5.0, 0.8)
	await get_tree().create_timer(3.2).timeout
	fade_player(_monitor, base, 2.2)


## ---------------------------------------------------------------- 风（第七关）

## 把风淡到 to_db。**同一个属性只允许一条补间活着**：
## 以前这里直接 create_tween()，两次调用一叠，旧的那条会把音量拉回自己的目标值 ——
## 表现就是「风有时候进得来，有时候进不来」。
func fade_wind(to_db: float, dur: float = 2.0) -> void:
	if _wind == null or _wind.stream == null:
		return
	if _wind_tw != null and _wind_tw.is_valid():
		_wind_tw.kill()
	if to_db > -59.0:
		_play(_wind)
	# 回调只捕获这个局部变量，不碰成员 —— lambda 一引用 _wind 就会连带捕获
	# 整个 AudioDirector，和挂在它下面的 Tween 结成环，退出时泄漏。
	var wind_ch := _wind
	_wind_tw = create_tween()
	_wind_tw.tween_property(wind_ch, "volume_db", to_db, maxf(dur, 0.01))
	if to_db <= -59.0:
		_wind_tw.tween_callback(func() -> void:
			if wind_ch != null and wind_ch.volume_db <= -59.0:
				wind_ch.stop())


## 此刻风有多大（0 = 没风）。调试与回归用
func wind_db() -> float:
	return _wind.volume_db if _wind != null else -60.0


func fade_player(p: AudioStreamPlayer, to_db: float, dur: float) -> void:
	if p == null or p.stream == null:
		return
	if to_db > -59.0:
		_play(p)
	# 主声道一个属性只允许一条补间活着：菜单的 2 秒淡入没走完就进关、
	# 进关的淡出没走完就起关卡曲，两条会互相把 volume_db 顶在半路，
	# 听感就是主题音乐残留 / 关卡曲迟迟起不来。其余各层照旧。
	if p == _music and _music_vol_tw != null and _music_vol_tw.is_valid():
		_music_vol_tw.kill()
	var tw := create_tween()
	tw.tween_property(p, "volume_db", to_db, dur)
	if p == _music:
		_music_vol_tw = tw


func _play(p: AudioStreamPlayer) -> void:
	if p.stream != null and not p.playing:
		p.play()


## 取一个音效的流。start/ 那一组走 START_SFX_PATHS，其余按 sfx_<id> 找文件。
func _load_sfx(id: StringName) -> AudioStream:
	var path: String = String(START_SFX_PATHS.get(id, ""))
	if path.is_empty():
		return _load_audio("sfx_%s" % id)
	if not ResourceLoader.exists(path):
		push_warning("[AudioDirector] 找不到开场素材：" + path
				+ "（跑一遍 tools/convert_start_audio.py）")
		return null
	return load(path) as AudioStream


## 按 basename 找文件：先 .wav 再 .ogg，最后 .mp3。
## 项目里绝大多数音效是脚本生成的 wav，只有「风」这一批是从免费素材站拿的 ogg ——
## 统一走这个口，SFX 表里就只写名字，不关心容器格式。
func _load_audio(basename: String) -> AudioStream:
	for ext in [".wav", ".ogg", ".mp3"]:
		var path := "res://assets/audio/%s%s" % [basename, ext]
		if ResourceLoader.exists(path):
			return load(path)
	return null


func _make_player(path: String, looped: bool, vol: float, bus: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	p.bus = bus
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path)
	if stream != null and looped:
		_set_loop(stream)
	p.stream = stream
	p.volume_db = vol
	add_child(p)
	return p


## 循环标记三种容器写法不一样：wav 是 loop_mode + 区间，ogg / mp3 只有一个 loop 开关。
## 以前只处理 AudioStreamWAV，换成 ogg 之后循环会静默失效（放完一遍就没了）。
func _set_loop(stream: AudioStream) -> void:
	var w := stream as AudioStreamWAV
	if w != null:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
		return
	var ogg := stream as AudioStreamOggVorbis
	if ogg != null:
		ogg.loop = true
		return
	var mp3 := stream as AudioStreamMP3
	if mp3 != null:
		mp3.loop = true


# ---------------------------------------------------------------- 玩家音量

## 由 Settings（Autoload）调用。music 同时管 Music 与 Ambient：
## 对玩家来说「背景声」是一个东西，不必拆成两条滑杆。
func apply_volume_settings(music: float, sfx: float) -> void:
	_ensure_buses()
	_set_bus_gain(BUS_MUSIC, music)
	_set_bus_gain(BUS_AMBIENT, music)
	_set_bus_gain(BUS_SFX, sfx)


func _ensure_buses() -> void:
	for bus_name in [BUS_MUSIC, BUS_AMBIENT, BUS_SFX]:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, String(bus_name))
		AudioServer.set_bus_send(idx, "Master")


func _set_bus_gain(bus_name: StringName, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var v := clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, v <= 0.001)
	AudioServer.set_bus_volume_db(idx, -80.0 if v <= 0.001 else linear_to_db(v))
