"""把网上取的真实注射器推注音效转成项目通用的 16bit PCM 单声道 WAV。

源：assets/audio/source/ng_syringe_push_cc0.mp3
    48kHz / 立体声 / 320kbps，整条 48.6 秒里是「抽气 / 把气推出去」反复多次。
    逐条量过包络后取 6.42 → 6.86 秒这一记（只取后半截）：
        6.10 起音（约 -50dB 底噪里浮起来）
        6.42 进中段 —— 从这里切入，听起来就是「已经在推了」
        6.74 峰值（活塞压到最紧）
        6.80 断掉 —— 就是活塞到底那一下，后面只剩房间底噪
    为什么不从 6.10 整条拿：整条 0.76 秒是「慢慢越推越紧」的长包络，
    而游戏里活塞行程只有 88.8 像素，玩家一甩手 0.2~0.4 秒就到底；
    长包络会让「嗒」响完之后嘶声还在涨，像是针还在推。
    只取末段 0.44 秒，嘶声恰好在「嗒」那一帧收在最强处，两层才对得上。
    出处：Freesound「Syringe with Air」(RICHERlandTV, sound 856236)
          https://freesound.org/people/RICHERlandTV/sounds/856236/
          许可 CC0 1.0（可商用、无需署名）；检索时按 license:"Creative Commons 0" 过滤。
          选它的理由：这是唯一一条「手推活塞、气体被挤出去」的真实录音，
          有缓慢渐强再骤然收住的包络，正好是针管推到底的手感；
          其余候选（taure 的 syringe.wav / Syringe with Liquid）都是往水里打的水声，
          接进 ICU 场景会像水枪。Insulin Pen 那类则是笔芯棘轮的等距咔嗒，不是推注。

产物：assets/audio/sfx_ng_push.wav —— 第二周目第三关（三个抢救阶段）共用，
    在玩家第一次推动某支针的活塞时触发（interact_ng_rescue01.gd::_on_drag）。
    44100Hz / 单声道 / 16bit PCM，与 sfx_ng_glass、sfx_ng_cart 同一规格。

电平为什么要比别的一档低：
    ng_syringe 那记「嗒」（活塞到底的确认声）峰值 -11.7dB、RMS -32dB，
    是一条短促的计数锚点。ng_push 是垫在它下面的持续摩擦层，本身有 0.7 秒，
    RMS 一高就会把后续的警报、滴声糊住，所以 RMS 定 -24dB、峰值不超过 -6dB，
    进游戏再走 AudioDirector 的 -20dB 默认档 —— 听到的是「有东西在推」，
    而不是「有人在吹话筒」。

为什么要有这一层：
  1. 素材是 48k 立体声 MP3，项目里其余音效全是 44.1k 单声道 16bit PCM。
  2. 手机录音的底噪集中在低频（手摩擦、桌面震动），120Hz 以下要切掉；
     8kHz 以上是手机麦克风的嘶声，留一点做「气」的质感就够，9kHz 处缓降。
  3. 源文件保留在 source/ 下不动，以后换素材覆盖它、重跑本脚本即可。

注意：tools/gen_ng_assets.py::make_sfx_push() 生成的是旧的合成占位（闷响 + 一点液体），
本脚本的产物会覆盖同一个 res://assets/audio/sfx_ng_push.wav。
重跑 gen_ng_assets.py 会把占位写回来 —— 那时再跑一次本脚本即可。

用法：python3 tools/convert_syringe_sfx.py
"""

from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import butter, resample_poly, sosfiltfilt

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "assets" / "audio" / "source" / "ng_syringe_push_cc0.mp3"
OUT = ROOT / "assets" / "audio" / "sfx_ng_push.wav"

TARGET_SR = 44100
# 选中的那一记：从推进中段切到「到底」那一帧
SEG_START = 6.42
SEG_END = 6.86
# 垫在 ng_syringe 那记「嗒」下面，宁轻勿抢
TARGET_RMS_DB = -24.0
MAX_PEAK_DB = -6.0
HIGHPASS_HZ = 120.0
LOWPASS_HZ = 9000.0
FADE_IN_SEC = 0.012
FADE_OUT_SEC = 0.030

# 音色校正：原录音是「把气从针管里吹出去」，能量峰在 2~4kHz（正是耳朵最敏感那段），
# 纯嘶声进游戏会像漏气、不像推活塞。下面三条固定 EQ 把它压回 500~1500Hz 的「噗嗤」：
#   低架 +7dB @500Hz   —— 给活塞摩擦一个厚度
#   峰切 −6dB @2800Hz  —— 削掉最刺的那块
#   高架 −8dB @4200Hz  —— 手机麦克风的嘶声收掉，只留一点空气感
EQ_LOW_SHELF = (500.0, 7.0)
EQ_PEAK_CUT = (2800.0, -6.0, 1.0)
EQ_HIGH_SHELF = (4200.0, -8.0)


def _biquad(kind: str, sr: int, f0: float, gain_db: float, q: float = 0.7071) -> np.ndarray:
    """RBJ 音频 EQ 手册的 shelf / peaking 系数，返回归一化后的一组 biquad 系数。"""
    a = 10.0 ** (gain_db / 40.0)
    w0 = 2.0 * np.pi * f0 / sr
    cw, sw = np.cos(w0), np.sin(w0)
    alpha = sw / (2.0 * q)
    if kind == "low_shelf":
        sq = 2.0 * np.sqrt(a) * alpha
        b0 = a * ((a + 1) - (a - 1) * cw + sq)
        b1 = 2 * a * ((a - 1) - (a + 1) * cw)
        b2 = a * ((a + 1) - (a - 1) * cw - sq)
        a0 = (a + 1) + (a - 1) * cw + sq
        a1 = -2 * ((a - 1) + (a + 1) * cw)
        a2 = (a + 1) + (a - 1) * cw - sq
    elif kind == "high_shelf":
        sq = 2.0 * np.sqrt(a) * alpha
        b0 = a * ((a + 1) + (a - 1) * cw + sq)
        b1 = -2 * a * ((a - 1) + (a + 1) * cw)
        b2 = a * ((a + 1) + (a - 1) * cw - sq)
        a0 = (a + 1) - (a - 1) * cw + sq
        a1 = 2 * ((a - 1) - (a + 1) * cw)
        a2 = (a + 1) - (a - 1) * cw - sq
    else:  # peak
        b0 = 1 + alpha * a
        b1 = -2 * cw
        b2 = 1 - alpha * a
        a0 = 1 + alpha / a
        a1 = -2 * cw
        a2 = 1 - alpha / a
    return np.array([b0, b1, b2, a0, a1, a2], dtype=np.float64)


def _apply_biquad(x: np.ndarray, c: np.ndarray) -> np.ndarray:
    b = c[:3] / c[3]
    a = c[3:] / c[3]
    return sosfiltfilt(np.array([[b[0], b[1], b[2], 1.0, a[1], a[2]]]), x)


def db(x: float) -> float:
    return 20.0 * np.log10(max(x, 1e-9))


def main() -> None:
    data, sr = sf.read(str(SRC), always_2d=True)
    mono = data.mean(axis=1).astype(np.float64)

    a = int(round(SEG_START * sr))
    b = int(round(SEG_END * sr))
    mono = mono[a:b]

    if sr != TARGET_SR:
        g = np.gcd(int(sr), TARGET_SR)
        mono = resample_poly(mono, TARGET_SR // g, int(sr) // g)

    # 低频是手/桌子的震动，高频是手机麦克风嘶声 —— 两头都要收
    sos = butter(2, HIGHPASS_HZ / (TARGET_SR / 2), btype="highpass", output="sos")
    mono = sosfiltfilt(sos, mono)
    sos = butter(4, LOWPASS_HZ / (TARGET_SR / 2), btype="lowpass", output="sos")
    mono = sosfiltfilt(sos, mono)

    # 音色：把「吹气」掰成「推活塞」
    mono = _apply_biquad(mono, _biquad("low_shelf", TARGET_SR, *EQ_LOW_SHELF))
    mono = _apply_biquad(mono, _biquad("peak", TARGET_SR,
            EQ_PEAK_CUT[0], EQ_PEAK_CUT[1], EQ_PEAK_CUT[2]))
    mono = _apply_biquad(mono, _biquad("high_shelf", TARGET_SR, *EQ_HIGH_SHELF))

    # 去掉首尾直流偏置，再补淡入淡出（结尾是硬断，不淡会「啪」一声）
    mono -= np.mean(mono)
    n_in = max(int(FADE_IN_SEC * TARGET_SR), 1)
    n_out = max(int(FADE_OUT_SEC * TARGET_SR), 1)
    mono[:n_in] *= np.linspace(0.0, 1.0, n_in)
    mono[-n_out:] *= np.linspace(1.0, 0.0, n_out)

    # 电平：先按 RMS 归一，再把峰值压回上限
    rms = float(np.sqrt(np.mean(mono ** 2)))
    mono *= 10 ** ((TARGET_RMS_DB - db(rms)) / 20.0)
    peak = float(np.max(np.abs(mono)))
    if db(peak) > MAX_PEAK_DB:
        mono *= 10 ** ((MAX_PEAK_DB - db(peak)) / 20.0)

    OUT.parent.mkdir(parents=True, exist_ok=True)
    sf.write(str(OUT), mono.astype(np.float32), TARGET_SR, subtype="PCM_16")

    print(f"写入 {OUT.relative_to(ROOT)}")
    print(f"  时长 {len(mono) / TARGET_SR:.3f}s  RMS {db(np.sqrt(np.mean(mono ** 2))):.1f}dB"
          f"  峰值 {db(np.max(np.abs(mono))):.1f}dB")


if __name__ == "__main__":
    main()
