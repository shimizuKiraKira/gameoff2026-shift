# -*- coding: utf-8 -*-
"""生成第一关「五个八分音符」的占位音效（纯标准库，无版权风险）。

用法：python tools/gen_note_audio.py

产出 assets/audio/sfx_note_1..5.wav —— 五个独立的八音盒单音，
按 C5 D5 E5 G5 A5（C 大调五声音阶）上行，一个音比一个音亮一点、
余音长一点，连起来就是一句往上走的短乐句。第五个音再叠一个 E6 泛音收束。

正式音频进场时按同名覆盖即可，AudioDirector 与关卡配置都不用改。
"""

import math
import os
import struct
import wave

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "audio")

# 五个音：(音名, 频率, 衰减, 附加泛音列表[(频率, 幅度, 衰减)])
NOTES = [
    ("C5", 523.25, 2.9, []),
    ("D5", 587.33, 2.7, []),
    ("E5", 659.25, 2.5, []),
    ("G5", 783.99, 2.3, []),
    ("A5", 880.00, 2.0, [(1318.51, 0.26, 1.7)]),   # A5 + E6：五度收束
]

DUR = 1.9


def save(name, data, peak=0.6):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name)
    hi = max(1e-9, max(abs(v) for v in data))
    g = peak / hi if hi > 0 else 1.0
    buf = bytearray()
    for v in data:
        s = v * g
        s = 1.0 if s > 1.0 else (-1.0 if s < -1.0 else s)
        buf += struct.pack("<h", int(s * 32767))
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(bytes(buf))
    print("  %-22s %5.2fs" % (name, len(data) / float(SR)))


def musicbox_bell(t, f, amp, decay):
    """八音盒音色：基频 + 少量二三次泛音，快速衰减，带极短金属起振。"""
    env = math.exp(-t * decay) * (1.0 - math.exp(-t * 900.0))
    v = math.sin(2.0 * math.pi * f * t)
    v += 0.30 * math.sin(2.0 * math.pi * f * 2.002 * t + 0.4)
    v += 0.14 * math.sin(2.0 * math.pi * f * 3.01 * t + 1.1)
    v += 0.06 * math.sin(2.0 * math.pi * f * 4.02 * t + 2.0)
    return v * env * amp


def gen_note(f, decay, extra):
    n = int(DUR * SR)
    buf = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        v = musicbox_bell(t, f, 1.0, decay)
        for ef, ea, ed in extra:
            v += musicbox_bell(t, ef, ea, ed)
        # 收尾做一次很短的淡出，避免循环/截断时爆音
        tail = (DUR - t) / 0.12
        if tail < 1.0:
            v *= max(0.0, tail)
        buf[i] = v
    return buf


def main():
    print("合成音符音效 ->", os.path.normpath(OUT))
    for i, (name, f, dec, extra) in enumerate(NOTES, start=1):
        save("sfx_note_%d.wav" % i, gen_note(f, dec, extra), 0.62)
        print("    note_%d = %s (%.2f Hz)" % (i, name, f))


if __name__ == "__main__":
    main()
