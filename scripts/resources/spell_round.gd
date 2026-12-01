class_name SpellRound
extends Resource
## 一轮拼句：若干字块（按正确语序）+ 这一轮拼好之后爸爸说的那句话。
##
## 第二关「把被风吹散的话拖回来」用它：加一句话 = 在 InteractData.rounds 里多放一份这个资源，
## 交互脚本一行都不用改。

## 字块文案的 key（也是 Loc 的 key），顺序即正确语序。
## 分块要按语义切，让中英两种语言能共用同一套块数（英文 "Hold on" 对中文「抓紧了」）。
@export var words: Array[String] = []

## 这一句拼好之后说的话（Array[DialogueLine]）；留空则不说
@export var lines: Array[Resource] = []


func word_count() -> int:
	return words.size()


func line_list() -> Array[DialogueLine]:
	var out: Array[DialogueLine] = []
	for r in lines:
		var l := r as DialogueLine
		if l != null:
			out.append(l)
	return out
