class_name SettingsPanel
extends Control
## 设置面板：语言 / 音乐 / 音效。
##
## 主菜单与暂停界面共用同一个场景。它只读写 Settings（Autoload），
## 不关心自己盖在谁上面 —— 关掉时发 closed，由父级决定恢复什么。
##
## 所有文案都是 key，句子在 resources/localization/strings.json。

signal closed

@onready var veil: ColorRect = $Veil
@onready var card: Panel = $Card
@onready var title_label: Label = $Card/Margin/VBox/Title
@onready var lang_label: Label = $Card/Margin/VBox/LangRow/LangLabel
@onready var lang_buttons: HBoxContainer = $Card/Margin/VBox/LangRow/LangButtons
@onready var music_label: Label = $Card/Margin/VBox/MusicRow/MusicLabel
@onready var music_slider: SoftSlider = $Card/Margin/VBox/MusicRow/MusicSlider
@onready var music_value: Label = $Card/Margin/VBox/MusicRow/MusicValue
@onready var sfx_label: Label = $Card/Margin/VBox/SfxRow/SfxLabel
@onready var sfx_slider: SoftSlider = $Card/Margin/VBox/SfxRow/SfxSlider
@onready var sfx_value: Label = $Card/Margin/VBox/SfxRow/SfxValue
@onready var credits_title: Label = $Card/Margin/VBox/CreditsTitle
@onready var credit_roles: Array[Label] = [
	$Card/Margin/VBox/CreditsBlock/CreditGrid/RoleArt,
	$Card/Margin/VBox/CreditsBlock/CreditGrid/RoleMusic,
]
@onready var close_button: Button = $Card/Margin/VBox/Close

## 署名两行只有「角色」随语言换；姓名 Firmiana / ShimizuKiraKira 两种语言都一样，
## 直接写在场景里（CreditsBlock/CreditGrid/NameArt、NameMusic），不经过这里。
const CREDIT_ROLE_KEYS: Array[String] = [
	"ui.settings.credit_art",
	"ui.settings.credit_music",
]

var _is_open: bool = false
var _tw: Tween = null


func _ready() -> void:
	visible = false
	modulate.a = 0.0
	card.add_theme_stylebox_override("panel", UiStyle.card_style(0.90))
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	veil.gui_input.connect(_on_veil_input)

	_setup_button(close_button)
	close_button.pressed.connect(close)

	music_slider.value_changed.connect(_on_music_changed)
	music_slider.drag_ended.connect(_commit)
	sfx_slider.value_changed.connect(_on_sfx_changed)
	sfx_slider.drag_ended.connect(_commit)

	Loc.language_changed.connect(_on_language_changed)
	Settings.changed.connect(_refresh_values)

	_build_language_buttons()
	refresh_text()
	_refresh_values()


func is_open() -> bool:
	return _is_open


func open() -> void:
	_is_open = true
	visible = true
	modulate.a = 0.0
	refresh_text()
	_refresh_values()

	card.pivot_offset = card.size * 0.5
	card.scale = Vector2(0.985, 0.985)
	_kill_tween()
	_tw = create_tween().set_parallel(true)
	_tw.tween_property(self, "modulate:a", 1.0, 0.32) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tw.tween_property(card, "scale", Vector2.ONE, 0.42) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func close() -> void:
	if not _is_open:
		return
	_is_open = false
	Settings.save_now()
	_kill_tween()
	_tw = create_tween()
	_tw.tween_property(self, "modulate:a", 0.0, 0.24) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tw.tween_callback(func() -> void:
		visible = false
		closed.emit())


func close_now() -> void:
	_is_open = false
	_kill_tween()
	visible = false
	modulate.a = 0.0


# ---------------------------------------------------------------- 文案

func refresh_text() -> void:
	title_label.text = Loc.t("ui.settings.title")
	lang_label.text = Loc.t("ui.settings.language")
	music_label.text = Loc.t("ui.settings.music")
	sfx_label.text = Loc.t("ui.settings.sfx")
	credits_title.text = Loc.t("ui.settings.credits")
	for i in credit_roles.size():
		credit_roles[i].text = Loc.t(CREDIT_ROLE_KEYS[i])
	close_button.text = Loc.t("ui.settings.close")


func _on_language_changed(_code: String) -> void:
	refresh_text()
	_build_language_buttons()


func _build_language_buttons() -> void:
	for child in lang_buttons.get_children():
		lang_buttons.remove_child(child)
		child.queue_free()

	for code in Loc.languages():
		var b := UiStyle.button(Loc.t("ui.lang." + code), 20)
		b.custom_minimum_size = Vector2(112, 40)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		UiStyle.set_button_selected(b, code == Settings.language)
		b.pressed.connect(_choose_language.bind(code))
		lang_buttons.add_child(b)


func _choose_language(code: String) -> void:
	Settings.set_language(code)
	refresh_text()
	_build_language_buttons()


# ---------------------------------------------------------------- 音量

func _on_music_changed(v: float) -> void:
	Settings.set_music(v)
	_refresh_values()


func _on_sfx_changed(v: float) -> void:
	Settings.set_sfx(v)
	_refresh_values()


func _commit() -> void:
	Settings.save_now()


func _refresh_values() -> void:
	music_slider.set_value(Settings.music)
	sfx_slider.set_value(Settings.sfx)
	music_value.text = "%d%%" % int(round(Settings.music * 100.0))
	sfx_value.text = "%d%%" % int(round(Settings.sfx * 100.0))


# ---------------------------------------------------------------- 样式 / 关闭

func _setup_button(b: Button) -> void:
	if b == null:
		return
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_color_override("font_color", UiStyle.BODY)
	b.add_theme_color_override("font_hover_color", UiStyle.INK)
	b.add_theme_color_override("font_pressed_color", UiStyle.INK)
	b.add_theme_stylebox_override("normal", UiStyle.rounded(Color(0, 0, 0, 0), 12))
	b.add_theme_stylebox_override("hover",
			UiStyle.rounded(Color(1.0, 0.975, 0.935, 0.70), 12))
	b.add_theme_stylebox_override("pressed",
			UiStyle.rounded(Color(1.0, 0.955, 0.895, 0.90), 12))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _on_veil_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		close()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return
	var k := event as InputEventKey
	if k != null and k.pressed and k.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


func _kill_tween() -> void:
	if _tw != null and _tw.is_valid():
		_tw.kill()
