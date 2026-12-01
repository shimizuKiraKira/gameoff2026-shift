#!/usr/bin/env python3
"""把玩家的自动存档恢复成「一周目、从头开始」。

    python tools/restore_run1.py            # 干正事（先备份）
    python tools/restore_run1.py --dry-run  # 只看会改什么，不落盘
    python tools/restore_run1.py --close-game  # 有 F5 实例时先关掉再改

为什么需要这一条命令（见 .workbuddy/memory 里四次手改的记录）：
  1. 只翻 next_run 不清 completed，进一周目会被「整关跳过」一路推到结局；
  2. F5 运行实例内存里是旧 _data，改完磁盘档它下一次 save_game() 会写回去 ——
     所以必须先把那个进程关掉（编辑器不动）。
  3. 走的是玩家档 user://sweet_dream_save.json，不是 tools/ 的 dev 档；
     三个手动存档位 saves/slot_*.json 一律不碰。
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SAVE_NAME = "sweet_dream_save.json"


# ------------------------------------------------------------------ 路径

def project_name() -> str:
    """从 project.godot 的 config/name 取 Godot 用户目录名。"""
    text = (ROOT / "project.godot").read_text(encoding="utf-8", errors="replace")
    m = re.search(r'^config/name="(.*)"', text, re.M)
    if not m:
        raise SystemExit("project.godot 里找不到 config/name")
    return m.group(1)


def save_path() -> Path:
    appdata = os.environ.get("APPDATA")
    base = Path(appdata) / "Godot" / "app_userdata" if appdata else Path.home() / ".local/share/godot/app_userdata"
    return base / project_name() / SAVE_NAME


# ------------------------------------------------------------------ 进程

def running_game_instances() -> list[tuple[int, str]]:
    """返回 F5 运行实例 (pid, cmdline)。编辑器命令行里只有 --editor，没有 --editor-pid。"""
    try:
        if os.name == "nt":
            ps = (
                "Get-CimInstance Win32_Process | Where-Object { $_.Name -like 'Godot*' } | "
                "ForEach-Object { \"$($_.ProcessId)`t$($_.CommandLine)\" }"
            )
            proc = subprocess.run(
                ["powershell", "-NoProfile", "-NonInteractive", "-Command", ps],
                capture_output=True, timeout=30,
            )
        else:
            proc = subprocess.run(["ps", "-eo", "pid=,args="], capture_output=True, timeout=30)
        # 中文 Windows 的 powershell 输出是 GBK，别硬按 utf-8 解
        raw = proc.stdout or b""
        for enc in ("utf-8", "gbk", "mbcs"):
            try:
                out = raw.decode(enc)
                break
            except (UnicodeDecodeError, LookupError):
                continue
        else:
            out = raw.decode("utf-8", errors="replace")
    except Exception as exc:  # 查不到就当没有，后面还有回读断言兜底
        print(f"[warn] 查不到 Godot 进程：{exc}")
        return []

    found: list[tuple[int, str]] = []
    for line in out.splitlines():
        line = line.strip()
        if "--editor-pid" not in line:  # F5 实例才带这个参数
            continue
        parts = line.split("\t", 1)
        if len(parts) != 2 or not parts[0].isdigit():
            continue
        found.append((int(parts[0]), parts[1]))
    return found


def kill(pid: int) -> None:
    if os.name == "nt":
        # 不收 stdout：中文 Windows 的 taskkill 回的是 GBK，按 utf-8 解会抛
        # UnicodeDecodeError（读线程里报一串没用处的堆栈，命令其实已经生效）。
        subprocess.run(["taskkill", "/PID", str(pid), "/F"], capture_output=True)
    else:
        os.kill(pid, 9)


# ------------------------------------------------------------------ 判定（镜像 GameGlobal / MenuState）

def planned_run(d: dict) -> int:
    run = min(max(int(d.get("next_run", 1)), 1), 2)
    if run == 2 and not bool(d.get("cleared_run_1", False)):
        return 1
    return run


def menu_stage(d: dict) -> int:
    """1 初见 / 2 待入二周目 / 3 已结束 —— 与 scripts/menu/menu_state.gd 一致。"""
    if planned_run(d) == 2:
        return 2
    return 3 if bool(d.get("cleared_run_2", False)) else 1


def summarise(d: dict) -> str:
    return (
        f"next_run={d.get('next_run')} cleared_1={bool(d.get('cleared_run_1'))} "
        f"cleared_2={bool(d.get('cleared_run_2'))} "
        f"completed={len(d.get('completed') or {})} completed_ng={len(d.get('completed_ng') or {})} "
        f"→ planned_run={planned_run(d)} stage={menu_stage(d)}"
    )


# ------------------------------------------------------------------ 主流程

def main() -> int:
    ap = argparse.ArgumentParser(description="把玩家自动存档恢复成一周目从头开始")
    ap.add_argument("--dry-run", action="store_true", help="只打印，不写盘")
    ap.add_argument("--close-game", action="store_true", help="自动关掉 F5 运行实例（编辑器保留）")
    ap.add_argument("--save", help="手动指定存档路径（默认取 Godot 用户目录）")
    args = ap.parse_args()

    path = Path(args.save) if args.save else save_path()
    if not path.exists():
        print(f"[err] 找不到存档：{path}")
        return 1

    data = json.loads(path.read_text(encoding="utf-8"))
    print(f"[save] {path}")
    print(f"[before] {summarise(data)}")

    games = running_game_instances()
    if games:
        for pid, cmd in games:
            print(f"[warn] 游戏实例在跑：PID {pid}")
        if args.close_game:
            for pid, _ in games:
                kill(pid)
                print(f"[kill] PID {pid}")
            time.sleep(0.8)
            left = running_game_instances()
            if left:
                print(f"[err] 还有 {len(left)} 个实例没退出，先手动关掉再跑")
                return 2
        else:
            print("[err] 游戏还开着，它内存里的旧进度会把这次的修改写回去。")
            print("      关掉那个运行窗口后重跑，或加 --close-game（只关游戏，不动编辑器）。")
            return 2

    changed = data.get("next_run") != 1 or (data.get("completed") or {}) != {}
    data["next_run"] = 1
    data["completed"] = {}
    print(f"[after ] {summarise(data)}")

    if args.dry_run:
        print("[dry-run] 没写盘。")
        return 0
    if not changed:
        print("[ok] 已经是一周目从头，无需改动。")
        return 0

    stamp = time.strftime("%Y%m%d_%H%M%S")
    backup = path.with_name(f"{path.name}.before_run1_restore_{stamp}")
    shutil.copy2(path, backup)
    print(f"[backup] {backup.name}")

    path.write_text(json.dumps(data, ensure_ascii=False, indent="\t"), encoding="utf-8")
    reread = json.loads(path.read_text(encoding="utf-8"))
    assert planned_run(reread) == 1, "回读后 planned_run 不是 1"
    assert menu_stage(reread) == 1, "回读后菜单不在初见态"
    print("[ok] 已恢复：planned_run=1 / stage=1（初见）。F5 重新进游戏即可。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
