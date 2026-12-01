class_name Fonts
extends RefCounted
## 字体单例：正文/UI/开始界面标题用 PF 频凡胡涂体；
## 开始界面与暂停菜单的选项用「今年也要加油鸭」；关卡里的手写字仍用马善政楷书。
## 界面（Label / Theme）与所有 draw_string 文字都取这里，保证字族可控。

const PATH := "res://assets/fonts/PFanHuTuTi.ttf"
const TITLE_PATH := "res://assets/fonts/MaShanZheng-Regular.ttf"
## 开始界面的小选项专用（猫啃网「今年也要加油鸭」，个人与企业均可免费商用）。
const MENU_ITEM_PATH := "res://assets/fonts/JinNianYeYaoJiaYouYa.ttf"
## 选项字重补偿：0 = 字库原样，1 = 明显加粗。0.2 对得上美术稿的笔画
const MENU_ITEM_EMBOLDEN := 0.2

static var _font: Font = null
static var _title_font: Font = null
static var _menu_item_font: Font = null


static func story() -> Font:
	if _font == null:
		_font = load(PATH)
	return _font


## 正文/UI 与旁白共用同一字体，保留两个入口方便以后想换字体时只改一处。
static func ui() -> Font:
	return story()


## 主标题专用：手写书法体（马善政楷书，OFL）。
## 字体文件缺失时退到系统楷体（Windows: KaiTi / macOS: Kaiti SC），再兜底回正文字体，
## 这样换字体 / 移植平台都不会白屏。
static func title() -> Font:
	if _title_font == null:
		if ResourceLoader.exists(TITLE_PATH):
			_title_font = load(TITLE_PATH) as Font
		if _title_font == null:
			var sys := SystemFont.new()
			sys.font_names = PackedStringArray([
					"KaiTi", "楷体", "STKaiti", "Kaiti SC", "BiauKai", "DFKai-SB"])
			sys.fallbacks = [story()]
			_title_font = sys
	return _title_font


## 开始界面的大标题：按美术稿用 PF 频凡胡涂体（与正文同一份文件，单独留一个入口，
## 以后只换开始界面标题不会牵动关卡里的手写字）。
static func menu_title() -> Font:
	return story()


## 开始界面 / 暂停菜单的小选项：「今年也要加油鸭」。
## 美术稿上的字比字库默认略粗一档，所以用 FontVariation 加一点字重（不去改字体文件）。
## 文件缺失时退到正文字体，界面不至于空字。
static func menu_item() -> Font:
	if _menu_item_font == null:
		var base: Font = null
		if ResourceLoader.exists(MENU_ITEM_PATH):
			base = load(MENU_ITEM_PATH) as Font
		if base == null:
			push_warning("[Fonts] 缺少选项字体：" + MENU_ITEM_PATH)
			base = story()
		var fv := FontVariation.new()
		fv.base_font = base
		fv.variation_embolden = MENU_ITEM_EMBOLDEN
		_menu_item_font = fv
	return _menu_item_font
