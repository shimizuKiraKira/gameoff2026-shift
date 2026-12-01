class_name CutsceneEntry
extends Node2D
## CG / 过场段的根节点 —— 和 LevelEntry 平级的那一层薄壳。
##
## 它和关卡的差别只有一句：**这一场没有交互，所以「演完了」由它自己喊**。
## 剩下的全部照旧，一件都不搬到脚本里来：
##   · LevelData 仍由 LevelDirector 注入（场景不内嵌资源，避免资源环）
##   · 白转场、环境滤镜、音频、下一关是谁，仍然只归 LevelDirector
##   · 台词仍然来自 LevelData.opening_lines，一句都不写在这里
##
## 子类只要实现两件事：
##   _on_ready()  —— 建自己的画面（此时 level_data 已经到了，但还没开演）
##   _begin()     —— 从第 0 秒开始演；演完调 finish()
##
## 注意：这里是**没有** saved / unlocked / solved 这些概念的。CG 不进存档进度，
## 也不该被玩家「做一半」——它是一条时间轴，进来就从头上放。

## 这一场演完了（LevelDirector 收到后照常淡出、装下一关）
signal level_local_finished

@export var level_data: LevelData

var _started: bool = false
var _finished: bool = false


func _ready() -> void:
	_on_ready()
	if level_data == null:
		push_error("CutsceneEntry 没有绑定 LevelData：" + name)
		return
	LevelDirector.register_cutscene(self, level_data)


## 子类的「搭景」钩子（此时还没开演，画面应该已经是第 0 秒的样子）
func _on_ready() -> void:
	pass


## 由 LevelDirector 在白转场退干净之后调用。禁止重入：
## 读档、重播、二次 register 都不会让它从中间再开一次头。
func play_cutscene() -> void:
	if _started or _finished:
		return
	_started = true
	_begin()


## 子类的「开演」钩子。自己用 _process 推时间轴，演完调 finish()。
func _begin() -> void:
	pass


## 演完这一场。重复调用无害 —— 时间轴跑到头可能会连着触发两次。
func finish() -> void:
	if _finished:
		return
	_finished = true
	level_local_finished.emit()
