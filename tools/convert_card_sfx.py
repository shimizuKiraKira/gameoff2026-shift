"""把网上取的「刷卡提示音」转成项目通用的 16bit PCM 单声道 WAV。

源：assets/audio/source/ng_card_beep_cc0.mp3
    44.1kHz / 立体声 / MP3，1.22 秒：一记 2669Hz 的短促「嘀」（可听部分 0.08 秒），
    后面拖着约 0.5 秒的自然衰减 + 1.1 秒近静音。
    出处：Freesound #144418「Store Scanner Beep」（作者 62484）
          https://freesound.org/s/144418/
          许可 CC0 1.0（公有领域，可商用、无需署名）。
          选它的理由：单音、无底噪、无混响尾巴，音高正好是 POS / 扫码枪那一档
          （2.6k 左右的压电蜂鸣），0.08 秒起音够快，接在卡片推进槽里的「嗒」之后
          不会拖住台词。

产物：assets/audio/sfx_ng_card.wav
    44100Hz / 单声道 / 16bit PCM，与 sfx_ng_snap、sfx_ng_pick 同一规格；
    RMS 对齐到 -23 dBFS、峰值不超过 -4 dBFS（照抄项目里二周目那批音效的基准）。

为什么要有这一层：
  1. 源是立体声 MP3，项目音效全是 44.1k 单声道 16bit PCM；混在 SFX 总线里，
     格式不统一会让电平与相位都对不齐。
  2. 源文件尾巴有 1.1 秒近静音，必须裁掉 —— 不然这一记「嘀」会占着声道 1.2 秒，
     后面护士那句台词的气口会被吃掉。
  3. 加一道 4kHz 低通：这一声是从收费窗口的玻璃后面传出来的，不该有高频毛刺；
     同时把 2.7k 主音留全，听感仍是「机器确认」而不是「游戏 UI」。
  4. 源文件保留在 source/ 下不动，以后换素材覆盖它、重跑本脚本即可。

用法：
  python3 tools/convert_card_sfx.py                 # 默认：ng_card_beep_cc0.mp3 → sfx_ng_card.wav
  python3 tools/convert_card_sfx.py <src> <out>     # 换成备用素材（例如 520Hz 那版）
"""

import sys
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import butter, resample_poly, sosfilt

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "assets" / "audio" / "source" / "ng_card_beep_cc0.mp3"
OUT = ROOT / "assets" / "audio" / "sfx_ng_card.wav"

TARGET_SR = 44100
# 与 sfx_ng_snap / sfx_ng_pick 同一量级
TARGET_RMS_DB = -23.0
MAX_PEAK_DB = -4.0

# 裁尾：0.01 秒窗的峰值低于这个电平就当成声音结束
SILENCE_DB = -52.0
WIN_SEC = 0.01
# 主音之后留多少自然衰减（截太干会变成「哔」一下的 UI 音）
TAIL_SEC = 0.26
MAX_LEN_SEC = 0.55
FADE_SEC = 0.06

# 玻璃后面的听感：4kHz 以上一刀切，200Hz 以下不要低频体感
LP_HZ = 4000.0
HP_HZ = 200.0
FILTER_ORDER = 4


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

    # 起点：第一个越过 -52dB 的窗，去掉头部静音
    win = max(int(TARGET_SR * WIN_SEC), 1)
    env = np.array([np.abs(mono[i:i + win]).max()
                    for i in range(0, max(1, len(mono) - win), win)])
    env_db = 20 * np.log10(np.maximum(env, 1e-9))
    loud = np.where(env_db > SILENCE_DB)[0]
    start = loud[0] * win if len(loud) else 0
    end = (loud[-1] + 1) * win if len(loud) else len(mono)

    # 主音段：从起点起，找到第一个「掉到峰值 1/10 以下」的位置当主音结束
    body = mono[start:end]
    if len(body):
        sub_w = max(int(TARGET_SR * WIN_SEC), 1)
        sub_env = np.array([np.abs(body[i:i + sub_w]).max()
                            for i in range(0, max(1, len(body) - sub_w), sub_w)])
        peak = sub_env.max()
        below = np.where(sub_env < peak * 0.1)[0]
        # 前 30ms 内一定在主音里，从它之后开始找
        start_idx = int(0.03 / WIN_SEC)
        cand = [i for i in below if i > start_idx]
        body_end = (cand[0] * sub_w) if cand else len(body)
        body = body[:body_end]

    mono = mono[start:start + len(body) + int(TARGET_SR * TAIL_SEC)]
    mono = mono[:int(TARGET_SR * MAX_LEN_SEC)]

    # 滤波：先高通去低频，再低通去毛刺（二阶级联 = 4 阶）
    sos_hp = butter(FILTER_ORDER, HP_HZ, btype="highpass", fs=TARGET_SR, output="sos")
    sos_lp = butter(FILTER_ORDER, LP_HZ, btype="lowpass", fs=TARGET_SR, output="sos")
    mono = sosfilt(sos_lp, sosfilt(sos_hp, mono))

    # 末端淡出，防止截断处「咔」一声
    n = min(int(TARGET_SR * FADE_SEC), len(mono))
    if n > 1:
        mono[-n:] *= np.linspace(1.0, 0.0, n) ** 1.5

    # 电平：先对齐 RMS，再受峰值上限约束（压不住峰值就整体回退）
    rms = float(np.sqrt((mono ** 2).mean()))
    gain = 10 ** ((TARGET_RMS_DB - db(rms)) / 20.0)
    peak_gain = 10 ** ((MAX_PEAK_DB - db(float(np.abs(mono).max()))) / 20.0)
    gain = min(gain, peak_gain)
    mono *= gain

    out = np.clip(mono, -1.0, 1.0)
    sf.write(str(out_path), out.astype(np.float32), TARGET_SR,
             subtype="PCM_16", format="WAV")

    print(f"{Path(src).name}: {len(data) / sr:.2f}s {sr}Hz {data.shape[1]}ch")
    print(f"  -> {Path(out_path).name}: {len(out) / TARGET_SR:.2f}s "
          f"{TARGET_SR}Hz mono")
    print(f"  rms={db(float(np.sqrt((out ** 2).mean()))):.1f}dB "
          f"peak={db(float(np.abs(out).max())):.1f}dB")


if __name__ == "__main__":
    main()
