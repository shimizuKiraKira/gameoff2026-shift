"""把网上取的两记「监护仪操作反馈」音效转成项目通用的 16bit PCM 单声道 WAV。

产物：
  assets/audio/sfx_ng_error.wav    点错旋钮时的拒绝音
  assets/audio/sfx_ng_confirm.wav  第三次点对、监护仪亮起来时的确认音

源（都放在 assets/audio/source/ 下，许可均为 CC0 1.0，可商用、无需署名）：

  1. ng_error_beep_cc0.mp3
     Freesound #859155「UI Interaction Error Beep - Ghost Metro Ticket」
     作者 TommasoMotteran   https://freesound.org/s/859155/
     44.1kHz / 立体声 / 1.00 秒。**出声只有前 0.22 秒**：两记短促方波哔
     （0.00~0.08 与 0.10~0.20），后面 0.78 秒是纯静音。
     选它的理由：闸机/扫码枪那种「拒绝通过」的机器腔，不是卡通 buzz；
     两下短哔正好对上「点了没反应、再点还是不行」的节奏。

  2. ng_confirm_beep_cc0.mp3
     Freesound #581603「Beep confirmation OK」
     作者 SamsterBirdies   https://freesound.org/s/581603/
     44.1kHz / 单声道 / 0.20 秒，已经是干净的单音，无底噪无混响。
     选它的理由：0.2 秒一记中高频确认哔，短到不会拖住第三轮那串台词框。

为什么要有这一层（照 tools/convert_card_sfx.py 的老规矩）：
  1. 源是 MP3 立体声，项目音效全是 44.1k 单声道 16bit PCM；
     混在 SFX 总线里格式不统一，电平与相位都对不齐。
  2. 错误音尾巴有 0.78 秒静音，必须裁掉 —— 不然这一记会白占声道近一秒，
     挡住下一拍「孩子挺住」的黑框音。
  3. RMS 与峰值统一对齐到二周目那批音效的基准，播放时只调 dB 不做补偿。

用法：
  python3 tools/convert_monitor_sfx.py
"""

from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import butter, resample_poly, sosfilt

ROOT = Path(__file__).resolve().parents[1]
SRC_DIR = ROOT / "assets" / "audio" / "source"
OUT_DIR = ROOT / "assets" / "audio"

TARGET_SR = 44100
# 与 sfx_ng_snap / sfx_ng_pick / sfx_ng_card 同一量级
TARGET_RMS_DB = -23.0
MAX_PEAK_DB = -4.0

# 裁尾：10ms 窗的峰值低于这个电平就当成声音结束
SILENCE_DB = -52.0
WIN_SEC = 0.01
FADE_SEC = 0.035
FILTER_ORDER = 4

## id -> (源文件, 产物, 尾巴秒数, 最长秒数, 低通 Hz, 高通 Hz)
## 错误音是「两下短哔」，不能套 card 脚本那套「找第一个掉到峰值 1/10」的裁剪
## （那样只会留下第一声），所以一律按「最后一个有声窗 + tail」截。
JOBS = {
    "ng_error": ("ng_error_beep_cc0.mp3", "sfx_ng_error.wav",
                 0.12, 0.45, 9000.0, 250.0),
    "ng_confirm": ("ng_confirm_beep_cc0.mp3", "sfx_ng_confirm.wav",
                   0.05, 0.30, 10000.0, 300.0),
}


def db(x: float) -> float:
    return 20.0 * np.log10(max(float(x), 1e-9))


def convert(src: Path, out_path: Path, tail: float, max_len: float,
            lp_hz: float, hp_hz: float) -> None:
    data, sr = sf.read(str(src), always_2d=True)
    mono = data.mean(axis=1).astype(np.float64)

    if sr != TARGET_SR:
        g = np.gcd(int(sr), TARGET_SR)
        mono = resample_poly(mono, TARGET_SR // g, int(sr) // g)

    win = max(int(TARGET_SR * WIN_SEC), 1)
    env = np.array([np.abs(mono[i:i + win]).max()
                    for i in range(0, max(1, len(mono) - win), win)])
    env_db = 20 * np.log10(np.maximum(env, 1e-9))
    loud = np.where(env_db > SILENCE_DB)[0]
    start = loud[0] * win if len(loud) else 0
    end = (loud[-1] + 1) * win if len(loud) else len(mono)

    body = mono[start:]
    keep = (end - start) + int(TARGET_SR * tail)
    mono = body[:min(keep, int(TARGET_SR * max_len))]

    sos_hp = butter(FILTER_ORDER, hp_hz, btype="highpass", fs=TARGET_SR, output="sos")
    sos_lp = butter(FILTER_ORDER, lp_hz, btype="lowpass", fs=TARGET_SR, output="sos")
    mono = sosfilt(sos_lp, sosfilt(sos_hp, mono))

    n = min(int(TARGET_SR * FADE_SEC), len(mono))
    if n > 1:
        mono[-n:] *= np.linspace(1.0, 0.0, n) ** 1.5

    rms = float(np.sqrt((mono ** 2).mean()))
    gain = 10 ** ((TARGET_RMS_DB - db(rms)) / 20.0)
    peak_gain = 10 ** ((MAX_PEAK_DB - db(float(np.abs(mono).max()))) / 20.0)
    mono *= min(gain, peak_gain)

    out = np.clip(mono, -1.0, 1.0)
    sf.write(str(out_path), out.astype(np.float32), TARGET_SR,
             subtype="PCM_16", format="WAV")

    print(f"{src.name}: {len(data) / sr:.2f}s {sr}Hz {data.shape[1]}ch")
    print(f"  -> {out_path.name}: {len(out) / TARGET_SR:.2f}s {TARGET_SR}Hz mono "
          f"rms={db(float(np.sqrt((out ** 2).mean()))):.1f}dB "
          f"peak={db(float(np.abs(out).max())):.1f}dB")


def main() -> None:
    for name, (src_name, out_name, tail, max_len, lp, hp) in JOBS.items():
        src = SRC_DIR / src_name
        if not src.exists():
            print(f"[{name}] 缺源文件：{src}")
            continue
        convert(src, OUT_DIR / out_name, tail, max_len, lp, hp)


if __name__ == "__main__":
    main()
