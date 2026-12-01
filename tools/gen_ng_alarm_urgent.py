#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""二周目第三关 · 第三轮「急促版」抢救警报循环生成器（零第三方依赖）。

输入：assets/audio/警报.wav      三轮共用的原版循环（C01 / N31）
输出：assets/audio/alarm_rescue_urgent.wav   仅第三轮使用的急促版循环

做法（用户 2026-12-01）：**只压缩「嘀」与「嘀」之间的空隙**，
每一声「嘀」的波形逐样本原样搬过来 —— 音色、音高（约 2.74 kHz 窄带脉冲）、
左右声道的去相关噪声都和原版一致，听上去还是同一台监护仪，只是报警更密。
不改动三首 bgm_rescue_stage*.wav，也不碰任何音乐时序常量。

2026-12-01 二次修订（用户反馈「有点太频 / 有一刻干扰然后变大一下」）：
  1. 空隙压缩比 0.5 → 0.7，节奏放慢到原版的约 1.2 倍。
  2. 源素材第一声「嘀」头部带一个约 3ms 的**满幅起振冲击**（峰值 1.0，
     其余各声只有 ~0.71）。旧版又把末尾那声复制成第一声，于是循环点附近
     连着两记 1.0 满幅，比其余声高 3dB —— 就是听感上的「干扰 + 突然变大」。
     现在首尾两声都换成典型声（beeps[1]），电平与其余 13 声齐平，
     且不引入任何新样本值。原版 警报.wav 保持不动（第 1/2 轮照旧）。
  3. 空隙不再线性插值：时间压缩会把 -36dB 噪声底整体升频、把「嘀」的收尾
     余振拉出杂感。改为**保留两端、从中间裁掉**，任何样本值都不改。
  4. 开头引导空隙 + 末尾补齐空隙拼成恰好一个标准空隙，循环回绕处的
     「嘀」间隔与曲中完全一致，不再在接缝处「顿一下」。

    原版：  嘀 0.109s + 空 0.126s ≈ 0.235s 一记（约 4.26 记/秒，3.401s / 15 记）
    急促版：嘀 0.109s + 空 0.088s ≈ 0.197s 一记（约 5.08 记/秒，2.955s / 15 记）
    （实测 ×1.19；循环接缝间隔 0.199s，与曲中 0.197s 偏差 1.3%）

循环处理：首尾各 2.2ms 淡入/淡出，循环点落在噪声底（约 -36 dB），无爆音。

用法：
    python3 tools/gen_ng_alarm_urgent.py
"""

import os
import sys
import wave
from array import array
from collections import deque

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = os.path.join(ROOT, "assets", "audio", "警报.wav")
DST = os.path.join(ROOT, "assets", "audio", "alarm_rescue_urgent.wav")

## 空隙保留比例：0.7 = 静音间隔压掉三成 → 报警出现频率约 1.2 倍
## （0.5 那版用户反馈「太频」，0.7 是「仍明显更急、但不至于密到烦」的档位）
GAP_SHRINK = 0.7
## 判定「嘀」的包络阈值（原版正常峰值 ≈ 0.71，噪声底 ≈ 0.016）
ON_THRESHOLD = 0.10
## 包络滑动窗半径（采样点）：11.025kHz 下 16 点 ≈ 1.45ms，覆盖 2.7kHz 的完整周期
ENV_HALF_WIN = 16
## 首尾淡入淡出（采样点）：24 点 ≈ 2.2ms
EDGE_FADE = 24
## 短于此长度的「响」段视为毛刺，合并掉（采样点）
MIN_RUN = 40  # ≈ 3.6ms


# ---------------------------------------------------------------- 读写 WAV

def _read_wav(path):
    with wave.open(path, "rb") as w:
        ch = w.getnchannels()
        sw = w.getsampwidth()
        sr = w.getframerate()
        n = w.getnframes()
        raw = w.readframes(n)
    assert ch == 2 and sw == 2, "源素材应为 16bit 立体声，实际 ch=%d sw=%d" % (ch, sw)
    pcm = array("h")
    pcm.frombytes(raw)
    if sys.byteorder != "little":
        pcm.byteswap()
    left = [pcm[i] / 32768.0 for i in range(0, len(pcm), 2)]
    right = [pcm[i + 1] / 32768.0 for i in range(0, len(pcm), 2)]
    assert len(left) == len(right) == n
    return sr, left, right


def _write_wav(path, sr, left, right):
    pcm = array("h")
    for l, r in zip(left, right):
        # 读盘时按 /32768.0 反量化，写盘必须乘回 32768 才能逐样本精确还原，
        # 否则每一声「嘀」都会整体掉 1 LSB（虽然听不出，但不再是原波形）。
        pcm.append(int(max(-32768.0, min(32767.0, round(l * 32768.0)))))
        pcm.append(int(max(-32768.0, min(32767.0, round(r * 32768.0)))))
    if sys.byteorder != "little":
        pcm.byteswap()
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(pcm.tobytes())


# ---------------------------------------------------------------- 分段

def _sliding_max(a, half):
    """窗口 [i-half, i+half] 内的最大值，用单调队列 O(n)。"""
    dq = deque()
    out = [0.0] * len(a)
    j = 0
    n = len(a)
    for i in range(n):
        while j <= min(i + half, n - 1):
            while dq and a[dq[-1]] <= a[j]:
                dq.pop()
            dq.append(j)
            j += 1
        while dq and dq[0] < i - half:
            dq.popleft()
        out[i] = a[dq[0]]
    return out


def _runs(active):
    """[(is_on, start, end), ...]，end 为开区间。"""
    seg = []
    cur = active[0]
    start = 0
    for i in range(1, len(active)):
        if active[i] != cur:
            seg.append((cur, start, i))
            cur = active[i]
            start = i
    seg.append((cur, start, len(active)))
    return seg


def _split_beeps(left, right):
    """把源素材切成 [(on, l_slice, r_slice), ...] 的原始分段列表。"""
    a = [max(abs(l), abs(r)) for l, r in zip(left, right)]
    env = _sliding_max(a, ENV_HALF_WIN)
    active = [e > ON_THRESHOLD for e in env]
    seg = _runs(active)

    # 清毛刺：嘀中间的极短静音并回响声段；极短的响声段当噪声底。
    # 之后把相邻同状态的段接起来，最终是 off/on 严格交替。
    clean = []
    for is_on, s, e in seg:
        if not is_on and (e - s) < MIN_RUN and clean and clean[-1][0]:
            clean[-1] = (True, clean[-1][1], e)
            continue
        if is_on and (e - s) < MIN_RUN:
            is_on = False
        if clean and clean[-1][0] == is_on:
            clean[-1] = (is_on, clean[-1][1], e)
        else:
            clean.append((is_on, s, e))

    # 包络是 ±1.45ms 的滑窗，把「响」段两端各外扩半个窗，确保不削掉起振/收尾
    n = len(left)
    out = []
    for is_on, s, e in clean:
        if is_on:
            s = max(0, s - ENV_HALF_WIN)
            e = min(n, e + ENV_HALF_WIN)
        out.append((is_on, left[s:e], right[s:e]))
    return out


def _shrink(l, r, factor):
    """缩短一段空隙：**保留头尾、从中间裁掉**，不插值、不改任何样本值。

    空隙本来就是 -36dB 的噪声底，两端幅度都 <0.02，接缝不会有爆音。
    线性插值等价于把噪声整体升频，反而会听出「嘶」的杂感；裁中段则
    完整保留了「嘀」收尾与下一声起振各自紧邻的那一小段原波形。
    """
    n = len(l)
    n_new = max(2, int(round(n * factor)))
    if n_new >= n:
        return list(l), list(r)
    keep = n_new // 2
    return l[:keep] + l[-keep:], r[:keep] + r[-keep:]


# ---------------------------------------------------------------- 组装

def main():
    sr, left, right = _read_wav(SRC)
    parts = _split_beeps(left, right)

    beeps = [(l, r) for on, l, r in parts if on]
    gaps = [(l, r) for on, l, r in parts if not on]
    assert len(beeps) >= 2, "没识别出多声「嘀」，请检查阈值"
    assert len(gaps) >= 2, "至少需要两段空隙来构造循环接缝"

    # 源第一声头部带满幅起振冲击（1.0 vs 其余 ~0.71），末尾那声又被文件截断。
    # 首尾都换成第 2 声这个「典型声」：电平与其余 13 声齐平，零新增样本。
    ref_beep = beeps[1]
    beeps[0] = ref_beep

    # 每记之间的空隙各自压缩，噪声内容互不重复（不会听出周期性纹理）
    sh_gaps = [_shrink(*g, factor=GAP_SHRINK) for g in gaps]
    std_len = len(sh_gaps[1][0])  # 标准空隙长度，取完整的一段

    # 循环接缝：head + tail 必须恰好等于一个标准空隙，
    # 这样「最后一声嘀 → 下一轮第一声嘀」的间隔才和曲中一致。
    head_l, head_r = sh_gaps[0]
    need = max(1, std_len - len(head_l))
    std_l, std_r = sh_gaps[1]
    tail_l, tail_r = std_l[-need:], std_r[-need:]

    # 源素材里每声「嘀」的起点，用来量真实的报警周期
    src_starts = []
    pos = 0
    for on, l, _r in parts:
        if on:
            src_starts.append(pos / float(sr))
        pos += len(l)

    out_l, out_r = list(head_l), list(head_r)
    dst_starts = []
    beep_lens = []
    for i, (bl, br) in enumerate(beeps):
        if i == len(beeps) - 1:
            bl, br = ref_beep
        dst_starts.append(len(out_l) / float(sr))
        out_l.extend(bl)
        out_r.extend(br)
        beep_lens.append(len(bl))
        if i < len(beeps) - 1 and (i + 1) < len(sh_gaps):
            gl, gr = sh_gaps[i + 1]
        else:
            gl, gr = tail_l, tail_r
        out_l.extend(gl)
        out_r.extend(gr)

    # 循环点两端都淡到 0：从尾部空隙绕回头部空隙时不会「咔」一声
    for i in range(EDGE_FADE):
        k = i / float(EDGE_FADE)
        out_l[i] *= k
        out_r[i] *= k
        out_l[-1 - i] *= k
        out_r[-1 - i] *= k

    _write_wav(DST, sr, out_l, out_r)

    def _mean_period(starts):
        d = [b - a for a, b in zip(starts, starts[1:])]
        return sum(d) / len(d)

    src_len = len(left) / float(sr)
    dst_len = len(out_l) / float(sr)
    src_period = _mean_period(src_starts)
    dst_period = _mean_period(dst_starts)
    # 循环接缝：最后一声嘀 → 下一轮第一声嘀
    loop_period = dst_len - dst_starts[-1] + dst_starts[0]
    src_peak = max(max(abs(v) for v in left), max(abs(v) for v in right))
    dst_peak = max(max(abs(v) for v in out_l), max(abs(v) for v in out_r))
    print("源   %s  %d Hz  16bit stereo  %.3fs  %d 记  周期 %.3fs (%.2f 记/秒)  峰值 %.4f"
          % (os.path.basename(SRC), sr, src_len, len(beeps), src_period,
             1.0 / src_period, src_peak))
    print("产出 %s  %d Hz  16bit stereo  %.3fs  %d 记  周期 %.3fs (%.2f 记/秒)  峰值 %.4f"
          % (os.path.basename(DST), sr, dst_len, len(beeps), dst_period,
             1.0 / dst_period, dst_peak))
    print("    嘀波形逐样本原样保留；单声 %.3fs、空隙 %.3fs→%.3fs；报警频率 ×%.2f"
          % (sum(beep_lens) / len(beep_lens) / sr,
             src_period - sum(beep_lens) / len(beep_lens) / sr,
             dst_period - sum(beep_lens) / len(beep_lens) / sr,
             src_period / dst_period))
    print("    循环接缝间隔 %.3fs（曲中 %.3fs，偏差 %.1f%%）；首尾 %d 点淡入淡出"
          % (loop_period, dst_period, abs(loop_period - dst_period) / dst_period * 100.0,
             EDGE_FADE))


if __name__ == "__main__":
    main()
