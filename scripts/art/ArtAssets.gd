class_name ArtAssets
extends RefCounted
## 占位素材注册表。
## 所有美术资源都是 assets/art/ 下独立的 PNG（由 tools/gen_art.py 生成），
## 换正式美术时同名覆盖文件即可，代码、热区、构图参数都不用动。

const DIR := "res://assets/art/"

# 背景
const BG_ROOM := "bg_room"
const BG_KITCHEN := "bg_kitchen"
const BG_YARD := "bg_yard"
const BG_SKY_GRASS := "bg_sky_grass"

# 道具
const MUSIC_BOX_BODY := "prop_music_box_body"
const MUSIC_BOX_LID := "prop_music_box_lid"
const DANCER := "prop_dancer"
const BASKET := "prop_basket"
const WATERMELON := "prop_watermelon"
const NOTEBOOK := "prop_notebook"
const GLASSES := "prop_glasses"
const PAPER := "prop_paper"
const SOCK := "prop_sock"
## 晾衣绳上那四件：毛巾 → T 恤 → 吊带裙 → 长裙（长度递增，见 interact_sort.gd）
const TOWEL := "prop_towel"
const SHIRT := "prop_shirt"
const SKIRT := "prop_skirt"
const DRESS := "prop_dress"
const SHEET := "prop_sheet"
const PEG := "prop_clothespin"
const HAND := "prop_hand"
const MAT := "prop_mat"
## 八音盒的发条钥匙（正式美术新增）：蝴蝶柄 / 直条各一把，摆在桌面上
const WINDING_KEY_BUTTERFLY := "prop_winding_key_butterfly"
const WINDING_KEY_STRAIGHT := "prop_winding_key_straight"
## 院子里那根晾衣绳（正式美术换成了一张贴图，不再由 interact_sort.gd 画）
const LAUNDRY_LINE := "laundry_line"
const CLOUD_A := "prop_cloud_1"
const CLOUD_B := "prop_cloud_2"
const CLOUD_C := "prop_cloud_3"
const SUN_RED := "prop_sun_red"
const SUN_GREEN := "prop_sun_green"

## 八音盒那五颗按顺序点亮的八分音符（五颗共用这一张，靠缩放/调色区分状态）
const UI_NOTE := "ui_note_eighth"

# 特效
const FX_GLOW := "fx_glow_soft"
const FX_RAYS := "fx_rays"
const FX_SPARK := "fx_spark"

static var _cache: Dictionary = {}


static func tex(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var path := DIR + id + ".png"
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	else:
		push_warning("缺少占位素材：" + path)
	_cache[id] = t
	return t


static func size_of(id: String) -> Vector2:
	var t := tex(id)
	return t.get_size() if t != null else Vector2.ZERO
