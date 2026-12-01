class_name MenuEntry
extends Resource
## 主菜单的一条：显示文字 + 行为 ID + 是否需要二周目。

## 行为 ID：new_game / continue / load_game / settings / quit
## （由 MainMenu 派发，不在资源里写逻辑）
@export var action: StringName = &""

## 菜单上显示的字（英语原句，同时是 Loc 的 key）
@export var label: String = ""

## 二周目待入时替换显示的字（留空 = 不替换）。
## 「开始回忆 / 开始陪伴」就是靠这一对字段切的，代码里不写死。
@export var label_second_run: String = ""

## 两段梦都走完之后（三态）替换显示的字（留空 = 不替换）。
## 三态整页是「病床边的病房」，入梦入口念作「再次回忆」——
## 两段梦都看完了，点下去不是接着陪，而是模糊泛白回到一周目那一页
## 从头再走一遍（见 main_menu.gd）。
@export var label_third_run: String = ""

## 主次之分：美术稿上五条选项是同一个字号、同一个颜色，没有方框，
## 所以这个字段目前不影响画面，保留只为了以后想重新区分时不用改结构。
@export var primary: bool = false

## 只有通关过（二周目可用）才出现
@export var second_run_only: bool = false
