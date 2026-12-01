class_name SkyRestStage
extends Node2D
## 「躺下看云」的关卡景（只挂在 level_memory_05.tscn 上）。
##
## 进关：左宽格是天空，右窄格是草地，画面上**没有**任何开场小字（配置表 1.5 之前不说话）。
## 点凉席那一刻（LevelDirector.interact_answered）起演：
##   · 右格只剩美术自带的那片草地，俯视躺姿的女主淡入
##   · 糖糖在人物头顶说一句「天气可真好……」（配置表 1.5）
##   · 奶奶的话框从左侧浮出，三句一句接一句换上去（配置表 1.6，转场前那三句）
##   · 云从画面下沿升起来，**一条连续进度一口气放大盖满整个画幅**
##
## 关于「直接放大盖住」：云一旦开始就只由 _cover 这一条线性进度驱动，中途
## 没有 await、没有分段。奶奶最后一句还挂在画面上，云盖过去就自然被遮掉 ——
## 不是「先放大一点、停住、等字幕、再盖满」。
## 盖满那一帧 emit cover_done，SkyEntry 才放行关卡收尾，全局白幕紧接着压上来。
##
## 所有画面元素都逐帧赋值，不建第二条补间：同一个属性永远只有这一处在写。

signal cover_done

@export var watch_interact_id: StringName = &"mem05_lie_down"
@export var data: InteractData

@export_group("Nodes")
@export var girl_path: NodePath = ^"../Scenery/Girl"
@export var intro_path: NodePath = ^"../IntroText"
@export var speech_path: NodePath = ^"../NanaSpeech"
@export var veil_path: NodePath = ^"../CloudVeil"
@export var bubble_path: NodePath = ^"../TangtangBubble"

@export_group("Timing")
## 女主 / 凉席交替
@export var girl_delay: float = 0.10
@export var girl_in: float = 0.62
## 女主的缩放：贴图是 455×720 的满幅画（没有透明边），右格内框只有 423×673、
## 外面还压着四条蓝边（左 818–831 / 右 1255–1279 / 上 0–25 / 下 699–719）。
## 放到 1.0 时左边会落到 x≈812.5，从两块分镜之间那条透明缝里漏出去（袖子穿模）。
## 收到 0.955 之后四条边都压在蓝框底下（左 822.7 / 右 1257.3 / 上 16.2 / 下 703.8），
## 看上去就是「刚好卡在框里」。改贴图尺寸的话这两个数要一起对。
@export var girl_scale_in: float = 0.90
@export var girl_scale_max: float = 0.955
## 糖糖那句：气泡在她头顶冒出来，逐字打完后停 tangtang_hold 秒自己淡掉
@export var tangtang_delay: float = 0.30
@export var tangtang_hold: float = 1.8
## 奶奶话框浮出（从左侧滑入 + 淡入），第一句就在这一刻换上去
@export var speech_delay: float = 2.30
@export var speech_in: float = 0.55
## 奶奶一句占多久：到点就换下一句，最后一句**不主动收**，留给云盖
@export var line_hold: float = 2.0
## 最后一句之后隔多久起云
@export var cloud_gap: float = 0.25
@export var cover_seconds: float = 3.0
## 纯白垫从 _cover 的哪一段开始铺，到 1.0 铺满
@export_range(0.0, 1.0, 0.05) var white_from: float = 0.72
## 环境声淡出的时长（策划书 4:25–4:40）
@export var amb_fade: float = 2.6

var _girl: Sprite2D = null
var _intro: Label = null
var _speech: Node2D = null
var _speech_home: Vector2 = Vector2.ZERO
var _speaker: Label = null
var _text: Label = null
var _bubble: TangtangBubble = null
var _veil: CanvasLayer = null
var _white: ColorRect = null
var _clouds: Array[Sprite2D] = []
var _cloud_home: Array[Vector2] = []
var _cloud_to: Array[float] = []
## 奶奶那几句（配置表 1.6）。按 line_hold 一句一句换，最后一句停在画面上
var _lines: Array[DialogueLine] = []
var _line_i: int = -1

var _t: float = 0.0
var _intro_k: float = 0.0
var _started: bool = false
var _done: bool = false
var _cover: float = 0.0
var _amb_done: bool = false
var _bubble_done: bool = false
var _text_tw: Tween = null


func _ready() -> void:
	set_process(true)
	_collect_nodes()
	_reset_look()
	_refresh_text()
	Loc.language_changed.connect(_refresh_text)
	LevelDirector.interact_answered.connect(_on_interact_answered)


func _exit_tree() -> void:
	if Loc.language_changed.is_connected(_refresh_text):
		Loc.language_changed.disconnect(_refresh_text)
	if LevelDirector.interact_answered.is_connected(_on_interact_answered):
		LevelDirector.interact_answered.disconnect(_on_interact_answered)
	# 中途读档 / 返回主菜单：等在 cover_done 上的 SkyEntry 不能挂死
	if _started and not _done:
		_done = true
		cover_done.emit()


func _collect_nodes() -> void:
	_girl = get_node_or_null(girl_path) as Sprite2D
	_intro = get_node_or_null(intro_path) as Label
	_speech = get_node_or_null(speech_path) as Node2D
	_bubble = get_node_or_null(bubble_path) as TangtangBubble
	if _speech != null:
		_speech_home = _speech.position
		_speaker = _speech.get_node_or_null("Speaker") as Label
		_text = _speech.get_node_or_null("Text") as Label
	if data != null:
		_lines = data.scene_list()
	_veil = get_node_or_null(veil_path) as CanvasLayer
	if _veil != null:
		_white = _veil.get_node_or_null("White") as ColorRect
		for child in _veil.get_children():
			var c := child as Sprite2D
			if c == null:
				continue
			_clouds.append(c)
			_cloud_home.append(c.position)
			_cloud_to.append(4.9 + 0.34 * float(_clouds.size() - 1))

	for label in [_intro, _speaker, _text]:
		if label != null:
			label.add_theme_font_override("font", Fonts.title() if label != _text else Fonts.ui())


func _reset_look() -> void:
	if _girl != null:
		_girl.modulate.a = 0.0
		_girl.scale = Vector2.ONE * girl_scale_in
	if _speech != null:
		_speech.modulate.a = 0.0
		_speech.position = _speech_home + Vector2(-46.0, 0.0)
	if _intro != null:
		_intro.modulate.a = 0.0
	if _white != null:
		_white.modulate.a = 0.0
	if _veil != null:
		_veil.visible = false


func _refresh_text() -> void:
	if _intro != null:
		var intro_key: String = data.intro_text if data != null else ""
		_intro.text = Loc.t(intro_key) if not intro_key.is_empty() else ""
	if _speaker != null:
		_speaker.text = Loc.t("Grandma") + _colon()
	if _text != null:
		_text.text = _line_text(_line_i)


## 奶奶第 i 句（i = -1 时还没有任何一句）
func _line_text(i: int) -> String:
	if i < 0 or i >= _lines.size():
		return ""
	return Loc.t(_lines[i].text)


## 中文用全角冒号，英文用半角 + 空格 —— 名牌后那一格不能糊在一起
func _colon() -> String:
	return "：" if Loc.language() != "en" else ": "


## 换到奶奶的第 i 句：字换掉，顺便淡一下，免得像硬切
func _set_line(i: int) -> void:
	_line_i = i
	if _text == null:
		return
	_text.text = _line_text(i)
	if _text_tw != null and _text_tw.is_valid():
		_text_tw.kill()
	_text.modulate.a = 0.0
	_text_tw = create_tween()
	_text_tw.tween_property(_text, "modulate:a", 1.0, 0.28) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _on_interact_answered(interact_id: StringName, _variant: StringName) -> void:
	if interact_id != watch_interact_id or _started:
		return
	_started = true
	_t = 0.0


func _process(delta: float) -> void:
	# 进关那行小字慢慢浮出来（也是逐帧，不建补间）
	if _intro_k < 1.0:
		_intro_k = minf(1.0, _intro_k + delta / 1.35)
		if _intro != null:
			_intro.modulate.a = Vfx.smooth01(_intro_k)
	if not _started or _done:
		return

	_t += delta
	_apply_girl()
	_apply_bubble()
	_apply_lines()
	_apply_speech()
	_apply_cover()


func _apply_girl() -> void:
	var g := Vfx.smooth01(clampf((_t - girl_delay) / maxf(girl_in, 0.01), 0.0, 1.0))
	if _girl != null:
		_girl.modulate.a = g
		_girl.scale = Vector2.ONE * lerpf(girl_scale_in, girl_scale_max, g)
	if _intro != null:
		_intro.modulate.a = Vfx.smooth01(_intro_k) * (1.0 - g)


## 糖糖那句「天气可真好……」（配置表 1.5）：人物头顶的气泡，说完自己淡掉
func _apply_bubble() -> void:
	if _bubble_done or _bubble == null or data == null:
		return
	if _t < tangtang_delay:
		return
	_bubble_done = true
	var lines := data.line_list()
	if lines.is_empty():
		return
	_bubble.say(lines[0].text, lines[0].speaker, tangtang_hold)


## 奶奶一句一句换（配置表 1.6）。最后一句之后不再往下走，就停在那儿等云过来
func _apply_lines() -> void:
	if _lines.is_empty() or _t < speech_delay:
		return
	var idx := mini(int((_t - speech_delay) / maxf(line_hold, 0.01)), _lines.size() - 1)
	if idx != _line_i:
		_set_line(idx)


func _apply_speech() -> void:
	var s := Vfx.smooth01(clampf((_t - speech_delay) / maxf(speech_in, 0.01), 0.0, 1.0))
	if _speech == null:
		return
	_speech.modulate.a = s
	_speech.position = _speech_home + Vector2(-46.0 * (1.0 - s), 0.0)


## 云什么时候起：奶奶最后一句念完之后。句数变了它自己往后挪，不用手调常量
func cloud_start() -> float:
	var n := _lines.size() if not _lines.is_empty() else 1
	return speech_delay + float(n) * line_hold + cloud_gap


func _apply_cover() -> void:
	_cover = clampf((_t - cloud_start()) / maxf(cover_seconds, 0.01), 0.0, 1.0)
	if _cover <= 0.0:
		if _veil != null:
			_veil.visible = false
		return
	if _veil != null:
		_veil.visible = true

	# 云起的同时只把环境声撤干净，主旋律不换不断 —— 一路都是 SweetTime
	if not _amb_done:
		_amb_done = true
		if data != null and not data.sfx_tail.is_empty():
			AudioDirector.play_sfx(data.sfx_tail)
		AudioDirector.keep_music_tail(amb_fade)

	# 一条连续进度，中途没有任何等待。两条曲线共用这一个 _cover：
	#   · 升：smooth01 —— 云从画面下沿慢慢往上吞，先盖住女主的下半身与地平线
	#   · 胀：k² —— 慢起快收，后半段才铺满，末尾由纯白垫收成白屏
	# 不是「先放大一点、停住、等字幕、再盖满」：进度单调不减，台词一直挂在同一层里，
	# 云升过去才把它盖掉。
	var rise := Vfx.smooth01(_cover)
	var grow := _cover * _cover
	for i in range(_clouds.size()):
		var c := _clouds[i]
		var lag := 0.05 * float(i)
		var ri := Vfx.smooth01(clampf((rise - lag) / maxf(1.0 - lag, 0.01), 0.0, 1.0))
		var gi := clampf((grow - lag * 0.6) / maxf(1.0 - lag * 0.6, 0.01), 0.0, 1.0)
		var home: Vector2 = _cloud_home[i]
		var target := Vector2(home.x, 500.0 + 45.0 * float(i - 2))
		c.position = home.lerp(target, ri)
		c.scale = Vector2.ONE * lerpf(1.0, _cloud_to[i], gi)
	if _white != null:
		_white.modulate.a = Vfx.smooth01(clampf(
				(_cover - white_from) / maxf(1.0 - white_from, 0.01), 0.0, 1.0))

	if _cover >= 1.0 and not _done:
		_done = true
		cover_done.emit()


## 给关卡入口 await：没触发过（smoke 直接 finish / 读档）就立即放行
func wait_until_covered() -> void:
	if not _started or _done:
		return
	await cover_done


## 给探针看：云覆盖的进度，必须是单调不减、一口气走到 1
func cover() -> float:
	return _cover


func is_playing() -> bool:
	return _started and not _done
