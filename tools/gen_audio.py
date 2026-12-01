# -*- coding: utf-8 -*-
"""《甜梦》第一关 占位音频合成器（纯标准库，无外部素材、无版权风险）

产出 assets/audio/ 下 10 个 wav：
  bgm_musicbox.wav  八音盒主旋律（16 小节循环，C 大调，可无缝 loop）
  amb_cicada.wav    蝉鸣（8s 可循环）
  amb_monitor.wav   监护仪滴滴声（8s 循环，60bpm，极轻）
  sfx_lid/chime/paper/clip/whoosh/cloud.wav
  sfx_glitch.wav    绿太阳彩蛋：滑音先上后下 + 方波/比特粉碎的「故障」音色

用法：python tools/gen_audio.py
"""

import math
import os
import random
import struct
import wave

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "audio")

# ---------------------------------------------------------------- 基础工具


def save(name, data, peak=0.9):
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


def biquad_bandpass(sig, fc, q):
    w0 = 2.0 * math.pi * fc / SR
    alpha = math.sin(w0) / (2.0 * q)
    b0, b1, b2 = alpha, 0.0, -alpha
    a0, a1, a2 = 1.0 + alpha, -2.0 * math.cos(w0), 1.0 - alpha
    b0, b1, b2, a1, a2 = b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0
    y = [0.0] * len(sig)
    x1 = x2 = y1 = y2 = 0.0
    for i, x in enumerate(sig):
        v = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1 = x1, x
        y2, y1 = y1, v
        y[i] = v
    return y


def biquad_lowpass(sig, fc, q=0.707):
    w0 = 2.0 * math.pi * fc / SR
    alpha = math.sin(w0) / (2.0 * q)
    c = math.cos(w0)
    b0 = (1.0 - c) * 0.5
    b1 = 1.0 - c
    b2 = (1.0 - c) * 0.5
    a0 = 1.0 + alpha
    a1 = -2.0 * c
    a2 = 1.0 - alpha
    b0, b1, b2, a1, a2 = b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0
    y = [0.0] * len(sig)
    x1 = x2 = y1 = y2 = 0.0
    for i, x in enumerate(sig):
        v = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1 = x1, x
        y2, y1 = y1, v
        y[i] = v
    return y


NOTE = {
    "A3": 220.00, "C4": 261.63, "D4": 293.66, "E4": 329.63, "F4": 349.23,
    "G3": 196.00, "F3": 174.61, "A4": 440.00,
    "C5": 523.25, "D5": 587.33, "E5": 659.25, "F5": 698.46, "G5": 783.99,
    "A5": 880.00, "B5": 987.77,
    "C6": 1046.50, "D6": 1174.66, "E6": 1318.51, "G6": 1567.98,
}

# ---------------------------------------------------------------- 八音盒


def musicbox_bell(t, f, amp, decay=2.6):
    """八音盒音色：基频 + 少量二三次泛音，快速衰减，带极短金属起振。"""
    env = math.exp(-t * decay) * (1.0 - math.exp(-t * 900.0))
    v = math.sin(2.0 * math.pi * f * t)
    v += 0.30 * math.sin(2.0 * math.pi * f * 2.002 * t + 0.4)
    v += 0.14 * math.sin(2.0 * math.pi * f * 3.01 * t + 1.1)
    v += 0.06 * math.sin(2.0 * math.pi * f * 4.02 * t + 2.0)
    return v * env * amp


# (起始拍, 音名, 衰减系数)
MELODY = [
    (0, "C5", 2.9), (1, "E5", 2.6), (2, "G5", 2.0),
    (3, "A5", 2.0), (4, "G5", 2.4), (5, "E5", 2.9),
    (6, "F5", 2.2), (7, "A5", 2.0), (8, "C6", 1.6),
    (9, "E6", 1.7), (10, "D6", 2.0), (11, "C6", 2.4),
    (12, "D5", 3.0), (13, "F5", 2.4), (14, "A5", 1.9),
    (15, "G5", 2.0), (16, "F5", 2.4), (17, "D5", 2.9),
    (18, "C5", 2.9), (19, "E5", 2.6), (20, "G5", 2.0),
    (21, "E5", 2.6), (22, "D5", 2.9), (23, "C5", 1.5),
]
BASS = [(0, "C4"), (3, "A3"), (6, "F3"), (9, "C4"),
        (12, "D4"), (15, "G3"), (18, "C4"), (21, "C4")]


def gen_musicbox():
    beat = 0.52
    total = int(24 * beat * SR)
    buf = [0.0] * total
    voices = []
    for b, name, dec in MELODY:
        voices.append((int(b * beat * SR), NOTE[name], 0.30, dec))
    for b, name in BASS:
        voices.append((int(b * beat * SR), NOTE[name], 0.13, 3.4))
    for start, f, amp, dec in voices:
        n = int(SR * 2.4)
        for i in range(n):
            v = musicbox_bell(i / float(SR), f, amp, dec)
            if abs(v) < 1e-5 and i > SR * 0.05:
                break
            buf[(start + i) % total] += v          # 尾音回卷 -> 无缝循环
    # 一点很轻的板响底噪，增加木质房间感
    rnd = random.Random(3)
    for i in range(total):
        buf[i] += (rnd.random() - 0.5) * 0.0016
    return buf


# ---------------------------------------------------------------- 蝉鸣


def gen_cicada():
    rnd = random.Random(11)
    dur = 9.0
    n = int(dur * SR)
    dry = [rnd.uniform(-1.0, 1.0) for _ in range(n)]
    hi = biquad_bandpass(dry, 5200.0, 1.6)
    hi2 = biquad_bandpass(dry, 7400.0, 2.4)
    out = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        am = 0.5 + 0.5 * math.sin(2.0 * math.pi * (44.0 + 5.0 * math.sin(t * 0.4)) * t)
        swell = 0.55 + 0.45 * math.sin(2.0 * math.pi * 0.085 * t - 0.6)
        env = 0.15 + 0.85 * swell
        out[i] = (hi[i] * 0.9 + hi2[i] * 0.35) * (0.35 + 0.65 * am) * env
    # 循环体 8s，末段 1s 与开头交叉淡化
    body_n = int(8.0 * SR)
    xf = int(1.0 * SR)
    body = out[:body_n]
    tail = out[body_n:body_n + xf]
    for i in range(xf):
        k = i / float(xf)
        body[i] = body[i] * k + tail[i] * (1.0 - k)
    return body


# ---------------------------------------------------------------- 监护仪


def gen_monitor():
    n = int(8.0 * SR)
    buf = [0.0] * n
    for beat in range(8):
        start = int(beat * SR)
        for i in range(int(0.10 * SR)):
            t = i / float(SR)
            env = math.exp(-t * 46.0) * (1.0 - math.exp(-t * 2600.0))
            v = math.sin(2.0 * math.pi * 1000.0 * t) * 0.9
            v += math.sin(2.0 * math.pi * 2000.0 * t) * 0.08
            buf[(start + i) % n] += v * env * 0.5
    return buf


# ---------------------------------------------------------------- 音效


def gen_lid():
    rnd = random.Random(5)
    n = int(0.55 * SR)
    buf = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        click = (rnd.random() - 0.5) * math.exp(-t * 260.0) * 0.5
        thump = math.sin(2.0 * math.pi * 220.0 * t) * math.exp(-t * 26.0) * 0.32
        wood = math.sin(2.0 * math.pi * 640.0 * t) * math.exp(-t * 60.0) * 0.12
        buf[i] = click + thump + wood
    hp = biquad_bandpass(buf, 1800.0, 0.9)
    for i in range(n):
        buf[i] = buf[i] * 0.7 + hp[i] * 0.3
    return buf


def gen_chime():
    n = int(1.8 * SR)
    buf = [0.0] * n
    parts = [(0.0, "G5", 0.30, 1.9), (0.10, "C6", 0.22, 2.4), (0.20, "E6", 0.16, 2.8)]
    for off, name, amp, dec in parts:
        s = int(off * SR)
        for i in range(n - s):
            buf[s + i] += musicbox_bell(i / float(SR), NOTE[name], amp, dec)
    return buf


def gen_menu_note():
    """开始界面点击音：只有一个八音盒的单音，很轻、很长，落在空气里。
    刻意做成「表层」的声音 —— 不带任何低频体感，也绝不触发现实层的监护仪。"""
    n = int(2.2 * SR)
    buf = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        buf[i] = musicbox_bell(t, NOTE["C6"], 0.55, 1.7)
    return buf


def gen_glitch():
    """绿太阳彩蛋音效：一条先升后降的滑音，配方波 + 比特粉碎的故障质感。

    和 sfx_chime 刻意反着做：chime 是纯正弦泛音的八音盒大三和弦、音高一级一级往上爬；
    这条是单声部、奇次谐波（方波）、音高先冲到顶再滑落，中间还夹了几下断音，
    听上去像「有什么东西不太对」。两者在音色和音高走向上都不会被混为一谈。
    """
    dur = 1.30
    n = int(dur * SR)
    out = [0.0] * n
    f_lo, f_top, f_end = 290.0, 1380.0, 196.0
    u_top = 0.44                       # 44% 处到达顶点，之后一路往下滑
    phase = 0.0
    hold_v = 0.0
    hold_n = 0
    bit = 26.0                         # 幅度量化级数（越低越脏）
    # 四段不规则断音：(起, 止, 剩余增益)，第三个 0.0 是真正的一刀切空
    gates = ((0.365, 0.395, 0.12), (0.600, 0.625, 0.06),
             (0.780, 0.800, 0.0), (0.885, 0.895, 0.25))
    for i in range(n):
        t = i / float(SR)
        u = t / dur
        # 音高：先去（对数域直冲），再回（落得比升得急），一个不对称的拱
        if u < u_top:
            k = u / u_top
            k = k * k * (3.0 - 2.0 * k)            # smoothstep，起手不突兀
            f = f_lo * (f_top / f_lo) ** k
        else:
            k = (u - u_top) / (1.0 - u_top)
            f = f_top * (f_end / f_top) ** (k ** 0.78)
        # 一点不该有的抖动：让滑音听着「不太对劲」，但还没散成噪音
        f *= 1.0 + 0.028 * math.sin(2.0 * math.pi * 21.0 * t) \
            + 0.016 * math.sin(2.0 * math.pi * 5.7 * t + 1.3)
        phase += 2.0 * math.pi * f / SR

        sq = 1.0 if math.sin(phase) >= 0.0 else -1.0
        v = sq * 0.42                              # 方波：只有奇次谐波，簧片味
        v += math.sin(phase * 0.5) * 0.18          # 低八度垫一点体积
        v += math.sin(phase * 2.03) * 0.10         # 微微失谐的二次泛音
        v *= 0.72 + 0.28 * math.sin(2.0 * math.pi * 37.0 * t)   # 环调：金属味

        env = (1.0 - math.exp(-t * 260.0)) * min(1.0, (1.0 - u) / 0.22) ** 1.2
        v *= env

        # 采样保持 + 幅度量化 = 比特粉碎的沙砾感
        hold_n -= 1
        if hold_n <= 0:
            hold_n = 4                             # ~11kHz 的保持率
            hold_v = round(v * bit) / bit
        v = hold_v

        for g0, g1, gk in gates:
            if g0 <= u <= g1:
                v *= gk
        out[i] = v

    # 尾巴上撒一层极轻的高频颗粒，别让它收得太干净
    rnd = random.Random(31)
    for i in range(n):
        t = i / float(SR)
        if t > 0.7:
            out[i] += (rnd.random() - 0.5) * 0.05 * math.exp(-(t - 0.7) * 6.0)
    # 比特粉碎会在 16k 以上堆一堆刺耳的渣，补一级很轻的低通把它磨圆：
    # 故障感留在 2~8k，耳朵不疼。
    return biquad_lowpass(out, 9000.0, 0.707)


def gen_paper():
    rnd = random.Random(9)
    n = int(0.42 * SR)
    dry = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        # 三次轻擦，模拟纸张/笔尖落纸
        e = 0.0
        for k, off in enumerate((0.0, 0.11, 0.24)):
            d = t - off
            if 0.0 <= d < 0.09:
                e += math.sin(math.pi * d / 0.09) * (0.6 if k == 0 else 0.35)
        dry[i] = (rnd.random() - 0.5) * e
    band = biquad_bandpass(dry, 3200.0, 0.8)
    muff = biquad_lowpass(dry, 900.0)
    out = [band[i] * 0.85 + muff[i] * 0.6 for i in range(n)]
    return out


def gen_clip():
    rnd = random.Random(13)
    n = int(0.4 * SR)
    buf = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        dust = (rnd.random() - 0.5) * math.exp(-t * 320.0) * 0.7
        knock = math.sin(2.0 * math.pi * 420.0 * t) * math.exp(-t * 55.0) * 0.4
        ping = math.sin(2.0 * math.pi * 1180.0 * t) * math.exp(-t * 34.0) * 0.22
        buf[i] = dust + knock + ping
    return buf


def gen_whoosh():
    rnd = random.Random(17)
    n = int(1.6 * SR)
    dry = [rnd.uniform(-1.0, 1.0) for _ in range(n)]
    out = [0.0] * n
    for i in range(n):
        t = i / float(n)
        env = math.sin(math.pi * min(1.0, t * 1.05)) ** 1.6
        out[i] = dry[i] * env
    band = biquad_bandpass(out, 1400.0, 0.6)
    low = biquad_lowpass(out, 500.0)
    for i in range(n):
        out[i] = band[i] * 0.8 + low[i] * 0.9
    return out


def gen_cloud():
    rnd = random.Random(23)
    n = int(3.2 * SR)
    dry = [rnd.uniform(-1.0, 1.0) for _ in range(n)]
    air = biquad_bandpass(dry, 1100.0, 0.7)
    air2 = biquad_bandpass(dry, 2600.0, 1.2)
    out = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        env = (1.0 - math.exp(-t * 1.4)) * math.exp(-max(0.0, t - 0.9) * 1.1)
        sway = 0.75 + 0.25 * math.sin(2.0 * math.pi * 0.55 * t)
        out[i] = (air[i] + 0.4 * air2[i]) * env * sway * 0.7
    return out


def main():
    print("合成音频 ->", os.path.normpath(OUT))
    save("bgm_musicbox.wav", gen_musicbox(), 0.72)
    save("amb_cicada.wav", gen_cicada(), 0.55)
    save("amb_monitor.wav", gen_monitor(), 0.6)
    save("sfx_lid.wav", gen_lid(), 0.8)
    save("sfx_chime.wav", gen_chime(), 0.7)
    save("sfx_paper.wav", gen_paper(), 0.55)
    save("sfx_clip.wav", gen_clip(), 0.75)
    save("sfx_whoosh.wav", gen_whoosh(), 0.7)
    save("sfx_cloud.wav", gen_cloud(), 0.55)
    save("sfx_glitch.wav", gen_glitch(), 0.7)
    save("sfx_menu_note.wav", gen_menu_note(), 0.34)


if __name__ == "__main__":
    main()
