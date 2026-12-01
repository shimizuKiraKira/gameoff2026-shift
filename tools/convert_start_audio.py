"""把「八音盒关」的正式开场素材转成 Godot 用的 16bit PCM WAV（零第三方依赖）。

源：assets/audio/start/{openMusicBox,C,E,G,A}.wav
    48kHz / 立体声 / 32bit IEEE float（wFormatTag = 3），响度很轻：
    峰值 -25 ~ -30 dBFS、RMS -46 ~ -50 dBFS，而且后面拖着 4~6 秒的近静音。
产物：assets/audio/start/godot/ 下同名的 16bit PCM WAV。

为什么要有这一层：
  1. 项目里其余音效都是 16bit PCM，峰值约 -2 ~ -9 dBFS、RMS 约 -17 ~ -23 dBFS。
     源文件比它们轻 20 dB 以上，照原样播几乎听不见。这里把响度对齐到同一基准，
     运行时 AudioDirector 就能用和其他音效一样的 dB，**不需要额外把音量推大**。
  2. 源文件末尾那几秒是 -80 dBFS 以下的残响。裁掉它，五次点击才不会让
     六条音效声道全被无声的长尾占着，也不会把尾音拖进下一关。
  3. 原始 float WAV 保留不动 —— 以后换正式素材，覆盖 start/ 里的源文件，重跑本脚本即可。

用法：python3 tools/convert_start_audio.py
"""

import math
import struct
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC_DIR = ROOT / "assets" / "audio" / "start"
OUT_DIR = SRC_DIR / "godot"

FILES = ("openMusicBox.wav", "C.wav", "E.wav", "G.wav", "A.wav")

# 对齐目标：与 sfx_note_1..5 / sfx_lid 同一量级
TARGET_RMS_DB = -20.0
MAX_PEAK_DB = -3.0
# 裁尾：窗口峰值低于这个电平就认为声音已经结束
SILENCE_DB = -60.0
WINDOW_SEC = 0.1
TAIL_SEC = 0.25       # 有效声音之后再留这么久的自然衰减
FADE_SEC = 0.18       # 末端淡出，防止截断处「咔」一声


def read_wav(path: Path):
    """返回 (channels, rate, list[float])，支持 32bit float 与 8/16/24/32bit PCM。"""
    raw = path.read_bytes()
    if raw[:4] != b"RIFF" or raw[8:12] != b"WAVE":
        raise ValueError(f"不是 WAV：{path.name}")

    fmt = None
    data = None
    pos = 12
    while pos + 8 <= len(raw):
        cid = raw[pos:pos + 4]
        size = struct.unpack_from("<I", raw, pos + 4)[0]
        body = raw[pos + 8:pos + 8 + size]
        pos += 8 + size + (size % 2)
        if cid == b"fmt ":
            fmt = struct.unpack_from("<HHIIHH", body, 0)
        elif cid == b"data":
            data = body
    if fmt is None or data is None:
        raise ValueError(f"WAV 缺 fmt/data chunk：{path.name}")

    tag, channels, rate, _byte_rate, _align, bits = fmt
    if channels not in (1, 2):
        raise ValueError(f"只支持单/双声道：{path.name}")

    if tag == 3 and bits == 32:                     # IEEE float
        values = list(struct.unpack("<" + "f" * (len(data) // 4), data))
    elif tag == 1 and bits == 16:
        values = [v / 32768.0 for v in struct.unpack("<" + "h" * (len(data) // 2), data)]
    elif tag == 1 and bits == 8:
        values = [(v - 128) / 128.0 for v in data]
    elif tag == 1 and bits == 24:
        values = []
        for i in range(0, len(data) - 2, 3):
            v = int.from_bytes(data[i:i + 3], "little", signed=True)
            values.append(v / 8388608.0)
    elif tag == 1 and bits == 32:
        values = [v / 2147483648.0 for v in
                  struct.unpack("<" + "i" * (len(data) // 4), data)]
    else:
        raise ValueError(f"不支持的 WAV 格式 tag={tag} bits={bits}：{path.name}")

    return channels, rate, values


def trim_tail(values, channels, rate):
    """裁掉末尾的近静音，只保留最后一点自然衰减。返回新的样本表（交错）。"""
    window = max(1, int(rate * channels * WINDOW_SEC))
    threshold = 10 ** (SILENCE_DB / 20.0)
    last = 0
    for start in range(0, len(values), window):
        chunk = values[start:start + window]
        if chunk and max(abs(v) for v in chunk) > threshold:
            last = min(len(values), start + window)

    keep = min(len(values), last + int(rate * channels * TAIL_SEC))
    out = values[:keep]

    # 末端淡出
    fade = min(int(rate * channels * FADE_SEC), len(out))
    if fade > 0:
        for i in range(fade):
            out[len(out) - fade + i] *= (fade - i) / float(fade)
    return out


def db(x):
    return 20.0 * math.log10(x) if x > 0 else -999.0


def convert(name: str) -> None:
    channels, rate, values = read_wav(SRC_DIR / name)
    src_peak = max(abs(v) for v in values)
    src_rms = math.sqrt(sum(v * v for v in values) / len(values))
    src_len = len(values) / (channels * rate)

    values = trim_tail(values, channels, rate)

    # 先按 RMS 对齐，再用峰值上限兜住起振那一下（避免削波）
    rms = math.sqrt(sum(v * v for v in values) / len(values))
    peak = max(abs(v) for v in values)
    gain = (10 ** (TARGET_RMS_DB / 20.0)) / rms if rms > 0 else 1.0
    ceiling = 10 ** (MAX_PEAK_DB / 20.0)
    gain = min(gain, ceiling / peak if peak > 0 else gain)

    pcm = struct.pack("<" + "h" * len(values),
                      *[max(-32768, min(32767, int(v * gain * 32767))) for v in values])

    dst = OUT_DIR / name
    with wave.open(str(dst), "wb") as w:
        w.setnchannels(channels)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(pcm)

    print(f"{name:20s} {src_len:5.2f}s -> {len(values) / (channels * rate):5.2f}s  "
          f"src peak {db(src_peak):5.1f} / rms {db(src_rms):5.1f} dBFS  "
          f"gain {db(gain):+5.1f} dB  out peak {db(peak * gain):5.1f} / "
          f"rms {db(rms * gain):5.1f} dBFS")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for name in FILES:
        convert(name)
    print(f"-> {OUT_DIR.relative_to(ROOT)}/  （原始 float WAV 未改动）")


if __name__ == "__main__":
    main()
