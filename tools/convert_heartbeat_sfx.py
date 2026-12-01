"""把网上取的 CC0 心跳音效做成「判死那一刻」用的一段渐弱心跳。

源：assets/audio/source/ng_heartbeat_cc0.wav
    OpenGameArt「Heartbeat sounds」(bart) 里的 heartbeat_slow_0.wav
    https://opengameart.org/content/heartbeat-sounds
    许可 CC0 1.0（公有领域，可商用、无需署名）。
    44.1kHz / 立体声 / 32bit IEEE float，1.8 秒：两下一组（thump-thump）× 2 组，
    约 67 BPM。选 slow 而不是 fast / reverb 版：抢救失败是「慢下去、弱下去」，
    fast 太挣扎，reverb 的空旷尾音更像恐怖片，干净版才像 ICU 里贴着听诊器听。

产物：assets/audio/sfx_ng_heartbeat.wav
    44100Hz / 单声道 / 16bit PCM，与 sfx_ng_lid / sfx_ng_cart 同一规格。
    电平按「单记心跳归一化」而不是整段 RMS 对齐（2026-12-01 教训：心跳是断续
    声音，间隙全静音，整段 RMS 对齐到 -23 会把心跳本身压到 -18dB 上下，再乘
    播放音量彻底被曲尾音乐盖住，用户听不见）。改为：每组心跳峰值归一化到
    BEAT_NORM_PEAK_DB，再叠分组渐弱 ——
      起始  0.00 / 0.95 / 2.05 / 3.35 / 4.85 s   —— 间隔越来越长
      电平  0 / -3 / -6.5 / -10.5 / -15 dB        —— 一记比一记轻
    第一记峰值 ≈ -1 dBFS（贴脸的一记），最后一记 ≈ -16 dBFS（将没没的那种）。
    总长约 5.6 秒，正好盖住判死后到黑屏的那段曲尾：心跳自己停掉，画面还
    在一路糊上去，比循环到黑屏更像是人没了。

    运行时 AudioDirector.play_sfx(&"ng_heartbeat") 一次即可；黑屏压住时
    AudioDirector.stop_sfx(&"ng_heartbeat") 兜底，免得重来那一轮还带心跳。

原始素材保留在 source/ 下不动，以后换素材覆盖它、重跑本脚本即可。

用法：python3 tools/convert_heartbeat_sfx.py
"""

from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import resample_poly

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "assets" / "audio" / "source" / "ng_heartbeat_cc0.wav"
OUT = ROOT / "assets" / "audio" / "sfx_ng_heartbeat.wav"

TARGET_SR = 44100
# 单记心跳的归一化峰值：按「这一记要听得见」定，不做整段 RMS 对齐
# （断续声音的整段 RMS 被间隙稀释，对齐它等于把心跳本身压没）
BEAT_NORM_PEAK_DB = -1.0
MAX_PEAK_DB = -0.5

# 一组心跳：源里第 1 声在 0.017s、第 2 声在 0.317s，取到 0.70s 收干净尾巴
BEAT_SEC = 0.70
FADE_IN_SEC = 0.005
BEAT_FADE_OUT_SEC = 0.09
TAIL_SEC = 0.25

# 越跳越慢、越跳越轻：最后一次几乎听不见，然后就没了
STARTS = [0.00, 0.95, 2.05, 3.35, 4.85]
GAINS_DB = [0.0, -3.0, -6.5, -10.5, -15.0]


def db(x: float) -> float:
    return 20.0 * np.log10(max(x, 1e-9))


def main() -> None:
    data, sr = sf.read(str(SRC), always_2d=True)
    mono = data.mean(axis=1).astype(np.float64)
    if sr != TARGET_SR:
        g = np.gcd(int(sr), TARGET_SR)
        mono = resample_poly(mono, TARGET_SR // g, int(sr) // g)

    n_beat = int(TARGET_SR * BEAT_SEC)
    beat = mono[:n_beat].copy()
    # 每组自带淡入淡出：拼起来时衔接处不会「咔」一声
    fi = int(TARGET_SR * FADE_IN_SEC)
    fo = int(TARGET_SR * BEAT_FADE_OUT_SEC)
    beat[:fi] *= np.linspace(0.0, 1.0, fi) ** 1.5
    beat[-fo:] *= np.linspace(1.0, 0.0, fo) ** 1.5

    # 单记心跳先归一化到 BEAT_NORM_PEAK_DB：这一记必须「砸」得出来
    bpeak = db(float(np.abs(beat).max()))
    beat *= 10 ** ((BEAT_NORM_PEAK_DB - bpeak) / 20.0)

    total = int(TARGET_SR * (STARTS[-1] + BEAT_SEC + TAIL_SEC))
    out = np.zeros(total, dtype=np.float64)
    for t, g in zip(STARTS, GAINS_DB):
        i = int(TARGET_SR * t)
        out[i:i + n_beat] += beat * (10 ** (g / 20.0))

    # 整段末尾再淡出一次，接黑屏不出断层
    n_tail = int(TARGET_SR * TAIL_SEC)
    out[-n_tail:] *= np.linspace(1.0, 0.0, n_tail) ** 1.5

    # 只受峰值上限约束（不再做整段 RMS 对齐，原因见文件头注释）
    peak_gain = 10 ** ((MAX_PEAK_DB - db(float(np.abs(out).max()))) / 20.0)
    out *= peak_gain

    clipped = np.clip(out, -1.0, 1.0)
    sf.write(str(OUT), clipped.astype(np.float32), TARGET_SR,
             subtype="PCM_16", format="WAV")

    print(f"{SRC.name}: {len(data) / sr:.2f}s {sr}Hz {data.shape[1]}ch")
    print(f"  -> {OUT.relative_to(ROOT)}: {len(clipped) / TARGET_SR:.2f}s "
          f"{TARGET_SR}Hz mono  {len(STARTS)} 组心跳")
    print(f"  rms={db(float(np.sqrt((clipped ** 2).mean()))):.1f}dB "
          f"peak={db(float(np.abs(clipped).max())):.1f}dB")


if __name__ == "__main__":
    main()
