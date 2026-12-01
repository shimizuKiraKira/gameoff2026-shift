class_name EnvironmentState
extends Resource
## 一关的环境状态：梦境滤镜参数 + 三条音频轨的电平/音高。
## 关卡切换时由 LevelDirector 读这份资源推给全局滤镜与音频层，
## 任何脚本里都不再出现硬编码的颜色、模糊值或 dB 数。

@export_group("Dream Filter")
@export_range(0.0, 5.0, 0.01) var blur: float = 0.0
@export_range(0.0, 1.0, 0.01) var white: float = 0.0
@export_range(0.0, 1.0, 0.01) var desat: float = 0.0
@export_range(0.0, 1.0, 0.01) var vignette: float = 0.45
@export_range(0.0, 0.2, 0.001) var grain: float = 0.026

## 旁白字色：0 = 暖褐（默认），1 = 深墨（浅底场景，比如二周目的病房）
@export_range(0.0, 1.0, 0.01) var narration_ink: float = 0.0

@export_group("Opening Focus Pull")
## > 0 时，进关会从「冷白失焦」慢慢对焦到本状态（只给第一关用）
@export_range(0.0, 12.0, 0.1) var focus_duration: float = 0.0
## 起始冷白强度
@export_range(0.0, 1.0, 0.01) var focus_from_white: float = 0.42

@export_group("Ambience")
## 表层：八音盒主旋律
## -60 = 这一关开场不要音乐（一周目第一关五颗音符点完之前、二周目第一关
## 发条拧满之前、「睡吧」3.1 的黑场）：进来就把主旋律收干净，等关卡自己
## 在该起的一拍调 AudioDirector.start_level_music() 或 play_music()。
## 起哪首只看下面的 music_path，绝不重播主界面带过来的那条流。
@export_range(-60.0, 0.0, 0.5) var music_db: float = -16.0
## 表层：蝉鸣 / 环境
@export_range(-60.0, 0.0, 0.5) var cicada_db: float = -26.0
## 现实层：ICU 监护仪（几乎听不见，但一直在）
@export_range(-60.0, 0.0, 0.5) var monitor_db: float = -40.0
## 现实层音高（< 1 = 心跳慢下来）
@export_range(0.5, 1.5, 0.01) var monitor_pitch: float = 1.0
## 交叉淡入时长
@export_range(0.2, 8.0, 0.1) var fade: float = 2.0

@export_group("Overrides")
## 这一关自己的主旋律（留空 = 沿用全篇默认的 SweetTime / bgm_sweettime.wav）。
## 前两大部分统一指 bgm_sweettime.wav，第三关「睡吧」用独立的一条摇篮曲
## （策划书要求不复用前两关的音乐）。默认曲绝不会是开始界面那条。
@export_file("*.wav", "*.ogg") var music_path: String = ""
## 这一关自己的环境层（留空 = 不启用）。冬夜的房间底噪 / 钟表滴答走这一轨，
## 与「蝉鸣」分开，免得拿夏天的院子声去填冬天的卧室。
@export_file("*.wav", "*.ogg") var amb_path: String = ""
## 上面那条环境层的电平
@export_range(-60.0, 0.0, 0.5) var amb_db: float = -26.0
## 这一关自己的现实层音轨（留空 = 沿用全篇的 amb_monitor）。
## 二周目的「滴」是另录的一条，比一周目更慢、更远。
@export_file("*.wav", "*.ogg") var monitor_path: String = ""
