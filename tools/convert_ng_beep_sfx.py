"""把二周目现实层的监护「滴」从 CC0 实录音里取一拍，做成项目通用的音效。

产物：
  assets/audio/sfx_ng_beep.wav    二周目监护 / 仪器提示音（6 处调用的同一条）

源（放在 assets/audio/source/ 下，许可 CC0 1.0，可商用、无需署名）：
  ng_beep_monitor_cc0.mp3
  Freesound #148897「Heart Monitor Beep」
  作者 samfk360   https://freesound.org/s/148897/
  维基共享资源同文件（Freesound 下载要登录，这里取的是 Commons 的同一份原件）：
  https://commons.wikimedia.org/wiki/File:Heart_Monitor_Beep--freesound.org.mp3
  44.1kHz / 立体声 / 320kbps / 27.9 秒。开头 16 记稳定的「滴」，
  每记 0.19 秒、间隔 1.07 秒，基频 882Hz；之后逐渐加速、最后拉平。
  选它的理由：
    1. 这是真实 ICU 监护仪的单音，不是合成器哔哔；
    2. 882Hz 比一周目 sfx_beep 的 1050Hz 低约三个半音，天然「更闷」；
    3. 单记 0.19 秒，比一周目的 0.11 秒长，衰减完整，天然「更慢」；
    4. 每记之间是数字静音，裁一拍不会带进底噪或前一声的尾巴。

为什么还要过这一层：
  1. 源是立体声 MP3，项目音效全是 44.1k 单声道 16bit PCM；
  2. 2.6kHz 那一点三次谐波带「电子味」，低通到 2.8kHz 压掉，
     留下 882Hz 的圆头，才像隔着一段距离听见的仪器；
  3. 加三记很轻的早期反射（4.5 / 8.5 / 13ms），给一个病房大小的空间感，
     不做长混响 —— 这条要在办公室关底每 1.15 秒重复一次，尾巴不能糊；
  4. 纯音按二周目统一 RMS -23dB 归一后，在 -27dB 的办公室循环里只剩
     -50dBFS，等于没有。这里按 RMS -18dB 归一：默认 -21dB 时约 -39dBFS，
     和 ng_tick 同一档；办公室 -27dB 时约 -45dBFS，仍是听得见的底噪。
     峰值离 -3dBFS 的上限还很远，纯音不需要那点余量。

用法：
  python tools/convert_ng_beep_sfx.py
  python tools/convert_ng_beep_sfx.py <src> <out>     # 换素材时覆盖源文件重跑
"""

import sys
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import butter, resample_poly, sosfilt

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "assets" / "audio" / "source" / "ng_beep_monitor_cc0.mp3"
OUT = ROOT / "assets" / "audio" / "sfx_ng_beep.wav"

TARGET_SR = 44100

# 取第二记「滴」：1.450s 起，0.210 秒。第一记贴文件头，避开 MP3 起始的编码延迟。
EXTRACT_START = 1.450
EXTRACT_LEN = 0.210

# 882Hz 的基频全留，2.6kHz 的泛音压掉 —— 闷，但不至于听不出是「滴」。
HP_HZ = 120.0
LP_HZ = 2800.0
FILTER_ORDER = 4

# 三记早期反射：(延迟秒, 相对干声 dB)。只给空间感，不拖尾。
TAPS = ((0.0045, -14.0), (0.0085, -18.0), (0.0130, -23.0))

# 末端淡出，防止截断处「咔」一声
FADE_SEC = 0.030

# 见文件头第 4 条：纯音不套 -23，否则办公室那一遍听不见
TARGET_RMS_DB = -18.0
MAX_PEAK_DB = -4.0


def db(x: float) -> float:
    return 20.0 * np.log10(max(float(x), 1e-9))


def main() -> None:
    src = Path(sys.argv[1]) if len(sys.argv) > 1 else SRC
    out_path = Path(sys.argv[2]) if len(sys.argv) > 2 else OUT

    data, sr = sf.read(str(src), always_2d=True)
    mono = data.mean(axis=1).astype(np.float64)

    if sr != TARGET_SR:
        g = np.gcd(int(sr), TARGET_SR)
        mono = resample_poly(mono, TARGET_SR // g, int(sr) // g)

    start = int(EXTRACT_START * TARGET_SR)
    body = mono[start:start + int(EXTRACT_LEN * TARGET_SR)].copy()

    sos_hp = butter(FILTER_ORDER, HP_HZ, btype="highpass", fs=TARGET_SR, output="sos")
    sos_lp = butter(FILTER_ORDER, LP_HZ, btype="lowpass", fs=TARGET_SR, output="sos")
    body = sosfilt(sos_lp, sosfilt(sos_hp, body))

    # 早期反射：干声 + 三记延迟，长度只多 13ms
    tail = max(int(d * TARGET_SR) for d, _ in TAPS)
    mix = np.zeros(len(body) + tail)
    mix[:len(body)] += body
    for delay, gain_db in TAPS:
        n = int(delay * TARGET_SR)
        end = min(len(mix), n + len(body))
        mix[n:end] += body[:end - n] * (10.0 ** (gain_db / 20.0))

    # 末端淡出：截的是自然衰减的最后一段，不能留下台阶
    n = min(int(TARGET_SR * FADE_SEC), len(mix))
    if n > 1:
        mix[-n:] *= np.linspace(1.0, 0.0, n) ** 1.5

    # 电平：先对齐 RMS，再受峰值上限约束
    rms = float(np.sqrt((mix ** 2).mean()))
    gain = 10.0 ** ((TARGET_RMS_DB - db(rms)) / 20.0)
    peak_gain = 10.0 ** ((MAX_PEAK_DB - db(float(np.abs(mix).max()))) / 20.0)
    mix *= min(gain, peak_gain)

    out = np.clip(mix, -1.0, 1.0)
    sf.write(str(out_path), out.astype(np.float32), TARGET_SR,
             subtype="PCM_16", format="WAV")

    print(f"{Path(src).name}: {len(data) / sr:.2f}s {sr}Hz {data.shape[1]}ch")
    print(f"  -> {out_path.name}: {len(out) / TARGET_SR:.3f}s {TARGET_SR}Hz mono")
    print(f"  rms={db(float(np.sqrt((out ** 2).mean()))):.1f}dB "
          f"peak={db(float(np.abs(out).max())):.1f}dB")


if __name__ == "__main__":
    main()
