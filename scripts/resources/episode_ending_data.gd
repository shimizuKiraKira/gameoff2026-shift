class_name EpisodeEndingData
extends Resource
## 结局页的全部内容与时序。
##
## 一周目的结束不是「白光落在奶油色上」，而是全片第一次真正的黑屏：
##   黑屏静默（至少 3 秒）→ 妈妈的哭声 → 画面正中说那句「家属，节哀吧」→ 回主菜单。
##
## 画面只有纯黑 + 正中一行纯白文字（字号与位置在 episode_ending.gd / EpisodeEnding.tscn 里），
## 这里只存字与时序；想改节奏就改这份资源，不用碰 .gd。

@export_group("Text")
## 医生说的那句话（现在落在画面正中）
@export_multiline var subtitle: String = ""
## 可以点走之后，最下面那行很轻的提示
@export_multiline var prompt: String = ""

@export_group("Timing")
## 黑屏完全静默多久（策划书：至少 3 秒）
@export_range(1.0, 20.0, 0.1) var black_hold: float = 5.0
## 黑屏里第一声哭出来之后，隔多久让 Wane 起
@export_range(0.0, 5.0, 0.05) var sob_lead: float = 0.7
## Wane 起了之后再等多久，底部那只对话框开始浮出来
@export_range(0.0, 8.0, 0.1) var subtitle_delay: float = 1.2
## 对话框与这句话淡入用多久
@export_range(0.4, 8.0, 0.1) var reveal_time: float = 2.6
## 字幕落定之后再等多久允许点走
@export_range(0.0, 10.0, 0.1) var prompt_delay: float = 2.4
## 第二声哭（留空则只哭一次）
@export_range(0.0, 12.0, 0.1) var sob_again_delay: float = 3.4
