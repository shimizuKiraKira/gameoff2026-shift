class_name SleepBubble
extends Node2D
## 一块「手画」的不规则气泡：一张不规则底图 + 上面一行字。
##
## 这一关的台词不走屏幕底部那套字幕 —— 示意图要求话语贴在画面里，
## 形状不许是方角框（策划：可以先占位，但不能用之前的对话框）。
## 所以气泡自己管：淡入 → 停住 → 淡出，文字一律过 Loc，脚本里不存句子。
##
## 它只负责「长什么样」，什么时候说、说完做什么由关卡决定。

## 字在气泡里淡入到完全不透明要多久
@export var fade_in: float = 0.36
## 淡出到消失要多久
@export var fade_out: float = 0.42
## 字与气泡边缘留多少空
@export var padding: Vector2 = Vector2(34.0, 20.0)
## 深色底上的描边气泡用白字；白底气泡用墨色字
@export var light_text: bool = false
## 字号（大对话框用 34，小提示用 26）
@export var font_size: int = 26
## 淡入到的峰值透明度。夜景里用的那只调到 1 以下，气泡不再是一块刺眼的纯白，
## 而是透一点底下的画进去。默认 1.0 —— 其余气泡观感不变。
@export var peak_alpha: float = 1.0

@onready var skin: Sprite2D = $Skin
@onready var label: Label = $Text

var _tw: Tween = null
## 当前这句的 Loc key。`say` / `hold_open` / `set_line` 记下它，语言一换就重取；
## `hold_text` / `set_text` 吃的是**已经本地化好**的整句（3.5 的拼句），
## 没有 key 可查，记空即可 —— 切语言时不去动它，避免把整句换成单条词条。
var _key: String = ""


func _ready() -> void:
	modulate.a = 0.0
	label.add_theme_font_override("font", Fonts.title())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color",
			Color(0.98, 0.97, 0.94) if light_text else Color(0.17, 0.15, 0.13))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not Loc.language_changed.is_connected(_on_language_changed):
		Loc.language_changed.connect(_on_language_changed)


## 换底图（不同的段落用不同尺寸/描边方式的气泡）
func set_skin(texture: Texture2D) -> void:
	skin.texture = texture
	if texture == null:
		return
	var s := texture.get_size()
	label.size = Vector2(s.x - padding.x * 2.0, s.y - padding.y * 2.0)
	label.position = -label.size * 0.5
	label.pivot_offset = Vector2.ZERO


## 说一句：淡入 → 停 hold 秒 → 淡出。`key` 是英文原句，译文在 strings.json。
func say(key: String, hold: float = 2.6) -> void:
	if key.strip_edges().is_empty():
		return
	_key = key
	label.text = Loc.t(key)
	await _fade(peak_alpha, fade_in)
	await get_tree().create_timer(hold, false).timeout
	await _fade(0.0, fade_out)


## 挂住不消失（3.3 / 3.4 那种要走流程才收的台词）
func hold_open(key: String) -> void:
	_key = key
	label.text = Loc.t(key)
	await _fade(peak_alpha, fade_in)


## 同 hold_open，但吃的是**已经本地化好**的整句：3.5 三张字块集齐后用，
## 沿用逐字拼出来的那句话，不再换成 strings.json 里的固定文案（换句会连
## 语序和标点一起跳）。字已经是现成的，所以不重走淡入，只把气泡按住。
func hold_text(text: String) -> void:
	if text.strip_edges().is_empty():
		return
	_key = ""
	label.text = text
	await _fade(peak_alpha, fade_in)


## 不重新淡入，直接把气泡上的字换掉（3.8 填进「睡吧」之后同一只气泡换句子）
func set_line(key: String) -> void:
	_key = key
	label.text = Loc.t(key)


## 同 set_line，但吃的是**已经本地化好**的一句话（3.5 逐字填字块用：
## 那句是按点击顺序现拼的，没有固定 key 可查，拼的时候各字已各自过过 Loc）。
## 立即显字，不走淡入 —— 淡入会让新到的字晚半拍才看得清，读起来像卡了一下。
func set_text(text: String) -> void:
	_key = ""
	label.text = text


## 只剩当前这句是「原文 key」时才跟着换 —— 3.5 那种现拼的句子没有 key，
## 语言切换后仍保留点击当时拼好的那一版，不去乱换成别的台词。
func _on_language_changed(_code: String) -> void:
	if not _key.is_empty():
		label.text = Loc.t(_key)


## 已经挂住的那句悄悄退场
func release(hold_extra: float = 0.0) -> void:
	if hold_extra > 0.0:
		await get_tree().create_timer(hold_extra, false).timeout
	await _fade(0.0, fade_out)


## 只**启动**淡出、不等它走完。3.3 收尾要让「气泡消失」和「白闪换画面」同一拍
## 结束，两条 tween 必须并排跑；调用方拿返回的 tween 去 await finished。
func start_release(dur: float = -1.0) -> Tween:
	return _start_fade(0.0, dur if dur > 0.0 else fade_out)


func is_open() -> bool:
	return modulate.a > 0.01


## 临时压低这一只气泡的存在感：夜景里纯白纸片太跳，调低峰值透明度并染一点暖灰。
## 只改 rgb 与 peak_alpha（_fade 只碰 modulate:a，互不干扰），后续 say/hold_open
## 自然淡到新的峰值；不动字号 / padding / 位置。
func set_soft_look(peak: float, tint: Color) -> void:
	peak_alpha = peak
	modulate.r = tint.r
	modulate.g = tint.g
	modulate.b = tint.b


## 把这只气泡的淡出并到调用方的 tween 上：和黑场/换画面共用同一条 tween、
## 同一时长与曲线，才不会出现「背景已经全黑、气泡还白白地浮在上面」。
## 先掐掉自己可能还在跑的淡入/淡出，免得两条 tween 抢 modulate:a。
func release_with(tw: Tween, dur: float, trans: int = Tween.TRANS_SINE,
		ease: int = Tween.EASE_IN_OUT) -> void:
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = null
	tw.tween_property(self, "modulate:a", 0.0, dur) \
			.set_trans(trans).set_ease(ease)


func _start_fade(to: float, dur: float) -> Tween:
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(self, "modulate:a", to, dur)
	return _tw


func _fade(to: float, dur: float) -> void:
	var tw := _start_fade(to, dur)
	await tw.finished
