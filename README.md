# 《甜梦》Sweet Dream

2D 第一人称叙事解谜。ICU 小女孩的甜梦：温暖、明亮、轻盈，现实线索藏在回忆里。
无恐怖、无惊吓、无失败、无计时、无惩罚。

八个梦境段落（第一部分 5 关 + 第二部分 3 关）+ 末尾一段「风筝飞走」CG + 开始界面 + 结局页，
一周目／二周目双层叙事。
美术与占位音频由脚本生成（占位级，接口预留），风的两段素材来自 CC0 / CC-BY 免费音效库（见「八、美术与音频」），
可直接进引擎跑通「菜单 → 八关 → 风筝飞走的 CG → 结局 → 再次入梦」。

---

## 运行

用 Godot 4.7 打开本目录（`project.godot`），F5 运行。

基准分辨率 1280×720，拉伸模式 `canvas_items` / `expand`，窗口缩放自适应。

## 操作

| 操作 | 说明 |
| --- | --- |
| 鼠标左键 | 唯一交互手段（点 / 拖 / 按住） |
| `Esc` | 暂停菜单（继续 / 存档 / 读档 / 设置 / 返回主菜单）；在设置、存档位里按 `Esc` 逐层退回 |

---

## 一、解耦分层

一句话：**数据在 `.tres`，逻辑在 Autoload，画面在 `.tscn`，三者互不认识。**

```
数据 Data          resources/*.tres        纯配置，没有一行逻辑
  ↓ 被读取
逻辑 Logic         scripts/autoload/*.gd   只认 id，不认节点名、不认场景路径
  ↓ 下发指令
表现 Presentation  scenes/*.tscn           只摆画面，文案全部从数据里取
```

### 只有五个 Autoload

| Autoload | 职责 | 绝不做什么 |
| --- | --- | --- |
| `GameGlobal` | 存档（JSON）、周目、已完成交互、已收集注释、三个手动存档位 | 不碰节点、不碰音频 |
| `AudioDirector` | 三层环境音 + 音效池 + 二周目现实层增益、音频总线音量 | 不知道第几关 |
| `Loc` | 全篇唯一取词口 `Loc.t(key)`，en / zh 双列文本表 | 不存任何一句文案 |
| `Settings` | 玩家偏好：语言、音乐 / 音效音量（独立 JSON，不随存档走） | 不碰关卡 |
| `LevelDirector` | 关卡装载、全局转场、旁白、高亮、二周目注释、暂停层 | 不写剧情、不判对错 |

### 硬约束（重构时立下的规矩）

- 脚本里**没有一个关卡场景路径**：`LevelData.scene` 指向 `PackedScene`，关卡由 `LevelDirector` 异步装载。
  剩下的 `preload` 只有框架自己的全局 UI（转场 / 旁白 / 滤镜 / 高亮 / 二周目注释 / 结局页）—— 它们是**结构**，不是内容。
- 脚本里**没有一句面向玩家的话**：全部来自 `resources/`（`MenuData` / `LevelData` / `InteractData` / `EndingData`）。
- **没有 `$"../xxx"` 向上找节点**：交互只 `emit` 信号，跨层需求走 `LevelDirector` 的信号 / 方法。
- **存档不认节点名**：所有交互有全局唯一的 `interact_id`（`&"mem01_basket"`），存档、注释、顺序全按 id 走。

---

## 二、数据模型（`scripts/resources/`）

| Resource | 管什么 |
| --- | --- |
| `LevelData` | 关卡键、标题、`scene`、`interact_order`、开场／收尾台词、`EnvironmentState` |
| `InteractData` | 一件交互的全部：标题、提示、选项、拼句轮次、完成台词、二周目注释、音效组、节奏 |
| `InteractOption` | 一个选项：文案、贴图 id、正确与否、彩蛋 `variant`、选错的话、只看一眼（`hold_preview`）、做出什么（`produced_art`） |
| `SpellRound` | 拼句的一轮：按正确语序排好的 `words` + 这一轮念的词 |
| `DialogueLine` | 一句台词：文本、停留时长、是否大字、前置延迟 |
| `EnvironmentState` | 关卡环境：模糊／白化／去色／暗角／颗粒、聚焦时长、三层音量 |
| `LevelIndex` / `InteractIndex` | 总表：关卡顺序、全篇注释清单（「回忆手记」直接读它） |
| `MenuData` | 菜单标题、五个条目、底部提示、关于页、手记页的全部文案 |
| `EndingData` | 结局标题、副题、台词、点击提示 |

加一件交互 = 新建一个 `InteractData.tres` + 在关卡场景里摆一个预制体 + 把 id 写进 `LevelData.interact_order`。**不用改任何脚本。**

### 「看一眼再退回去」这条支线

「选绿太阳 / 选雾 / 选床」都是同一种东西：**不是答错，是允许玩家先看看会怎样。**
它完全由数据开关驱动，预制体与关卡各管一半：

- 数据：`InteractOption.hold_preview = true` + `preview_hint`（退回时说的那句话）。
- 预制体：演完之后调 `announce_reverted(variant)` —— 不写 `_completed`、不发 `interact_completed`，
  只把 `_answered` 清掉、把提示语放回来（子类在 `_on_reverted()` 里收自己的画面）。
- 关卡：`LevelDirector.interact_reverted` 一到，景自己把刚才演的东西收回去
  （绿太阳落下、雾散、天亮）。所以「选绿 → 选暖」可以反复来回，不留残余。

---

## 三、一周目 / 二周目

二周目**不是**同一批场景的第二种读法，而是**另一套场景**：三关 PICU + 结局 CG，全篇黑白，
玩家从「做梦的小女孩」变成床边的大人（奶奶 / 爸爸 / 护士→妈妈）。

```
一周目  resources/index/level_index.tres     → scenes/levels/*.tscn      八关 + CG
二周目  resources/index/level_index_ng.tres  → scenes/levels_ng/*.tscn   病房三关 + 结局 CG
```

`LevelDirector` 仍是唯一的调度器（它本来就只认关卡键、不认场景路径），
只是从「一张表」变成「按 `LevelData.run_kind` 选表」。

### 入口：入梦就是切换

菜单**没有**第二个入口。点「入梦」进哪一段梦，只由存档里的 `next_run` 决定：

```
新档 → 一周目 ；一周目通关 → 二周目 ；二周目通关 → 一周目 …… 1-2-1-2
```

- 判定只有一个：`GameGlobal.planned_run()`（`next_run`，一周目没通关时永远是 1）。
- 一段梦走到结尾时 `finish_run(run)` 把 `next_run` 翻成 `3 - run`。
- 暗示在菜单背景上：`MenuState.stage()` 把状态折成三档，`MenuData.bg_stage_1/2/3` 各挂一张图；
  「开始」那一条的字也跟着变（`MenuEntry.label_second_run`）。
  底部那行周目提示（「梦又回到那一夜」等）已下线，只剩固定署名。
- 二周目通关后整页也变黑白：`MainMenu._apply_tone()` 打开全局去饱和。

### 两段梦的账分开记

- `completed`（一周目）/ `completed_ng`（二周目）：`is_interact_done(id, run)` 各查各的。
  混成一本账的话，一周目做完的 id 会让二周目「整关跳过」。
- 手动存档带上 `run`，两段梦**互不可读档**（`restore_snapshot` 先比对周目再装关）。

### 旧二周目已下线

`InteractData.second_run_note`、`SecondRunNote.tscn`、`AudioDirector` 的
「现实层 +7 dB / 音高 0.97」、回忆手记 —— 全部移除（注释层挪进 `_removed/ng_legacy/`）。
二周目不再「在旧场景上浮一行字」，它有自己的场景、自己的音乐、自己的交互。

### 黑白场景的两个专门处理

1. **高亮**：加法柔光压在白被单上等于没有。`InteractNg_Prop` 另画一圈很淡的**暗**呼吸环。
2. **旁白**：`EnvironmentState.narration_ink`（0 = 暖褐，1 = 深墨）。病房设 1.0，
   一周目不填 → 行为完全不变。

### 前两关的引导层（方向箭头 + 闲置招手）

二周目一个字的提示都不给，所以「这个能转吗、往哪转」和「现在该碰哪一件」全靠画面自己说：

- **方向箭头（常驻）**：发条画一圈顺时针弧箭头（缺口在 12 点，沿途 3 个小箭 + 一个沿弧走的光点），
  拖到某处画「本体 → 落点」的虚线箭头，擦画方向线 + 箭头尖，按住画一支朝下指着图标，
  点小零件画一圈收拢的细环。深色面板（呼吸机放大层）上颜色自动翻成浅线 + 黑影。
- **闲置招手（5 秒后）**：部件本体三拍压暗 + 三道墨环外扩 + 箭头提到最实，第一次配一声 -26 dB 的
  `ng_tick`；仍不动就每 6 秒再来一次，共 3 次，之后转常亮微光。**任何一次按下 / 按键 / 换步**
  立刻收掉（鼠标移动不算 —— 一边晃光标一边卡住的时候，提示正该出来）。

阈值、表现、解除条件与常量表见 `docs/二周目_前两关_引导说明.md`；
实现在 `interact_ng_prop.gd`（`InteractNgPanel` 继承它）。

## 四、存档 · 语言 · 设置

### 手动存档（ESC 暂停里）

按 `Esc` 弹出暂停层（`PauseMenu`，全局 layer 40，树暂停、只有它自己还在动）：
继续 / 存档 / 读档 / 设置 / 返回主菜单。存档位 3 个，`user://saves/slot_N.json`，
与「自动进度」`sweet_dream_save.json`（completed / notes / 周目）互不覆盖。

- **存档记的是位置，不只是进度**：`LevelDirector.build_snapshot()` = 核心进度
  + `level_key` + 当前 `interact_id` + 每件交互 `save_state()` 的内部状态
  （八音盒记「已举起」、晾衣架记槽位顺序、填词记词卡……基类只记 solved / completed / answered）。
- **读档** = `restore_snapshot()`：先 `apply_snapshot()` 回写核心进度，再装那一关，
  逐件 `restore_state()`，然后只解锁存档里那一件 —— 所以回到的是**那间屋子里的那件交互、做到第几步**，
  不是章节开头。开场白不重播（听过的话不再念第二遍）。
- **存档闸门**：转场中（`_busy`）或某件交互正在演「做完这一下」（`is_resolving()`）时不给存 ——
  那种中间态存下来读回去没有 `finish` 可以接，会卡死。
- **与周目兼容**：`cleared` 与 `notes` 是永久账本，读旧档只做并集，不会把已解锁的二周目内容吞掉。

### 语言（数据驱动文案）

全篇脚本里**没有一句面向玩家的话**，只有 key：`label.text = Loc.t(entry.label)`。
真正的句子在 `resources/localization/strings.json`，en / zh 两列并排。
取词宽容：当前语言没有 → 退英文 → 还没有就原样返回，所以新增台词永远不会白屏，
`tools/check_text.gd` 会把漏网点名。

- 语言切换即时生效：`BaseInteract` 的提示语、旁白、二周目注释、菜单、暂停层都监听 `Loc.language_changed`。
- 新增文案的流程：往 `strings.json` 加一条（en + zh），数据里只写 key。

### 设置

`Settings` Autoload 存 `user://sweet_dream_settings.json`：`language` / `music` / `sfx`。
音量走 `AudioDirector` 建的 Music / Ambient / SFX 三条总线（线性 0–1 → dB），
关卡数据里调好的相对音量保持不变，玩家滑杆是在总线上再乘一层。
设置面板 `SettingsPanel` 主菜单与暂停层共用同一个场景。

---

## 五、目录

```
scenes/
  menu/MainMenu.tscn            唯一入口（project.godot 的 run/main_scene）
                                三态占位背景（一 / 二 / 三）+ 毛笔「甜梦」两行标题
                                + 五个等大方框条目（「开始」那条线更粗）+ 底部署名
  menu/MenuItem.tscn            文字悬浮条目（无框、hover 加深 + 极淡柔光、SINE 无弹跳）
  menu/SoftPanel.tscn           关于 / 回忆手记共用的小纸片弹窗
  ui/{PauseMenu,SettingsPanel,SaveSlotsPanel}.tscn   ESC 暂停层 / 设置 / 存档位
  levels_ng/ng_level_01_hands.tscn  二周目第一关（PICU · 奶奶），黑进场／黑收尾
  levels_ng/ng_level_02_fall.tscn   二周目第二关（PICU · 爸爸）：窗外风筝 5s → 黑 0.5s → 病房
  levels_ng/ng_level_03_rescue.tscn 二周目第三关「护士段」：三轮限时抢救 + 四次「妈妈在」
  levels_ng/ng_level_04_talk.tscn   旧·二周目第四关「床帘外 · 别让她受苦了」（已从关卡表摘除，留档）
  levels_ng/ng_level_05_goodbye.tscn 旧·二周目第五关「告别」（已不在二周目关卡表里，留档）
  cg/ng_ending_entry.tscn        二周目第四关·结局 CG 的壳（CutsceneEntry）：转发 NgEndingCG 的 finished
                                 第三关打完直接进这一关，中间不再有「床帘外」那一幕
  ending/NgEndingCG.tscn         二周目结局 CG（R3.6 移植版）：医生告知 → 把「别让她受苦了。」
                                 拖进妈妈的对话框 → 白闪 → 三段道别 CG → 黑场医疗声明 →
                                 制作名单 → 感谢游玩 → 点击回主菜单（背景 3）
                                 界面上一颗按钮、一行提示都没有：推进只认左键点击，
                                 语言走 Esc → 设置 → 语言（另留一个不显示的 L 键）
  interact_prefabs_ng/InteractNg_{MusicBox,Towel,Oximeter,Blanket}.tscn
                                    二周目第一关的四件（同一个步骤表驱动的预制体）
  interact_prefabs_ng/InteractNg_{Vent,CallBell,LeftHand,Candy}.tscn
                                    二周目第二关的四件（Vent 是只读面板，另有展开层）
  interact_prefabs_ng/InteractNg_Rescue.tscn  二周目第三关的限时抢救（一轮一件）
  interact_prefabs_ng/InteractNg_Popup.tscn   全篇唯一出字的交互：一张卡 + 一颗按钮
  global_ui/NgEndCard.tscn                    二周目结尾那行黑底白字
  levels/level_memory_01..07.tscn   七关，各自独立、可单独打开预览
  levels/level_memory_07_cry.tscn      第八关（断线之后：低头掉眼泪 → 爸爸摊开掌心给糖）
  levels/level_memory_08_sleep.tscn     第三大关「睡吧」：冬夜卧室一点一点变成 ICU 的白
                                        （台灯与台灯光晕已撤掉，墙上只剩一个开关）
  cg/cg_kite_away.tscn          CG「风筝飞走」：蓝天板 + 燕子风筝特写，断线风筝飘远，左下角念收尾那句
                                    第一部分：01..05（八音盒 → 篮子 → 填词 → 晾衣架 → 躺下看云）
                                    第二部分：06 书桌做风筝 → 07 天空放风筝（漫画分镜） → 07b 掉眼泪 / 给糖
                                              → 07c 风筝飞走（CG）→ 结局
  interact_prefabs/Interact_{Touch,Match,FillWord,Sort,Listen}.tscn   第一部分（点击 / 拖取 / 填词 / 排序 / 听）
  interact_prefabs/Interact_BasketHands.tscn                          西瓜关专用：三件道具摆在半个竹盆里，落点对齐糖糖右手掌心
  interact_prefabs/Interact_Melody.tscn                               第一关后半（点一颗、出一颗，从左到右五个八分音符）
  interact_prefabs/Interact_{Craft,Take,Choose,Spell,Reel}.tscn       第二部分（按序制作 / 伸手接 / 三选一 / 拼句 / 绕圈）
  interact_prefabs/Interact_{Towel,Dose,Blocks,Wind,Switch}.tscn       第三大关专用
                                              （拖毛巾上额头 / 拧盖吃药再吃糖 / 字块归位 / 上发条 / 关灯）
  global_ui/{GlobalTransition,NarrationBox,DialogueBubble,GameFrame,GlobalFilter,HighlightEffect}.tscn
  ending/EpisodeEnding.tscn     结局：黑屏静默 → 哭声 → 纯黑正中浮出白字「家属，节哀吧。」

scripts/
  resources/    资源类（只有 @export，没有逻辑）
  autoload/     GameGlobal / AudioDirector / Loc / Settings / LevelDirector
  interact/     BaseInteract + 十六个预制体脚本（各自实现 save_state / restore_state）
  interact_ng/  InteractNgProp（步骤表驱动：click / drag_snap / wind / wipe / hold）
                InteractNgPanel（只读面板：展开层 + 按住听清，继承 Prop）
                InteractNgRescue（限时抢救：细刻度环 + 渐快滴声 + 超时由别人接手）
                InteractNgPopup（卡片弹窗：「妈妈在」/「别让她受苦了」，可延迟解锁按钮）
                + DoseCapFocus（第三关拧瓶盖的特写，挂在 Interact_Dose 里，不是独立预制体）
  levels/       LevelEntry（关卡根）、SunReveal / KiteComicStage / NanaFan / MonitorTick（关卡自己的景与声）
  levels_ng/    NgScene01 / NgScene02 / NgScene03（护士段：病房 ⇄ 玻璃后）/
                NgScene04（床帘外 · 旧结局段，已从关卡表摘除，留档）/
                NgScene05（告别：整条时间轴，同样已摘除，留档）、
                NgMonitor（监护仪波形 + 滴）、
                NgKite（开场风筝，线只在这里画）、NgPouch（物品袋的拉链）
                BedroomStage（第三大关的景：白化 / 呼吸 / 视差）、FocusVeil（第三大关的局部对焦罩）
  cg/           CutsceneEntry（CG 根，和 LevelEntry 平级）、CgKiteAway（风筝飞走的分镜）
  menu/         MainMenu / MenuItem / SoftPanel / MenuClouds
  ui/           全局 UI 五件套 + PauseMenu / SettingsPanel / SaveSlotsPanel / SoftSlider / UiStyle + EpisodeEnding
                + NgEndCard（二周目结尾：黑底白字「糖糖，晚安」，停三秒淡出）
  art/          ArtAssets（第一关素材 id → 贴图）、Stage2Assets（第二关占位素材单一注册表）、
                Stage3Assets（第三大关素材单一注册表，前缀 s3_）、
                Vfx（特效与排版）、Art（即时绘制）
  Fonts.gd      字体单例

resources/
  level_data/    memory_01..07.tres（level_index.tres 决定播放顺序：
                 memory_04 八音盒 → memory_01 篮子 → memory_03 填词/太阳
                 → memory_02 晾衣架 → memory_05 躺下看云
                 → memory_06 书桌做风筝 → memory_07 天空放风筝（漫画分镜）
                 → memory_07_cry 掉眼泪 / 掌心里的糖
                 → memory_07_kite_away 风筝飞走（CG）
                 → memory_08 「睡吧」（第三大关））
  interact_data_ng/ ng01_musicbox / ng01_towel / ng01_oximeter / ng01_blanket
                    ng02_vent / ng02_bell / ng02_hand / ng02_candy
                    ng03_rescue_1..3 / ng03_mom_a..e / ng03_letting_go
  level_data_ng/ ng_01_hands.tres / ng_02_fall.tres / ng_03_rescue.tres
                 / ng_04_talk.tres / ng_05_goodbye.tres
  environments_ng/ env_ng_ward.tres / env_ng_fall.tres / env_ng_rescue.tres
                   / env_ng_talk.tres / env_ng_goodbye.tres
                  （desat 1.0 / narration_ink 1.0 / 后三关共用 bgm_ng_winter 与 amb_ng_picu，
                    靠 music_db / monitor_db / monitor_pitch 分层）
  interact_data/ mem01_basket / mem02_laundry / mem03_sun / mem03_clouds / mem04_musicbox / mem04_notes
                 mem06_craft / mem07_wind / mem07_reel / mem07_candy
                 （mem07_candy 挂在 memory_07_cry；mem07_thread / mem07_sentence
                   的数据文件留档，已不在关卡与交互总表里）
                 mem08_towel / mem08_medicine / mem08_words / mem08_wind / mem08_lamp / mem08_sleep
  environments/  env_kitchen / env_yard / env_meadow / env_room / env_desk / env_park / env_bedroom
                 （env_bedroom 用 EnvironmentState.music_path / amb_path 换掉主旋律与环境声，
                  所以第三关的八音盒和卧室底噪不会串到别的关）
  index/         level_index（一周目）/ level_index_ng（二周目）/ interact_index
  ui/            menu_data / episode_ending_data
  localization/  strings.json（全篇文案，en / zh 双列）
```

### 三个角色的边界

| 文件 | 只做 | 不做 |
| --- | --- | --- |
| `level_entry.gd` | 收集子节点里的 `BaseInteract`、连信号、向 `LevelDirector.register_level()` 报到 | 不知道下一关是谁 |
| `base_interact.gd` | 解锁／命中／完成，`emit interact_completed(id, variant)` | 不知道自己属于第几关 |
| `level_director.gd` | 按 `interact_order` 解锁、存档、转场、放注释 | 判断对错、写台词 |

### 画框、字幕与推进器（全局层）

| 层 | 场景 | layer | 谁在用 |
| --- | --- | --- | --- |
| 画框 | `global_ui/GameFrame.tscn` | 5 | **全游戏统一层**：进关（`_hide_menu`）显示、回菜单（`_show_menu`）收掉；贴图按 `LevelData.frame_style` 三选一 |
| 对话框 | `global_ui/DialogueBubble.tscn` | 21 | 只有 `LevelData.dialogue_box = true` 的关卡（目前是「西瓜的凉」） |
| 字幕推进器 | `scripts/ui/dialogue_gate.gd`（挂在 root 的 Node，无画面） | — | 所有 `play_lines()` 多段台词 |

- 画框压在世界上、旁白/对话框之下，所以八音盒开盖甩出画幅的部分是真的被切掉的。
  关卡场景里**不再各自摆边框**，只有 `GameFrame` 里的三张贴图按关切换（同一时刻只显示一张）：

  | `LevelData.frame_style` | 贴图 | 样子 | 用在 |
  | --- | --- | --- | --- |
  | `1`（全篇默认） | `assets/art/ui_sketch_frame.png` | 抖动钢笔线 + 铅笔起稿线、四角出头交叉、棕色框外 | 一周目其余关 + 「睡吧」 + 结局 + 二周目五关；菜单不套框 |
  | `2` | `assets/art/ui_sketch_frame_sky.png` | 同一套速写笔触重上色成天蓝 | **第二大关**：`memory_06 / 07 / 07b / 07c` 四份 `.tres` 里设 2 |
  | `0` | `assets/art/ui_picture_frame.png` | 20px 中性灰装裱边 + 一条细墨线 | 旧样式，仅作预留；个别关想切回去，只在那份 `.tres` 里设 0 |

  棕色速写框由 `tools/gen_sketch_frame.py` 生成（零第三方依赖），内沿跟着钢笔线一起抖，
  不是「笔直矩形上贴一条抖线」；框外仍不透明，切画幅的活没变。
  天蓝版由 `tools/gen_sketch_frame_sky.py`（要 PIL）把棕色版逐像素搬到天蓝色相
  （≈203°、饱和度压到 0.58 内），明度与纸纹原样保留 —— 笔触、起稿线、墨点全在，只是换了支蓝笔。
  旧灰框贴图与它的生成器仍留着，`frame_style = 0` 随时能单独切回去。
- 对话框和底部旁白共用同一份 `DialogueLine` 数据，区别只在「这句话画在哪儿」：
  `LevelData.dialogue_box` 决定去处，`DialogueLine.speaker` 决定名牌上写谁（空 = 无名牌）。
  字是一个一个出来的（`DialogueBubble.CHAR_DELAY`，默认 0.03s/字）。

### 字幕怎么往下走（点击推进）

`play_lines()`（开场白、完成台词、收尾台词）不再由定时器驱动，改成 `await DialogueGate.run(...)`：

| 玩家动作 | 结果 |
| --- | --- |
| 字幕还在逐字 / 淡入时点左键 | 立刻补全全部文字，**不换句** |
| 已经完整（或刚被补全）时点左键 | 切到下一段 |
| 最后一段完整后再点左键 | 整串结束 → `await` 返回 → 交互 `finish()` / 切关 |

- 每段显示完就**一直留在屏幕上**，没有 `hold` 计时器收它。`DialogueLine.hold` 数据保留但不再驱动推进，
  `delay_before` 仍控制段间静默；对话内容和顺序完全不动。
- 会话期间左键被推进器吞掉（`set_input_as_handled`）：交互节点走 `_unhandled_input`，收不到事件，
  因此不会误点道具、提前完成交互或提前切关。暂停时不吞，暂停菜单的按钮照常可点。
- 两次有效点击间隔 `DialogueGate.CLICK_COOLDOWN_MS = 220`，且一次点击只做「补全」或「推进」
  其中一件事，所以同帧狂点不会一口气跳过多段。
- 零散的一句氛围提示（`base_interact.say()` / `LevelDirector.narrate()`）仍是自动淡出；
  若恰好赶在对话串期间，会排到队尾而不是盖掉当前这句。
- **人物语言 = 左上名牌**：`DialogueBubble` 的名牌随 `DialogueLine.speaker` 显隐，
  speaker 为空（内心旁白）就不画。原先右下角那张「继续小勾」（`assets/art/ui_dialogue_next.png`）
  已经去掉 —— 它不可点，只会让人误以为要按在它上面。太阳关糖糖头顶那块横版气泡
  （`TangtangBubble`）也不再画它。
- 选错物品也能让「人」接话：`InteractOption.miss_speaker` 非空时，
  `InteractMatch._reject()` 走 `LevelDirector.speak_line()` —— 单句也由推进器门控，
  说完整句留在屏幕上、玩家点一下才收；留空则保持原来的自动提示（其他关卡不受影响）。
  目前只有「西瓜的凉」的书本 / 老花镜配了 `Grandma`。
- 回归工具用 `LevelDirector.set_dialogue_auto_advance(true)` 自动替玩家点，游戏本体永远是 `false`。

### 「给太阳选词」的漫画分镜（memory_03）

外框沿用全篇的速写分镜框；这一关再叠一张 `ui_comic_split.png`（1280×720，`ComicSplit` 放在
CanvasLayer 6，专门压在全局画框的 layer 5 上面）：在 x≈438/470 铺一条纸白沟、两侧各画一条
手绘竖笔，白沟一路顶到画面上下边、把画框的上下两道横笔切断 —— 左右于是各自成一格完整的框，
而不是一整张大框中间夹一条白条：

| 位置 | 内容 | 文件 |
| --- | --- | --- |
| 左格 | 糖糖捧着 1/4 西瓜的线稿 | `prop_tangtang_watermelon.png` |
| 左格上方 | 选甜 / 绿时糖糖在头顶说的话（名牌「糖糖」，右下不画小勾） | `ui_dialogue_bubble_wide.png` |
| 右上 | **开局就有的无颜色太阳**：白心 + 黑轮廓 + 光芒弧 | `prop_sun_outline.png` |
| 右格中下 | 云朵状「主角所想」气泡，句子在上、三个词卡在下（**A / B / C 标号**，像试卷选择题） | `ui_thought_bubble.png` |
| 右格上方 | 选正解后浮出的粗黑边话框「帮奶奶一下！」 | `ui_sky_speech.png` |

- 蓝天草地 `bg_sky_grass.png` 与 `mem03_sun.tres` 的三个选项都保留；
  填词预制体只换了 `paper_texture` 和几个位置参数，判定逻辑一行没动。
- 词卡前面的 A / B / C 来自 `InteractFillWord.chip_letters`（只有这一关开）；
  只影响显示，填进空格的仍是词本身，不带字母。卡片同步加宽到 176×66 容下「A. 暖的」。
- 太阳 / 甜甜圈 / 光晕全部从原来的 (258,196) 挪到右上 (990,130)，
  所以 warm（红）/ green（绿）/ sweet（甜甜圈）三个分支都落在同一枚太阳上。
- `SunOutline` 的白心是必要的：背景自带一枚亮白太阳，不盖住就看不出「还没上色」。
- 天空话框底图设了 0.84 不透明度，让变红后的太阳能透出来（草图 3 就是这样）。
- **底部旁白全清空，只留对话框**：`memory_03.tres` 的 `opening_lines` / `closing_lines`、
  `mem03_sun.tres` 的 `completion_lines`、`preview_hint`、操作 `prompt` 全部清空，
  `strings.json` 里对应的 11 条死词条也删了。彩蛋各留一句，但交给糖糖的对话气泡去说。
  屏幕上只有：云朵气泡里的填空句、三张词卡、天空那块「帮奶奶一下！」、糖糖头顶的对话气泡。

#### 收尾时序（太阳先展示 2 秒，再说话）

| 时刻（点中正解起算） | 画面 |
| --- | --- |
| 0.0s | 词落进空格，太阳开始爬（`SunReveal.rise_duration = 1.4s`），暖色铺满草地 |
| 2.0s | **话框才淡入**（`SunSpeech.reveal_delay = 2.0`，0.45s 淡完），此前只有太阳 |
| 3.65s | `hold_duration = 1.2s` 走完 → `SunEntry` 放行 → 白色幕布压下切下一关 |

- `SunSpeech` 只在**正解**（variant 为空）时启动，彩蛋预览不触发；用 `_process` 记时，
  不靠台词定时器。`SunEntry`（`extends LevelEntry`，只挂在 `level_memory_03.tscn`）覆写
  `_on_child_completed()`，`await speech.wait_until_shown()` 之后才喊 `level_local_finished` ——
  旁白删掉之后，白屏本来会在点完词的一瞬间抢上来，这层闸门就是用来挡它的。
  别的关卡仍用通用 `LevelEntry`，不受影响；读档落在已完成状态时立即放行，不会卡住。
- 彩蛋台词走糖糖的对话气泡：`InteractOption.preview_bubble = true` 时，`InteractFillWord`
  只等 `silent_preview_hold`（2.6s），台词由 `SunSpeech` 按 variant 从 `InteractOption.lines`
  取出来交给 `TangtangBubble`；`interact_reverted` 一到就立刻收掉气泡。
  气泡是横版 320×160，与奶奶那块同一套贴图语言（白底、粗黑手绘边、左上名牌；
  右下角不画「继续小勾」，它不可点，和全局对话框一起去掉了），
  位置固定在左格人物头顶上方 —— 竖版 248×406 塞不进那么窄的空间。
- 这一关不需要玩家点字幕，整段演出结束自动白屏转场。

---

### 「断线之后」那三拍（memory_07_cry / memory_07_kite_away）

风筝线断掉之后不是接一张亭子背景图，而是**三拍连着演**：掉眼泪 → 掌心里的糖 → 风筝飘走。
台词全部来自文案表 2.4–2.6，一个字没改；`memory_07` 那边只留下断线那一刻的「啊！」。

| 拍 | 关卡 / 场景 | 画面 | 谁在推 |
| --- | --- | --- | --- |
| ① 掉眼泪 | `memory_07_cry` / `level_memory_07_cry.tscn` | `bg_cry` 草地底色，自己的双手压在最前、头帘居中，正中一只手绘框 | `cry_stage.gd` 按秒表 |
| ② 掌心里的糖 | 同一场 | 框平静下来，爸爸的手整幅落在画面正中、从头帘后面垂下来，掌心一颗放大的糖 | 同上 + `Interact_Offer` |
| ③ 风筝飘走 | `memory_07_kite_away` / `cg/cg_kite_away.tscn` | 现成的蓝天板 + 燕子风筝特写，断了线的燕子在右上越飘越小，左下角一只框 | `cg_kite_away.gd` 按秒表 |

- **眼泪不是一张贴图，是全局滤镜的 blur**：0 完全清晰、5 完全糊住。
  `cry_stage` 每帧算一个目标值，直接写进 `LevelDirector.set_filter_value(&"blur", v)`
  （补间版 `set_filter_blur()` 是另一条路，两者不能同时写同一个参数）。
  曲线是「满 → 清晰 → 稍模糊 → 在稍清晰 / 稍模糊之间来回」，5 秒之后才归零。
- **框在滤镜之上**（`CanvasLayer 12`），所以糊的是视野、不是字。波动与平静是同一只
  `InkLineBox` 的两个 `wave` 端点：框线沿法线做低频正弦位移、字逐字上下浮。
- **谁挡住谁**（按示意图，自上而下）：自己的双手 `Arms` z=5 → 头帘 `Hair` z=4
  → 糖 `Candy` z=3 → 爸爸的手 `DadHand` z=2。头帘挡住爸爸的手腕、几缕发丝压在糖上，
  自己的双手再压住头帘左右两片 —— 顺序一翻，低头看掌心的透视就散了。
  前三张都是 1280×720 同画布对齐、原点 (0,0)，爸爸的手整幅居中；糖 527×408 原尺寸摆在 (627,238)。
- **糖点掉之后不能立刻切关**：`Interact_Offer` 把「把话说完」这件事交给场景
  （`reply` 这个 Callable），念完才 `finish()`，所以白光不会追着台词跑。
- 两场都不走 `DialogueGate`：台词在 `LevelData.comic_lines` 里，由各自的 Stage 按拍子换。
  这一点和「天空放风筝」那关的开场四句不同 —— 那四句要玩家点，这两场是「不许玩家点」。

## 六、加一关要改哪里

以第二部分第一关（书桌）为例：

1. `scenes/levels/level_memory_06.tscn`：`Backdrop` + `Interacts`（摆预制体、挂 `InteractData`）。
2. `resources/interact_data/*.tres`：这一关的每件交互。
3. `resources/level_data/memory_06.tres`：`scene`、`interact_order`、开场／收尾台词、环境。
4. `resources/index/level_index.tres`：把新关卡按顺序加进去。
5. （只为「回忆手记」）把新的 `InteractData` 加进 `resources/index/interact_index.tres`。

**脚本一行都不用改。**

第二关的占位美术全部在 `assets/art/stage2/`（`s2_` 前缀），由 `scripts/art/Stage2Assets.gd`
一张常量表统一引用：换正式图只要**同名同画布尺寸**覆盖 PNG，场景 / 数据 / 逻辑都不用碰。

### 加一段 CG（和加一关同一条路）

CG 不是另一种东西：它也是一份 `LevelData`（`scene` + 环境 + 台词），也进 `level_index.tres`，
也走同一个白转场。只有两点不同：

1. **场景根节点挂 `cutscene_entry.gd`**（不是 `level_entry.gd`）：没有交互表，`interact_order` 留空，
   演完自己 `emit level_local_finished`，`LevelDirector` 照常淡出、装下一关。
2. **台词的时间由 `opening_lines[].delay_before` 决定**：CG 里每一拍在第几秒是脚本里的 `T_*` 常量，
   两句台词就按那张分镜表填 delay —— 所以「第几秒说什么」仍然是数据，不是写死的。

`LevelDirector` 只在装载时认一下形状（有没有 `play_cutscene`），其余（环境、旁白、转场、下一个是谁）
和普通关卡完全共用一份代码。

---

## 七、自言自语地用工具

```bash
GODOT="A:/myself/Godot/Godot_v4.7.1-stable_mono_win64/.../Godot_v4.7.1-stable_mono_win64_console.exe"

# 把八音盒关的正式开场素材（start/ 里的 32bit float WAV）转成项目用的 16bit PCM：
# 响度对齐到其余音效、裁掉无声长尾，产物在 start/godot/，原始文件不动
python3 tools/convert_start_audio.py

# 把外部 OST（32bit float WAV）转成 16bit PCM，按 bgm_sweettime.wav 的 RMS 对齐：
# 一周目菜单曲 stiilCalm.wav → assets/audio/bgm_stiilcalm.wav，原始文件不动
python3 tools/convert_ost_audio.py "<素材目录>/音乐SFX/ost/stiilCalm.wav"

# 重生成「策划书对齐」这一轮新增的占位素材（奶奶 / 蒲扇 / 滴声 / 布料声，零第三方依赖）
python3 tools/gen_stage_assets.py

# 重生成第二部分（书桌 / 公园）的占位素材：24 张 PNG + 5 段 WAV，同样零第三方依赖
python3 tools/gen_stage2_assets.py

# 重生成「天空放风筝」漫画分镜的占位素材：8 张 kc_ PNG（零第三方依赖，专用脚本最后跑）
python3 tools/gen_kite_comic.py

# 重生成主菜单占位背景：纯白底 + 微弱虚化云团（1280×720 PNG）
python3 tools/gen_menu_bg.py

# 重生成二周目第一关的占位素材：11 张 ng_ 黑白图 + 3 条循环 + 11 条音效（零第三方依赖）
python3 tools/gen_ng_assets.py

# 重生成「掉眼泪 / 掌心里的糖」的占位素材：头帘 1280×320 + 手臂 480×560（零第三方依赖）
python3 tools/gen_cry_assets.py

# 旧的「风筝飞走」CG（蓝天板 + 风筝特写）已不在这场戏里用；脚本留着，需要时还能出那两张图
python3 tools/gen_cg_assets.py

# 重生成主界面的三态占位背景（纯白 + 一/二/三）与方框九宫格，零第三方依赖
python3 tools/gen_menu_ui.py

# 重生成第一关「八音盒」的房间占位：空房间 + 横贯画面的桌子，零第三方依赖
# （顺带产出旧的灰色画幅边框 ui_picture_frame.png —— 现在只作 frame_style=0 的备选）
python3 tools/gen_music_room.py

# 重生成全游戏画框：手绘速写漫画分镜框 assets/art/ui_sketch_frame.png
# （顺带出一张叠在暖白纸上的预览 docs/shots/frame_sketch_preview.png），零第三方依赖
python3 tools/gen_sketch_frame.py

# 重生成八音盒小人的占位图：3 倍分辨率（168×360），按放到画面上的实际大小画，零第三方依赖
python3 tools/gen_dancer_art.py

# 重生成第二小关「西瓜的凉」的近景占位：只露下半个竹盆 + 奶奶扣在盆沿的手指、糖糖的手
python3 tools/gen_basket_scene.py

# 重生成盆里三件东西：按放到画面上的实际大小画（1/4 扇形西瓜 / 笔记本 / 圆框眼镜）
python3 tools/gen_basket_items.py

# 重生成对话框底图：白底粗黑手绘边（248×406）+ 名牌（104×46）+ 右下小勾（56×56）
# 外加糖糖头顶用的横版气泡（320×160，同一套描边参数）
# 小勾贴图仍会生成，但已经没有任何气泡挂它 —— 保留只为资产完整 / 以后想用
python3 tools/gen_dialogue_ui.py

# 重生成「给太阳选词」的漫画分镜占位：糖糖捧西瓜线稿 / 无颜色太阳 / 分格白沟覆盖图 /
# 云朵思考气泡 / 天空话框（5 张 PNG，零第三方依赖）
python3 tools/gen_sun_scene.py

# 资源完整性：每个 .tres 能否 load、每个 .tscn 能否实例化，并打印节点树
"$GODOT" --headless --path . --script res://tools/validate.gd

# 端到端冒烟：菜单 → 八关 → 结局 → 回菜单 → 二周目收注释（不渲染，秒级）
"$GODOT" --headless --path . res://tools/smoke.tscn

# 晾衣架进门即乱 + 进门即在摇：解锁前第一帧就是打乱状态、且已在风里（防「先有序后打乱」
# 「先僵住、解锁那一帧才齐刷刷起步」两类回归）
"$GODOT" --headless --path . res://tools/check_sort.tscn

# 太阳关「选甜的」：甜甜圈浮起 → 自动退回选词 → 再选一次还能演（防「只演一遍」回归）
"$GODOT" --headless --path . res://tools/check_sweet.tscn

# 真实点击回放：用视口鼠标事件把整个梦玩一遍，走 _hit_test 那条真实路径
"$GODOT" --path . res://tools/playtest.tscn
"$GODOT" --path . res://tools/playtest.tscn -- --from=memory_04

# 线轴阈值：真鼠标绕着轴转，逐档打印 turns_done / line_out / 已断，
# 断言「不到 4.5 圈不断、到 4.5 圈当场断（手指还按着）」，并存两张图对比轴上没有进度物
"$GODOT" --path . --resolution 1280x720 res://tools/reel_probe.tscn

# 天空放风筝（memory_07）逐拍分镜：2.2 四句半透明气泡 → 底板+隔板整块滑到左
# → 三选项（雾 / 暗看一眼就退回）→ 一朵云横穿、左格溶成手 + 线轴 →「啊！」→ 约 2s 断线 → 切关
# headless 可跑；加 --shots 出 docs/shots/kite_01..06.png（含 kite_04a/04b 两帧云、kite_06_break 断线当帧）
"$GODOT" --headless --path . res://tools/kite_comic_probe.tscn
"$GODOT" --path . --resolution 1280x720 res://tools/kite_comic_probe.tscn -- --shots --lang=zh

# 存档 / 读档 / 暂停 / 设置 回归：八音盒举到一半存档 → 做完走进下一关 →
# 读档必须回到「同一件交互、举起来了」的状态；顺带测 ESC 与音量总线
"$GODOT" --headless --path . res://tools/save_test.tscn

# 文本体检：漏翻（.tres 有、表里没有）、半翻（缺 en 或 zh 列）、死词条
"$GODOT" --headless --path . --script res://tools/check_text.gd

# 画框样式体检：两张关卡表逐关打印 frame_style，确认没有哪关漏回灰框；
# 天蓝 = 2 只该出现在第二大关的四关上
"$GODOT" --headless --path . --script res://tools/check_frame_style.gd

# 主界面三态：五次 finish_run 断言 1→2→3→2→3，核对背景图与「开始」键文案，
# 三态各存一张图到 docs/shots/menu_state_*.png
"$GODOT" --path . --resolution 1280x720 res://tools/menu_state_probe.tscn

# 第一关八音盒音频流程：进关静音 → 点盒子后仍静音（只响开盒声）→ 五颗 C E G A G
# 期间一直静音 → 第五颗点完 SweetTime 才从开头淡入到 -14 dB（不特意抬高）。
# 顺带验盒子靠近+开盖、五段素材就位；出两张图 docs/shots/box_before.png / box_after.png
"$GODOT" --path . --resolution 1280x720 res://tools/box_probe.tscn
"$GODOT" --headless --path . res://tools/box_probe.tscn       # 只跑断言、不截图

# 菜单 / 关卡音乐路由：一周目菜单 stiilCalm -15 dB、关卡默认 SweetTime、
# 第一关→第二关不换曲不掐开头、云盖满收尾只撤环境层、其余菜单态八音盒 -30 dB
"$GODOT" --headless --path . res://tools/menu_music_probe.tscn

# 第二小关西瓜 + 字幕点击推进回归（这是唯一用真实鼠标点击推进字幕的探针）：
# 半个竹盆/奶奶只露手指/糖糖伸手、落点在右手；等 4.5s 字幕不自动消失也不自动切关、
# 逐字点击只补全、同帧连点 5 下不跳段、最后一段点掉之后才切关；
# 另验选错书本/老花镜 → 奶奶名牌 + 右下小勾 + 中英文案 + 说完不自动消失
# 出三张图到 docs/shots/basket_scene.png / basket_miss.png / basket_dialogue.png
"$GODOT" --path . --resolution 1280x720 res://tools/basket_probe.tscn

# 给太阳选词：开局左右分格 + 无颜色太阳、三个词卡在云朵气泡里；
# 断言底部旁白全清空、选甜 / 绿时糖糖在头顶说话并在退回时收掉、
# 点正解后 0.85s/1.65s 只有太阳、2.6s 才浮出「帮奶奶一下！」、演完自动白屏切关。
# 出四张图到 docs/shots/sun_scene.png / sun_egg.png / sun_egg_green.png / sun_after.png
"$GODOT" --path . --resolution 1280x720 res://tools/sun_probe.tscn

# 截图：菜单／关于／二周目菜单／回忆手记／八关／绿太阳／雾散／结局 → docs/shots/
"$GODOT" --path . --resolution 1280x720 res://tools/shots.tscn
"$GODOT" --path . res://tools/shots.tscn -- --from=memory_03     # 只拍某一关
"$GODOT" --path . res://tools/shots.tscn -- --second             # 二周目注释
"$GODOT" --path . res://tools/shots.tscn -- --pick               # 真点第一关的西瓜
"$GODOT" --path . res://tools/shots.tscn -- --pick4              # 真点开八音盒
"$GODOT" --path . res://tools/shots.tscn -- --pause              # 只拍暂停 / 设置 / 存档位

# 二周目结局 CG（R3.6 移植版）独立回归：不用先打完三关抢救，直接进第五关。
# 医生首句 0.72s → 爸爸回应 4.25s → 点击推进到拖拽段 → 真鼠标把「别让她受苦了。」
# 拖进妈妈的对话框 → 白闪 → 三段道别 CG → 黑场声明 → 名单 → 感谢游玩 →
# 点击记通关（has_cleared(2)）→ 回菜单（背景 3）。
# 加 --shots 出八张关键帧到 docs/shots/ng_end_*.png
"$GODOT" --path . --resolution 1280x720 res://tools/ng_ending_probe.tscn
"$GODOT" --path . --resolution 1280x720 res://tools/ng_ending_probe.tscn -- --shots
"$GODOT" --path . res://tools/shots.tscn -- --lang=zh            # 用中文拍整轮（看译文版面）
# 旧的 --kite（公园流程）已停用；天空分镜的逐拍截图见上面 kite_comic_probe
"$GODOT" --path . --resolution 1280x720 res://tools/shots.tscn -- --cg
                                                                 # 风筝飞走 CG 逐拍：蓝天板 + 燕子风筝特写 /
                                                                 # 飘远 / 收尾 / 交棒给「睡吧」（22a..22i）

# 第二关 2.4 / 2.5：掉眼泪（逐帧读模糊值，断言 5 秒才平静）→ 点糖 → 切到风筝那一镜。
# 关键帧写进 docs/shots/cry_01..06*.png / kite_away_01..03.png；加 `-- --lang=zh` 看中文版面
"$GODOT" --path . --resolution 1280x720 res://tools/cry_probe.tscn -- --lang=zh

# 结局页（纯黑 + 正中白字）：不跑整条流程，直接把 EpisodeEnding 实例化，
# 在 1 / 5.2 / 7.5 / 9.6 / 13.2s 截图到 user://ending_probe/（控制台打印绝对路径），
# 最后一拍切英文再拍一张，看「We're sorry for your loss.」放不放得下。
# 画面渲染进一只 1280×720 的 SubViewport，与窗口是否在前台无关。
"$GODOT" --path . res://tools/ending_probe.tscn

# 二周目第一关逐拍：真鼠标点盒盖→拖柜子→绕两圈→擦三次→夹手指→拉被子按住，
# 每一步打印 step，并把 6 张关键帧写进 docs/shots/ng_0*.png
"$GODOT" --path . --resolution 1280x720 res://tools/ng_probe.tscn

# 二周目第二关逐拍：窗外风筝 → 点呼吸机屏幕 → 按住气流 1.2s → 退出 →
# 点床铃 → 托手 → 糖果拖进物品袋。关键帧写进 docs/shots/ng02_*.png
"$GODOT" --path . --resolution 1280x720 res://tools/ng02_probe.tscn

# 二周目前两关的「引导层」验收：箭头在不在、5 秒招不招手、一按收不收。
# 逐条断言阈值（4.0s 不许招手 / 5.6s 必须正在招手 / 按一下必须归零），
# 关键帧写进 docs/shots/g0*.png。加 `-- --ng02` 验第二关，`-- --long` 验「3 次后转常亮」
"$GODOT" --path . --resolution 1280x720 res://tools/ng_guide_probe.tscn

# 「整关在存档里已经做完」时点入梦：应该直接落在第一个还有事可做的关
"$GODOT" --headless --path . res://tools/ng_skip_test.tscn

# 第二关「中途重进这一关」：把呼吸机标成已完成再进关，
# 应该不播窗外、直接落在病房，而且床铃立刻能点（不等开场那 5 秒）
"$GODOT" --path . --resolution 1280x720 res://tools/ng02_probe.tscn -- --resume

# 二周目「读档回来」那一路：直接把八音盒标成已完成再进关，验水盆是否在场、
# 毛巾能不能在角上点起来、歪着放算不算吸附。每一拍都会截图到 docs/shots/dbg_*.png
"$GODOT" --path . --resolution 1280x720 res://tools/ng_dbg.tscn

# 断线之后风筝到底抖不抖：直接喊断线，逐帧打印位置 / 角度 / 缩放，
# 末尾还会数「每帧位移方向翻转了几次」——平滑的抛物线是 0，抽搐会是一大串
"$GODOT" --headless --path . --fixed-fps 60 res://tools/kite_probe.tscn
```

> **为什么要有 playtest**：`smoke.tscn` 直接调 `finish()`，绕过了命中判定。
> 曾经因此漏掉一个致命的坐标 bug —— 点击事件给的是视口坐标，交互拿到的是本节点局部坐标，
> 于是「看得见、鼠标变手形、点下去没反应」。playtest 走的就是玩家那条路。
>
> **经验**：`push_input(ev, true)` 才是「视口坐标」语义；默认的 `false` 会再套一层窗口拉伸变换。

> **冒烟退出时那两条「泄漏」告警不用管**：`--verbose` 点名的全是 `AudioStreamWAV` /
> `AudioStreamPlayback*` / `OggPacketSequence`，数目随「退出那一刻还有几条声道在响」
> 在 10~12 / 5~6 之间跳变，名册里没有一个场景、一张图。播放器都正常 `add_child` 在
> `AudioDirector` 下，没有孤儿节点 —— 是 headless 的哑音频驱动来不及收 playback。
> 只要 exit code 是 0 就忽略。（试过退出前把声道全 `stop()`，无效，别再加这种清理。）

`LevelDirector.DEBUG_START_LEVEL` 留了一个跳过菜单直接进关的口子，**发布前必须置空**。

截图落在 `docs/shots/`（当前版本）。

> 2026-11-03 瘦身：`_legacy/`（重构前旧代码）、`_removed/`（已摘除素材）、`docs/preview/`（旧实现截图）
> 与 `output/`（构建与回归产物）已整体删除；旧版 `TrueEnding` / `SecondRunNote` / `subtitle_layer`
> 与废弃的 `NgAssets` 注册表同时清理。被删内容留了一份存档在 `../_sweetdream_v09_deleted_20261103.zip`。

---

## 八、美术与音频

- 素材全部占位级，由 `tools/gen_art.py` / `tools/gen_audio.py` 生成，可重跑。
- **主菜单背景是整张占位图**：`assets/art/menu/bg_menu_clouds.png`（`tools/gen_menu_bg.py` 生成，
  纯白底 + 微弱虚化云团、低对比度）。换正式美术时同名同画布尺寸（1280×720）覆盖即可，
  场景里它就是一个 `Bg` TextureRect，不用改脚本。
- **两套字体**：正文 / UI / 旁白仍是 `assets/fonts/PFanHuTuTi.ttf`（`Fonts.story()` / `Fonts.ui()`）；
  主菜单标题另用 `assets/fonts/MaShanZheng-Regular.ttf`（马善政毛笔楷书，SIL OFL 1.1，
  许可证 `MaShanZheng-OFL.txt` 同目录），入口是 `Fonts.title()`。字体缺失时自动退到系统楷体，
  再兜底回正文字体，不会白屏。
- `tools/gen_stage_assets.py` 是**零第三方依赖**的补充生成器（只用标准库），
  产出奶奶与蒲扇（`prop_nana` / `prop_fan`）和两记音效（`sfx_beep` 监护仪「滴」、
  `sfx_cloth` 布料摩擦）。原生成器要 numpy + pillow，新脚本不需要，改完直接跑。
- 换正式美术：保持文件名与画布比例，代码里不写死像素（尺寸都过 `ArtAssets.size_of()`）。
- **风筝飞走那一镜用 10/28 做好的那套 CG 美术**：`assets/art/cg/cg_sky.png`
  （1280×720 蓝天板，场景里放大到 1.30 倍并按 0.30 视差跟镜头滑，推近和抖动都不露边）与
  `cg_kite.png`（367×319 燕子风筝特写：纸面、竹骨、墨燕、红蓝飘带、断绳头）。
  天空板自带软云，另叠交互 2 的 `assets/art/kc_cloud.png`（1280×720 透明云带，与天空板同画布，
  和放风筝关 `CloudSweep` 同一张）：`Clouds` 主层在天空与风筝之间、`CloudVeil` 薄云压在风筝前、
  阵风时淡入；四边由 `cg_kite_away.gd` 的 `CLOUD_FADE_CODE` shader 羽化，避免贴图边缘拉出直线。
  仍不贴 `kc_cloud_a/b` 线稿云；白纸版（`Paper` + 三张 `kc_*` 线稿）已撤掉。
  断掉的那截线**不画在图里**，由 `cg_kite_away.gd` 每帧从贴图自带的绳头接出去 ——
  画进图里就抖不起来了。生成器 `tools/gen_cg_assets.py` 保留，换正式美术同名覆盖即可。
  收尾 `T_VANISH (7.10, 7.90)` 让风筝边飞远边淡没、断线跟着停画，到 `finish()`（8.60s）
  画面里已经没有风筝，不会随白转场留进下一关。
- **掉眼泪那一场的占位只有两张**：`assets/art/stage2/s2_hair_fringe.png`（1280×320 头帘）与
  `s2_arm.png`（480×560 一条手臂，右边水平翻转用），由 `tools/gen_cry_assets.py` 生成。
  爸爸摊开的手直接拿 `s2_hand_top.png` 垂直翻转 —— 掌心朝上，糖放在掌心。
- 音频四层：`music`／`cicada`（院子蝉鸣）／`monitor`（ICU 监护仪，二周目才明显）
  ／`wind`（风，只在天空放风筝关里、玩家选出「蓝的」之后淡进来；风筝飞走那一段由 CG 自己再把它吹起来，
  收尾时再收掉 —— 风不会跟着玩家走进结局页）。
  `AudioDirector.apply_environment()` 每进一关都会把风收掉，所以它不会自己跟出天空那一关；
  风的音量补间单独存 `_wind_tw` 并先 kill 再建 —— 同一属性两条补间抢着写，是这套代码里最容易出事的地方。
- **关卡主旋律与菜单曲彻底分开**：
  - `bgm_sweettime.wav`（外部 OST，48kHz / 16bit / 立体声，38.9s 循环）是前两大部分
    （01–07b 与风筝 CG）的主旋律，也是 `AudioDirector.MUSIC_PATH` 的**全篇默认曲** ——
    关卡漏配 `music_path` 时只会落回它，不会冒出开始界面的音乐。源素材是 32bit float，
    转 16bit 时按旧八音盒的响度做了 `+15 dB` 对齐（RMS ≈ `-17.4 dBFS`、峰值 `-2.2 dBFS`），
    所以各关原有的 `music_db` 不用重调。
  - `bgm_stiilcalm.wav`（外部 OST，51.4s 循环）是一周目「初见」开始界面的曲子，也是
    第三大关「睡吧」3.6 拧满发条之后的八音盒音色：`tools/convert_ost_audio.py` 把
    `stiilCalm.wav` 转成 16bit PCM，RMS 对齐到 `-17.7 dBFS`、峰值 `-0.5 dBFS`
    （与 SweetTime 同一档）。于是菜单 `MENU_MUSIC_DB = -15 dB` 与进关后的
    `-14 ~ -16 dB` 听感接近，不必给任何一条轨单独开增益。
    同一首曲子的**钢琴版** `bgm_stiilcalm_piano.wav` 用在睡吧 3.2–3.6 拧满之前，
    由 `convert_ost_audio.py --ref --limit` 对齐到同一 RMS（-17.66 / LUFS 差 0.68 dB）；
    拧满发条那一刻 `AudioDirector.swap_music_at()` 从同一播放位置换成八音盒版。
    二态菜单沿用一周目结局页的 Wane（-15 dB）；三态菜单沿用结尾关的
    《Just a sweet dream》（-10 dB，与 `env_ng_ending.tres` 同一条文件，
    黑场落进菜单时同一条流不换曲、不从头播，一路连续）。
  - 第三大关的 v2 场景（`level_memory_08_sleep_v2.tscn`）挂 `env_bedroom_08b.tres`，
    曲子就是 StillCalm（进场 `music_db = -60` = 不要音乐，3.2 才起）；
    旧的 `env_bedroom.tres` 仍指 `bgm_lullaby.wav`。`bgm_musicbox.wav` 已不进
    任何界面（二态用 Wane、三态用结尾关那首），仅作素材库保留。
  - **关卡之间不换曲**：`_use_music()` 遇到同一首就不动，「躺下看云」收尾的
    `keep_music_tail()` 也只撤环境层、不再切回八音盒或跳到曲尾 —— SweetTime 从第一关主题曲
    起到第二大部分结束连续播放。回菜单时 `enter_menu(first_run)` 由 `MenuState` 判定选曲。
  换曲子只改 `resources/environments/*.tres` 的 `music_path`，代码不用动。
- **第一关的音频是三段式，主题曲最后才进来**：`env_room.music_db = -60`，进关只淡出、不放曲子。
  ① 点盒子 → 只播 `openMusicBox`（开盖、靠近、小人升起），主旋律**继续静音**，`settle = 2.6`
  让这一声落定之后五个音符才浮上来；② 五颗依次点响 **C E G A G**，第五颗与第三颗共用 `G.wav`；
  ③ 第五颗点完、最后一声落定，`InteractMelody` 才 `restart_music()` 把 SweetTime 拨回第一个音，
  按 `mem04_notes.tres` 的 `-14 dB` 淡入 —— 与后面几关的 `music_db` 同一档，**不额外抬高音量**。
  读档由音符交互按自己的进度补：五颗没点完就继续静音，点完了才把曲子接上
  （盒子那一件再也不管音乐，`change_music` 已关）。
- **开场那五段正式素材在 `assets/audio/start/`**：`openMusicBox / C / E / G / A` 是
  48kHz 立体声 **32bit float**，峰值比项目其余音效低 20 dB 以上，还拖着 4~6 秒近静音。
  `tools/convert_start_audio.py`（零第三方依赖）把它们对齐成 16bit PCM、裁掉长尾，
  产物放在 `start/godot/`，原始 float WAV 保留不动；`AudioDirector.START_SFX_PATHS` 指过去。
  换正式素材时覆盖 `start/` 里的源文件再重跑脚本即可，运行时不需要任何增益补偿。
- **风的两段素材不是脚本生成的**，是从免费音效库拿的（其余音频仍全部由 `tools/gen_*.py` 生成）：
  - `assets/audio/amb_wind.ogg` —— "Wind Loop"，作者 **AntumDeluge**，
    OpenGameArt.org，**CC-BY 3.0**（署名即可商用，出处：https://opengameart.org/content/wind-loop ）。
  - `assets/audio/sfx_wind_gust.ogg` —— "wind whoosh loop"，作者 **SketchMan3**，
    OpenGameArt.org，**CC0**（可无署名使用，出处：https://opengameart.org/content/wind-whoosh-loop ）。
  - 两者都是循环素材，`AudioDirector._set_loop()` 对 wav / ogg 分别设循环（ogg 只有一个 `loop` 开关）。
  - 换成正式音效时同名覆盖即可，`assets/audio/*.ogg` 换 `.wav` 也不用改代码：
    `_load_audio()` 先找 `.wav` 再找 `.ogg`。
- 剧情音效：`beep`＝监护仪那一声「滴」（开场每秒一下、晾衣夹到手指时也用它），
  `cloth`＝布料摩擦（拿起晾着的衣服），`clip`＝夹子开合（挂上衣服）。
- **第三大关的两条画面规矩**（`assets/shaders/focus_veil.gdshader` + `scripts/levels/focus_veil.gd`）：
  1. 同一时刻只让「当前能操作的那一件」是清楚的：`Focus` 层（layer 8）在它周围留一个圆孔，
     孔外用 mip 模糊 + 退色 + 压暗糊掉，没有可操作的交互时整层不画（省掉一次 backbuffer 拷贝）。
     它只读 `BaseInteract` 的 `is_live / hovered / hint_center / hint_radius` —— 加新交互不用改它，
     圆孔半径默认夹在 120~232px 之间（词卡那种 260 的 `hint_radius` 会把半个房间圈进来）。
  2. 白化时不换背景贴图：`Stage/Backdrop` 下面压着一张 `BackdropWhite`（同一间屋子的白版），
     靠 alpha 化过去。以前是 `backdrop.texture = 白版` 硬切 —— 切的那一帧窗帘、窗框、画框整片消失，
     而且正好发生在饱和度最低、最容易被看出来的时候。
- 结局那一记白闪 + 闷响：`GlobalTransition.flash()`（只推 RGB、幕布始终不透明，所以是「一刀切过去」），
  由 `LevelDirector._show_ending()` 在挂上结局页时打一次，同时 `play_sfx(&"impact")`
  （`tools/gen_stage3_assets.py` 的 `make_sfx_impact`：吸气 → 低频下潜 66→33Hz + 撞击 + 耳鸣尾，2.4s，-7dB）。
  白闪会顶掉 `shots3.gd` 的 `_wait_black`，所以那一步改用 `_wait_level_gone`。
- 菜单点击没有刺耳音效，只有一声很轻的八音盒单音 `sfx_menu_note.wav` —— 它属于梦境表层，不会带出底层 ICU 音。

## 九、隐藏彩蛋

第三关「太阳」的填词里，**green** 和 **sweet** 都不是错选项，也都不算过关 ——
它们是「先看一眼」（`hold_preview`）：词照样落进空格、天上的东西照样演，念完自己退回去，
词卡回到原位，选择权交回玩家。来回选多少次都行。

- **green** → 天上浮出一轮绿太阳（`prop_sun_green.png`，同一套生成逻辑只换色相，
  光晕／光线／地面反光换色调但保留完全相同的动画曲线），念完沉下去。
- **sweet** → 太阳该在的地方浮出一只甜甜圈（`prop_donut.png`，糖霜粉 + 糖针 +
  一层同色柔光；轻微上下浮、左右摆），念完化掉。

`warm` 仍是正解（红太阳），三条支线互不影响。选 green / sweet 时太阳**不会**跟着升起来 ——
`SunReveal` 显式忽略 `sweet`，各演各的。

> 甜甜圈是占位素材，由 `tools/gen_donut_art.py` 生成（零第三方依赖，320×320，
> 与 `prop_sun_*` 同画布）。换正式美术时同名同尺寸覆盖即可，脚本与场景都不用动。
> 回归：`godot --headless --path . res://tools/check_sweet.tscn`。

