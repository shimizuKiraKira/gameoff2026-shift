class_name MenuData
extends Resource
## 开始界面的全部文案：标题、菜单条目、背景。
## 界面代码只读这份资源，任何一句面向玩家的话都不写进 .gd。
##
## 作者署名不在主界面了 —— 按美术稿主界面只留标题与五条选项，
## 致谢并进「设置」面板（见 scripts/ui/settings_panel.gd）。

@export_group("Title")
## 标题跟着语言换：中文「甜梦」／英文「Sweet Dream」，字号由 MainMenu.TITLE_LOOK 定
@export var title_cn: String = "甜梦"
@export var title_en: String = "Sweet Dream"

@export_group("Background")
## 主界面三态背景，对应 MenuState.FIRST / SECOND / THIRD。
## 第一态是「草坡上的女主」，二态是病房封面（二周目封面.png）；三态仍是旧占位图。
@export var bg_stage_1: Texture2D = null
@export var bg_stage_2: Texture2D = null
@export var bg_stage_3: Texture2D = null

@export_group("Items")
## 菜单条目（Array[MenuEntry]），顺序即显示顺序
@export var entries: Array[Resource] = []


func entry_list() -> Array[MenuEntry]:
	var out: Array[MenuEntry] = []
	for r in entries:
		var e := r as MenuEntry
		if e != null:
			out.append(e)
	return out


## 三态取图。stage 越界时退回第一张，避免空背景。
func background_for(stage: int) -> Texture2D:
	match stage:
		2:
			return bg_stage_2 if bg_stage_2 != null else bg_stage_1
		3:
			return bg_stage_3 if bg_stage_3 != null else bg_stage_1
		_:
			return bg_stage_1
