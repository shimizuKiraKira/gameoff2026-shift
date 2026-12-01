class_name DialogueLine
extends Resource
## 一句旁白。纯数据：文本、停留时长、字号档位、出现前的静默。
## 所有旁白都挂在 LevelData.opening_lines 或 InteractData.completion_lines 里，
## 脚本里不出现任何面向玩家的句子。

## 屏幕上的这句话（英语）
@export_multiline var text: String = ""

## 这句话在屏幕上停留多久（秒）
@export_range(0.5, 12.0, 0.1) var hold: float = 3.0

## true = 大字号主句；false = 小字号补白
@export var big: bool = true

## 说这句话之前先安静多久（秒），用来控制节奏
@export_range(0.0, 8.0, 0.05) var delay_before: float = 0.0

## 说话人（英语 key）。空 = 没有名牌。
## 只在 LevelData.dialogue_box = true 的关卡里有意义 —— 那句话会画进对话框，
## 名牌上写这个名字；底部旁白那套不画名牌，填了也看不见。
@export var speaker: String = ""
