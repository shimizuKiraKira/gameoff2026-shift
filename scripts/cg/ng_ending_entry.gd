class_name NgEndingEntry
extends CutsceneEntry
## 二周目第五关的壳 —— 原「床帘外 · 玻璃后的妈妈 · 五」这一关被
## 《R3.6 结局字幕版》整体替换：医生告知 → 拖拽抉择 → 三段道别 CG →
## 医疗声明 → 制作名单 → 感谢游玩。
##
## 本脚本只做三件事（演出全在 NgEndingCG）：
##   1. 把子场景 NgEndingCG 的 finished 转成 CutsceneEntry.finish()
##      —— LevelDirector 收到后照常淡出、走 _show_ng_ending()
##      （finish_run(2) → 回主菜单，背景 3）。
##   2. 白幕退干净后把 _begin() 递给 CG：它的第一句台词从那一刻起算
##      0.72s，不会在黑幕里白播。
##   3. 台词、语言、音乐都不在这里碰 —— CG 自己走 Loc / Settings，
##      音乐由本关 EnvironmentState.music_path 交给 AudioDirector。

## 二周目结局 CG（移植自独立工程，见 scripts/ending/ng_ending_cg.gd）
@onready var _cg: NgEndingCG = $CG


func _on_ready() -> void:
	_cg.finished.connect(_on_cg_finished)


func _begin() -> void:
	_cg._begin()


func _on_cg_finished() -> void:
	finish()
