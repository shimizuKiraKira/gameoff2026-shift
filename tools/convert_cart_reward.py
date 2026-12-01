"""合成第二轮推车「重推成功」的奖励音：一记柔和的双音上行（G4 -> C5）。

产物：
  assets/audio/sfx_ng_reward.wav   陷阱后重推推车成功的奖励反馈

为什么合成而不是找素材（2026-12-01 用户要求）：
  「不要太尖锐，给玩家一个反馈感就可以」——尖锐感来自三处：
  高基频、丰富高次谐波、起步太快的 attack。外部素材这三样都不可控，
  干脆自己生成：正弦为主 + 少量二三次谐波 + 8ms 起音 + 2.2kHz 低通，
  听感是圆润的木琴「叮-咚」，亮度压在「确认」而不是「提示音」上。

用法：
  python3 tools/convert_cart_reward.py
"""

from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "audio" / "sfx_ng_reward.wav"

TARGET_SR = 44100
TARGET_RMS_DB = -23.0     # 与项目其他音效同一基准，播放时再抬
MAX_PEAK_DB = -6.0        # 柔和音不必顶满，留点余量

## 两记音：G4 -> C5（纯四度上行，「成了」的语感），第二记稍轻
NOTES = [
    (392.00, 0.000, 0.60),
    (523.25, 0.100, 0.50),
]
NOTE_DUR = 0.50           # 单音长度（含衰减尾巴）
TAU = 0.15                # 指数衰减时间常数
ATTACK = 0.010            # 起音 10ms，慢一点就不炸
LP_HZ = 2200.0            # 低通：把「尖锐」的高次谐波滤掉
FADE_SEC = 0.04


def db(x: float) -> float:
    return 20.0 * np.log10(max(float(x), 1e-9))


def main() -> None:
    total = int(TARGET_SR * (NOTE_DUR + NOTES[-1][1] + 0.1))
    mix = np.zeros(total)

    for f, start, amp in NOTES:
        n = int(TARGET_SR * NOTE_DUR)
        t = np.arange(n) / TARGET_SR
        env = np.minimum(t / ATTACK, 1.0) * np.exp(-t / TAU)
        # 正弦为主，二/三次谐波给一点木琴质感，再高就没了（不尖锐的来源）
        w = (np.sin(2 * np.pi * f * t)
             + 0.25 * np.sin(4 * np.pi * f * t)
             + 0.07 * np.sin(6 * np.pi * f * t))
        i0 = int(TARGET_SR * start)
        mix[i0:i0 + n] += amp * w * env

    sos = butter(4, LP_HZ, btype="lowpass", fs=TARGET_SR, output="sos")
    mix = sosfilt(sos, mix)

    n = min(int(TARGET_SR * FADE_SEC), len(mix))
    mix[-n:] *= np.linspace(1.0, 0.0, n)

    rms = float(np.sqrt((mix ** 2).mean()))
    gain = 10 ** ((TARGET_RMS_DB - db(rms)) / 20.0)
    peak_gain = 10 ** ((MAX_PEAK_DB - db(float(np.abs(mix).max()))) / 20.0)
    mix *= min(gain, peak_gain)

    out = np.clip(mix, -1.0, 1.0)
    sf.write(str(OUT), out.astype(np.float32), TARGET_SR,
             subtype="PCM_16", format="WAV")
    print(f"-> {OUT.name}: {len(out) / TARGET_SR:.2f}s {TARGET_SR}Hz mono "
          f"rms={db(float(np.sqrt((out ** 2).mean()))):.1f}dB "
          f"peak={db(float(np.abs(out).max())):.1f}dB")


if __name__ == "__main__":
    main()
