"""把网上取的玻璃破碎音效转成项目通用的 16bit PCM 单声道 WAV。

源：assets/audio/source/ng_glass_cc0.ogg
    48kHz / 立体声 / OGG Vorbis，0.39 秒：一记脆裂 + 一把碎渣落下。
    出处：OpenGameArt「75 CC0 breaking / falling / hit sfx」(rubberduck)
          https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx
          文件 bfh1_glass_breaking_02.ogg —— 许可 CC0 1.0（可商用、无需署名）。
          选它的理由：起音 4.3ms 够脆，尾部自带一把碎玻璃，0.39 秒不会拖住弹窗。

产物：assets/audio/sfx_ng_glass.wav
    44100Hz / 单声道 / 16bit PCM，与 sfx_ng_lid、sfx_ng_cart 同一规格；
    RMS 对齐到 -23 dBFS、峰值不超过 -4 dBFS（照抄项目里二周目那批音效的基准）。

为什么要有这一层：
  1. 素材是 48k 立体声 OGG，项目里其余音效全是 44.1k 单声道 16bit PCM；
     混在一条 SFX 总线里，格式不统一会让电平与相位都对不齐。
  2. 源素材的尾巴带 0.1 秒近静音，裁掉——点击是即时的，不能占着声道等它自己结束。
  3. 源文件保留在 source/ 下不动，以后换素材覆盖它、重跑本脚本即可。

用法：python3 tools/convert_glass_sfx.py
"""

from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import resample_poly

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "assets" / "audio" / "source" / "ng_glass_cc0.ogg"
OUT = ROOT / "assets" / "audio" / "sfx_ng_glass.wav"

TARGET_SR = 44100
# 与 sfx_ng_lid / sfx_ng_cart 同一量级
TARGET_RMS_DB = -23.0
MAX_PEAK_DB = -4.0
# 裁尾：0.05 秒窗的峰值低于这个电平就当成声音结束
SILENCE_DB = -58.0
WIN_SEC = 0.05
TAIL_SEC = 0.12
FADE_SEC = 0.10


def db(x: float) -> float:
    return 20.0 * np.log10(max(x, 1e-9))


def main() -> None:
    data, sr = sf.read(str(SRC), always_2d=True)
    mono = data.mean(axis=1).astype(np.float64)

    if sr != TARGET_SR:
        g = np.gcd(int(sr), TARGET_SR)
        mono = resample_poly(mono, TARGET_SR // g, int(sr) // g)

    # 裁尾
    win = max(int(TARGET_SR * WIN_SEC), 1)
    env = np.array([np.abs(mono[i:i + win]).max()
                    for i in range(0, len(mono), win)])
    loud = np.where(20 * np.log10(np.maximum(env, 1e-9)) > SILENCE_DB)[0]
    end = (loud[-1] + 1) * win if len(loud) else len(mono)
    end = min(len(mono), end + int(TARGET_SR * TAIL_SEC))
    mono = mono[:end]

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
    sf.write(str(OUT), out.astype(np.float32), TARGET_SR,
             subtype="PCM_16", format="WAV")

    print(f"{SRC.name}: {len(data) / sr:.2f}s {sr}Hz {data.shape[1]}ch")
    print(f"  -> {OUT.relative_to(ROOT)}: {len(out) / TARGET_SR:.2f}s "
          f"{TARGET_SR}Hz mono")
    print(f"  rms={db(float(np.sqrt((out ** 2).mean()))):.1f}dB "
          f"peak={db(float(np.abs(out).max())):.1f}dB")


if __name__ == "__main__":
    main()
