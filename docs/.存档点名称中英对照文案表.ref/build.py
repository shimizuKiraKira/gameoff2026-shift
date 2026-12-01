try:
    import openpyxl
except ImportError:
    import subprocess, sys
    subprocess.check_call([sys.executable, "-m", "pip", "install", "--quiet", "openpyxl>=3.1.0"])
    import openpyxl

from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill, Alignment, Border, Side


def xl_color(css_hex: str) -> str:
    value = css_hex.removeprefix("#").upper()
    if len(value) != 6:
        raise ValueError(f"Expected #RRGGBB, got: {css_hex}")
    return "FF" + value


XL_PRIMARY = xl_color("#4472C4")
XL_HEADER_TEXT = xl_color("#FFFFFF")
XL_LIGHT = xl_color("#D9E2F3")
XL_BORDER = xl_color("#BFBFBF")
XL_BODY = xl_color("#1A1A1A")

thin = Side(style="thin", color=XL_BORDER)
header_fill = PatternFill("solid", fgColor=XL_PRIMARY)
ui_fill = PatternFill("solid", fgColor=XL_LIGHT)

# 行结构: (分类, 周目, 标识ID, 关卡名, 交互名, 显示文案, 备注)
# 中英两套数组逐行一一对应。
zh_rows = [
    ("存档点", "一周目", "memory_01", "厨房", "篮子", "厨房 · 篮子", "interact_id: mem01_basket"),
    ("存档点", "一周目", "memory_04", "房间", "八音盒", "房间 · 八音盒", "interact_id: mem04_musicbox"),
    ("存档点", "一周目", "memory_04", "房间", "五个音", "房间 · 五个音", "interact_id: mem04_notes"),
    ("存档点", "一周目", "memory_03", "草地", "太阳", "草地 · 太阳", "interact_id: mem03_sun"),
    ("存档点", "一周目", "memory_02", "院子", "晾衣绳", "院子 · 晾衣绳", "interact_id: mem02_laundry"),
    ("存档点", "一周目", "memory_05", "天空", "躺下看云", "天空 · 躺下看云", "interact_id: mem05_lie_down"),
    ("存档点", "一周目", "memory_06", "书桌", "风筝", "书桌 · 风筝", "interact_id: mem06_craft"),
    ("存档点", "一周目", "memory_07", "天空", "天空", "天空 · 天空", "interact_id: mem07_wind；关卡与交互同名"),
    ("存档点", "一周目", "memory_07", "天空", "线轴", "天空 · 线轴", "interact_id: mem07_reel"),
    ("存档点", "一周目", "memory_07_cry", "公园", "糖果", "公园 · 糖果", "interact_id: mem07_candy"),
    ("存档点", "一周目", "memory_07_kite_away", "风筝", "章节的尾声", "风筝 · 章节的尾声", "无交互表"),
    ("存档点", "一周目", "memory_08", "睡吧", "天花板上的灯", "睡吧 · 天花板上的灯", "interact_id: mem08b_light；prompt 已删但 title 保留"),
    ("存档点", "一周目", "memory_08", "睡吧", "凉毛巾", "睡吧 · 凉毛巾", "interact_id: mem08b_towel"),
    ("存档点", "一周目", "memory_08", "睡吧", "药和糖", "睡吧 · 药和糖", "interact_id: mem08b_medicine"),
    ("存档点", "一周目", "memory_08", "睡吧", "妈妈说的话", "睡吧 · 妈妈说的话", "interact_id: mem08b_words"),
    ("存档点", "一周目", "memory_08", "睡吧", "八音盒", "睡吧 · 八音盒", "interact_id: mem08b_wind"),
    ("存档点", "一周目", "memory_08", "睡吧", "台灯", "睡吧 · 台灯", "interact_id: mem08b_lamp"),
    ("存档点", "一周目", "memory_08", "睡吧", "宝宝啊，____", "睡吧 · 宝宝啊，____", "interact_id: mem08b_sleep"),
    ("存档点", "一周目", "memory_08", "睡吧", "章节的尾声", "睡吧 · 章节的尾声", "全部交互完成"),
    ("存档点", "二周目", "ng_01_hands", "病房", "八音盒", "病房 · 八音盒", "interact_id: ng01_musicbox"),
    ("存档点", "二周目", "ng_01_hands", "病房", "凉毛巾", "病房 · 凉毛巾", "interact_id: ng01_towel"),
    ("存档点", "二周目", "ng_01_hands", "病房", "血氧夹", "病房 · 血氧夹", "interact_id: ng01_oximeter"),
    ("存档点", "二周目", "ng_01_hands", "病房", "被子", "病房 · 被子", "interact_id: ng01_blanket"),
    ("存档点", "二周目", "ng_02_fall", "病房里的秋天", "仪器", "病房里的秋天 · 仪器", "interact_id: ng02a_machine"),
    ("存档点", "二周目", "ng_02_fall", "病房里的秋天", "护士", "病房里的秋天 · 护士", "interact_id: ng02a_nurse"),
    ("存档点", "二周目", "ng_02_fall", "病房里的秋天", "她的手", "病房里的秋天 · 她的手", "interact_id: ng02a_hand"),
    ("存档点", "二周目", "ng_02_fall", "病房里的秋天", "糖罐", "病房里的秋天 · 糖罐", "interact_id: ng02a_jar"),
    ("存档点", "二周目", "ng_02b_office", "医生办公室", "章节的尾声", "医生办公室 · 章节的尾声", "CutsceneEntry，无交互表"),
    ("存档点", "二周目", "ng_02c_nurse", "护士站", "章节的尾声", "护士站 · 章节的尾声", "CutsceneEntry，无交互表；拖卡不进存档"),
    ("存档点", "二周目", "ng_03_rescue", "第一次抢救", "第一次抢救", "第一次抢救 · 第一次抢救", "interact_id: ng03v2_rescue_1；关卡与交互同名"),
    ("存档点", "二周目", "ng_05_ending", "最后的决定", "章节的尾声", "最后的决定 · 章节的尾声", "无交互表"),
    ("UI文案", "—", "ui.slots.title_save", "", "", "存档", "存档面板标题"),
    ("UI文案", "—", "ui.slots.title_load", "", "", "读档", "读档面板标题"),
    ("UI文案", "—", "ui.slots.slot", "", "", "存档位 %d", "行首"),
    ("UI文案", "—", "ui.slots.empty", "", "", "空", "空位"),
    ("UI文案", "—", "ui.slots.chapter_end", "", "", "章节的尾声", "无当前交互时"),
    ("UI文案", "—", "ui.slots.saved", "", "", "已保存。", "保存反馈"),
    ("UI文案", "—", "ui.slots.overwrite", "", "", "再点一次，覆盖这个存档。", "覆盖确认"),
    ("UI文案", "—", "ui.slots.load_failed", "", "", "这个存档读不出来。", "读档失败"),
    ("UI文案", "—", "ui.slots.none", "", "", "还没有存档。", "无档提示"),
    ("UI文案", "—", "ui.slots.back", "", "", "返回", "关闭按钮"),
]

en_rows = [
    ("Save Point", "Run 1", "memory_01", "The Kitchen", "The Basket", "The Kitchen · The Basket", "interact_id: mem01_basket"),
    ("Save Point", "Run 1", "memory_04", "The Room", "The Music Box", "The Room · The Music Box", "interact_id: mem04_musicbox"),
    ("Save Point", "Run 1", "memory_04", "The Room", "Five Notes", "The Room · Five Notes", "interact_id: mem04_notes"),
    ("Save Point", "Run 1", "memory_03", "The Meadow", "The Sun", "The Meadow · The Sun", "interact_id: mem03_sun"),
    ("Save Point", "Run 1", "memory_02", "The Yard", "The Washing Line", "The Yard · The Washing Line", "interact_id: mem02_laundry"),
    ("Save Point", "Run 1", "memory_05", "The Sky", "Lie Back", "The Sky · Lie Back", "interact_id: mem05_lie_down"),
    ("Save Point", "Run 1", "memory_06", "The Desk", "The Kite", "The Desk · The Kite", "interact_id: mem06_craft"),
    ("Save Point", "Run 1", "memory_07", "The Sky", "The Sky", "The Sky · The Sky", "interact_id: mem07_wind; level/interaction share a name"),
    ("Save Point", "Run 1", "memory_07", "The Sky", "The Reel", "The Sky · The Reel", "interact_id: mem07_reel"),
    ("Save Point", "Run 1", "memory_07_cry", "The Park", "The Candy", "The Park · The Candy", "interact_id: mem07_candy"),
    ("Save Point", "Run 1", "memory_07_kite_away", "The Kite", "End of a chapter", "The Kite · End of a chapter", "no interaction table"),
    ("Save Point", "Run 1", "memory_08", "Sleep Now", "The Ceiling Lamp", "Sleep Now · The Ceiling Lamp", "interact_id: mem08b_light; prompt removed, title kept"),
    ("Save Point", "Run 1", "memory_08", "Sleep Now", "The Towel", "Sleep Now · The Towel", "interact_id: mem08b_towel"),
    ("Save Point", "Run 1", "memory_08", "Sleep Now", "Medicine and Candy", "Sleep Now · Medicine and Candy", "interact_id: mem08b_medicine"),
    ("Save Point", "Run 1", "memory_08", "Sleep Now", "What Mama Said", "Sleep Now · What Mama Said", "interact_id: mem08b_words"),
    ("Save Point", "Run 1", "memory_08", "Sleep Now", "The Music Box", "Sleep Now · The Music Box", "interact_id: mem08b_wind"),
    ("Save Point", "Run 1", "memory_08", "Sleep Now", "The Lamp", "Sleep Now · The Lamp", "interact_id: mem08b_lamp"),
    ("Save Point", "Run 1", "memory_08", "Sleep Now", "Baby, ____", "Sleep Now · Baby, ____", "interact_id: mem08b_sleep"),
    ("Save Point", "Run 1", "memory_08", "Sleep Now", "End of a chapter", "Sleep Now · End of a chapter", "all interactions solved"),
    ("Save Point", "Run 2", "ng_01_hands", "The Ward", "The Music Box", "The Ward · The Music Box", "interact_id: ng01_musicbox"),
    ("Save Point", "Run 2", "ng_01_hands", "The Ward", "The Towel", "The Ward · The Towel", "interact_id: ng01_towel"),
    ("Save Point", "Run 2", "ng_01_hands", "The Ward", "The Oximeter", "The Ward · The Oximeter", "interact_id: ng01_oximeter"),
    ("Save Point", "Run 2", "ng_01_hands", "The Ward", "The Blanket", "The Ward · The Blanket", "interact_id: ng01_blanket"),
    ("Save Point", "Run 2", "ng_02_fall", "The Ward in Autumn", "The Machines", "The Ward in Autumn · The Machines", "interact_id: ng02a_machine"),
    ("Save Point", "Run 2", "ng_02_fall", "The Ward in Autumn", "The Nurse", "The Ward in Autumn · The Nurse", "interact_id: ng02a_nurse"),
    ("Save Point", "Run 2", "ng_02_fall", "The Ward in Autumn", "Her Hand", "The Ward in Autumn · Her Hand", "interact_id: ng02a_hand"),
    ("Save Point", "Run 2", "ng_02_fall", "The Ward in Autumn", "The Candy Jar", "The Ward in Autumn · The Candy Jar", "interact_id: ng02a_jar"),
    ("Save Point", "Run 2", "ng_02b_office", "The Doctor's Office", "End of a chapter", "The Doctor's Office · End of a chapter", "CutsceneEntry, no interaction table"),
    ("Save Point", "Run 2", "ng_02c_nurse", "The Nurses' Station", "End of a chapter", "The Nurses' Station · End of a chapter", "CutsceneEntry; card drag not saved"),
    ("Save Point", "Run 2", "ng_03_rescue", "The First Rescue", "The First Rescue", "The First Rescue · The First Rescue", "interact_id: ng03v2_rescue_1; level/interaction share a name"),
    ("Save Point", "Run 2", "ng_05_ending", "The Last Decision", "End of a chapter", "The Last Decision · End of a chapter", "no interaction table"),
    ("UI Text", "—", "ui.slots.title_save", "", "", "Save", "save panel title"),
    ("UI Text", "—", "ui.slots.title_load", "", "", "Load", "load panel title"),
    ("UI Text", "—", "ui.slots.slot", "", "", "Slot %d", "row head"),
    ("UI Text", "—", "ui.slots.empty", "", "", "Empty", "empty slot"),
    ("UI Text", "—", "ui.slots.chapter_end", "", "", "End of a chapter", "no current interaction"),
    ("UI Text", "—", "ui.slots.saved", "", "", "Saved.", "save feedback"),
    ("UI Text", "—", "ui.slots.overwrite", "", "", "Click again to overwrite.", "overwrite confirmation"),
    ("UI Text", "—", "ui.slots.load_failed", "", "", "This save could not be opened.", "load failure"),
    ("UI Text", "—", "ui.slots.none", "", "", "No saves yet.", "no save data"),
    ("UI Text", "—", "ui.slots.back", "", "", "Back", "close button"),
]

assert len(zh_rows) == len(en_rows), "中英行数必须一一对应"


def build_sheet(wb, sheet_name, headers, rows, widths):
    ws = wb.create_sheet(sheet_name)
    ws.append(headers)
    for idx, row in enumerate(rows, start=1):
        ws.append([idx, *row])

    for c in ws[1]:
        c.fill = header_fill
        c.font = Font(bold=True, color=XL_HEADER_TEXT, size=11)
        c.alignment = Alignment(horizontal="center", vertical="center")
        c.border = Border(bottom=thin)

    last_row = 1 + len(rows)
    for r in range(2, last_row + 1):
        is_ui = ws.cell(row=r, column=2).value in ("UI文案", "UI Text")
        for c in ws[r]:
            c.font = Font(color=XL_BODY, size=10)
            c.alignment = Alignment(vertical="center", wrap_text=True)
            if is_ui:
                c.fill = ui_fill
        ws.cell(row=r, column=1).alignment = Alignment(horizontal="center", vertical="center")
        ws.cell(row=r, column=7).font = Font(bold=True, color=XL_BODY, size=10)

    for col, width in widths.items():
        ws.column_dimensions[col].width = width
    ws.freeze_panes = "B2"
    ws.auto_filter.ref = f"A1:H{last_row}"
    ws.row_dimensions[1].height = 24
    ws.sheet_view.showGridLines = False
    return ws


wb = Workbook()
wb.remove(wb.active)
wb.properties.title = "存档点名称中英对照文案表"

build_sheet(
    wb, "中文",
    ["序号", "分类", "周目", "标识 ID", "关卡名称", "交互名称", "显示文案", "备注"],
    zh_rows,
    {"A": 6, "B": 10, "C": 9, "D": 26, "E": 16, "F": 18, "G": 38, "H": 42},
)
build_sheet(
    wb, "英文",
    ["No.", "Category", "Run", "ID", "Level", "Interaction", "Display", "Notes"],
    en_rows,
    {"A": 6, "B": 12, "C": 9, "D": 26, "E": 24, "F": 24, "G": 48, "H": 46},
)

wb.save("M:/documents/GameProject/SweetDream v0.9/docs/存档点名称中英对照文案表.xlsx")
