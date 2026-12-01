class_name MenuState
extends RefCounted
## 主界面三态 —— 背景图与「开始」键文案的唯一判定口。
## 场景里不要再写第二套 if，否则入口一多（结局页 / 结尾卡 / 暂停返回）必然对不上。
##
##   1 初见        第一周目还没通关
##   2 待入二周目   一周目通关了，下一次「入梦」会进病房
##   3 已结束      二周目也走完了
##
## 为什么不能只看 next_run：finish_run(2) 会把它翻回 1，
## 于是「从没玩过」与「两段梦都走完了」在 next_run 上是同一个值。
## 区分靠 cleared_run_2 —— 它是永久标记，begin_new_dream() 不会清。

const FIRST := 1
const SECOND := 2
const THIRD := 3


static func stage() -> int:
	if GameGlobal.planned_run() == 2:
		return SECOND
	return THIRD if GameGlobal.has_cleared(2) else FIRST
