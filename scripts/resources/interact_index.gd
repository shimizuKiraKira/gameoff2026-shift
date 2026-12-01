class_name InteractIndex
extends Resource
## 所有交互数据的总表。
## 现在只做一件事：把全篇的 InteractData 摊平，给体检工具（validate / check_text）
## 和「某个 id 到底属于哪一关」的排查用。旧的「回忆手记」已经随注释机制一起下线。

@export var interact_datas: Array[Resource] = []


func data_list() -> Array[InteractData]:
	var out: Array[InteractData] = []
	for r in interact_datas:
		var d := r as InteractData
		if d != null:
			out.append(d)
	return out
