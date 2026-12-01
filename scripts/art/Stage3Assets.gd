class_name Stage3Assets
extends RefCounted
## 第三大关「睡吧」的占位素材注册表。
##
## 这一关的图统一放在 assets/art/stage3/，命名以 s3_ 开头，由
## tools/gen_stage3_assets.py 生成。换正式美术时同名同画布尺寸覆盖即可 ——
## 场景、数据与逻辑都不用改。
##
## 与 ArtAssets / Stage2Assets 分开放，是为了让第三关整套素材可以一起替换或一起摘掉，
## 前两关的 id 表一点都不用动。

const DIR := "res://assets/art/stage3/"

# 背景与房间
const BG_BEDROOM := &"s3_bg_bedroom"          ## 暖黄的冬夜卧室
const BG_WHITE := &"s3_bg_white"              ## 同一间屋子，被白光洗过
const QUILT := &"s3_quilt"                    ## 盖在身上的被子（前景，视差最大）
const CABINET := &"s3_cabinet"                ## 床头柜
const LAMP := &"s3_lamp"                      ## 台灯（灯罩本身，光晕用 fx_glow_soft）
const MOTHER := &"s3_mother"                  ## 母亲：只有肩与头的模糊身影，不给正脸

# 梦里的手与物件
const HAND_MOTHER := &"s3_hand_mother"        ## 母亲递毛巾的手
const HAND_OPEN := &"s3_hand_open"            ## 自己摊开的掌心
const TOWEL := &"s3_towel"                    ## 凉毛巾
const BOTTLE := &"s3_bottle"                  ## 药瓶
const CAP := &"s3_cap"                        ## 瓶盖（要拧下来的那一个）
const PILL := &"s3_pill"                      ## 药片
const CANDY := &"s3_candy"                    ## 糖
const MUSICBOX := &"s3_musicbox"              ## 八音盒（发条朝向玩家）
const WIND_KEY := &"s3_wind_key"              ## 发条钥匙
const BEAR := &"s3_bear"                      ## 小熊
const SWITCH := &"s3_switch"                  ## 台灯开关

# 现实渗进来的东西
const BEDRAIL_SHADOW := &"s3_bedrail_shadow"  ## 投在墙上的平行床栏影
const SHEET_CORNER := &"s3_sheet_corner"      ## 被子的一角变成白色被单
const ICU_LIGHT := &"s3_icu_light"            ## 台灯光晕之后的 ICU 顶灯

# 结局（黑白现实）
const HOSPITAL_BED := &"s3_hospital_bed"

static var _cache: Dictionary = {}


static func tex(id: StringName) -> Texture2D:
	var key := String(id)
	if key.is_empty():
		return null
	if _cache.has(key):
		return _cache[key]
	var path := DIR + key + ".png"
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	else:
		push_warning("缺少第三关占位素材：" + path)
	_cache[key] = t
	return t


static func size_of(id: StringName) -> Vector2:
	var t := tex(id)
	return t.get_size() if t != null else Vector2.ZERO
