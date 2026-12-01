"""把外部 OST 的 32bit float WAV 转成项目用的 16bit PCM，并做响度对齐（零第三方依赖）。

源：项目外的素材目录，例如 `.../音乐SFX/ost/stiilCalm.wav`
    48kHz / 立体声 / 32bit IEEE float（wFormatTag = 3）。这些曲子导出时电平很低：
    stiilCalm 实测峰值 -27.6 dBFS、RMS -44.8 dBFS，比项目里正在用的
    bgm_sweettime.wav（RMS -17.4 dBFS）轻了 27 dB 还多。照原样播几乎听不见。
产物：assets/audio/bgm_<名字>.wav —— 16bit PCM，采样率 / 声道 / 长度都不动。

对齐基准就是 `bgm_sweettime.wav`：两首曲子在素材层 RMS 一致之后，
运行时只要给同一个 dB（菜单 -15 / 关卡 -14~-16），听感响度就自然接近，
不必在 Godot 里给某一条音轨单独开增益。原始 float WAV 保留在素材目录不动。

用法：
    python3 tools/convert_ost_audio.py "<素材目录>/stiilCalm.wav"
    python3 tools/convert_ost_audio.py "<素材目录>/Wane.wav" bgm_wane.wav

    # 同一首曲子的另一个演奏版本：对齐到已在用的那一版，而不是全局基准
    python3 tools/convert_ost_audio.py "…/stiilCalm(piano).wav" bgm_stiilcalm_piano.wav \\
            --ref assets/audio/bgm_stiilcalm.wav --limit

峰值上限只用来兜底：如果某首曲子的峰均比太极端，按 RMS 推上去会贴顶，
就少给一点增益（宁可轻半 dB，也不削波）。

`--ref` 把目标 RMS 换成「参考文件实测的 RMS」—— 同一首曲子的钢琴版 / 八音盒版
要在游戏里同一个 dB 下等响，两边就不能各自贴不同的基准（八音盒那版已经被
峰值顶住停在 -17.65，钢琴版再按 -17.4 推也到不了，只会越差越远）。
`--limit` 则反过来：不降增益，改用 soft_limit() 把越过 0 dBFS 的那几十个采样
圆一下。只有峰均比大的独奏乐器需要它 —— 整体降 1 dB 是全程都能听见的，
圆掉 0.0018% 的采样则听不出来。
"""

import math
import struct
import sys
import wave
from pathlib import Path

from convert_start_audio import read_wav, db

ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "assets" / "audio"

# bgm_sweettime.wav 实测：RMS -17.37 / peak -2.19 dBFS
TARGET_RMS_DB = -17.4
MAX_PEAK_DB = -0.5
CHUNK = 65536

## 软限幅的拐点：-1.94 dBFS 以下原样通过，以上用一条有理饱和度渐进逼近 0 dBFS。
## 取得这么高，是因为它只该碰「推满电平之后仍然冒尖」的那几十个采样点，
## 不该给整首曲子加一层染色。
KNEE = 0.8


def soft_limit(v: float, knee: float = KNEE) -> float:
    """把 knee 以上的样本压进 0 dBFS（连续、单调、永不触顶）。

    同比硬削波的区别：硬削在满刻度上切出一个平台，那里会生出高频谐波，
    安静段落里能听见「嚓」的一下；这条曲线在拐点处斜率为 1，越往上越平，
    只在峰尖上多弯一点，听感是「圆」而不是「破」。
    """
    a = v if v >= 0.0 else -v
    if a <= knee:
        return v
    t = (a - knee) / (1.0 - knee)
    y = knee + (1.0 - knee) * (t / (1.0 + t))
    return y if v >= 0.0 else -y


def convert(src: Path, dst: Path, target_db: float = TARGET_RMS_DB,
        limit: bool = False) -> None:
    channels, rate, values = read_wav(src)
    src_peak = max(abs(v) for v in values)
    src_rms = math.sqrt(sum(v * v for v in values) / len(values))
    src_len = len(values) / (channels * rate)

    rms = src_rms
    gain = (10 ** (target_db / 20.0)) / rms if rms > 0 else 1.0
    ceiling = 10 ** (MAX_PEAK_DB / 20.0)
    if not limit:
        gain = min(gain, ceiling / src_peak if src_peak > 0 else gain)

    out_peak = 0.0
    with wave.open(str(dst), "wb") as w:
        w.setnchannels(channels)
        w.setsampwidth(2)
        w.setframerate(rate)
        for start in range(0, len(values), CHUNK):
            chunk = values[start:start + CHUNK]
            frames = []
            for v in chunk:
                s = soft_limit(v * gain) if limit else v * gain
                if abs(s) > out_peak:
                    out_peak = abs(s)
                # 32767 而不是 32768：正负都被同一只天花板夹住，满刻度才不越界
                frames.append(max(-32768, min(32767, int(s * 32767))))
            w.writeframesraw(struct.pack("<" + "h" * len(frames), *frames))

    note = f"  (soft-limit from {db(src_peak * gain):+.1f})" if limit else ""
    print(f"{src.name:22s} {src_len:6.2f}s  "
          f"src peak {db(src_peak):6.1f} / rms {db(src_rms):6.1f} dBFS  "
          f"gain {db(gain):+5.1f} dB  ->  "
          f"out peak {db(out_peak):5.1f} / rms {db(rms * gain):5.1f} dBFS{note}")
    print(f"-> {dst.relative_to(ROOT)}")


def main() -> None:
    argv = sys.argv[1:]
    if not argv:
        print(__doc__)
        sys.exit(2)
    limit = "--limit" in argv
    if limit:
        argv.remove("--limit")
    target_db = TARGET_RMS_DB
    if "--ref" in argv:
        i = argv.index("--ref")
        if i + 1 >= len(argv):
            sys.exit("--ref 后面要跟一个参考 WAV")
        ref = Path(argv[i + 1])
        del argv[i:i + 2]
        if not ref.is_file():
            sys.exit(f"找不到参考 WAV：{ref}")
        # 参考文件已经是项目里的成品（16bit / 已对齐过电平），直接量它的 RMS
        ch, _, vals = read_wav(ref)
        ref_rms = math.sqrt(sum(v * v for v in vals) / len(vals))
        target_db = db(ref_rms)
        print(f"参考 {ref.name}：RMS {target_db:.2f} dBFS → 本文件对齐到同一档")
    if not argv:
        print(__doc__)
        sys.exit(2)
    src = Path(argv[0])
    if not src.is_file():
        sys.exit(f"找不到源 WAV：{src}")
    name = argv[1] if len(argv) > 1 else "bgm_" + src.stem.lower() + ".wav"
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    convert(src, OUT_DIR / name, target_db, limit)


if __name__ == "__main__":
    main()
