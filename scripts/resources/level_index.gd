class_name LevelIndex
extends Resource
## 关卡总表：LevelDirector 按这里登记的顺序播完整个梦。
## 加一关 = 新建 level_memory_04.tres 并塞进这个数组，不写任何路径字符串。

@export var levels: Array[Resource] = []


func level_list() -> Array[LevelData]:
	var out: Array[LevelData] = []
	for r in levels:
		var d := r as LevelData
		if d != null:
			out.append(d)
	return out


func find(level_key: StringName) -> LevelData:
	for d in level_list():
		if d.level_key == level_key:
			return d
	return null


func index_of(level_key: StringName) -> int:
	var all := level_list()
	for i in range(all.size()):
		if all[i].level_key == level_key:
			return i
	return -1
