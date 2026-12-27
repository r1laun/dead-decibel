#!/usr/bin/env python3
"""
DEAD DECIBEL / NII-07 — Oppressive, Pulse-Spiking Cyclic Horror Chase Music (v2)
Renders a mathematically seamless 12.800s (8 bars @ 150 BPM) stereo WAV loop:
- Relentless 150 BPM subterranean muted bass/cello ostinato (D1/Eb1/Ab1 minor-2nd & tritone dread)
- Crushing cardiac-panic sub-thumps & concrete corridor steel slams (real CC0 foley)
- Tortured Penderecki/Outlast-style dissonant bowed horror violin clusters & screeching glissando stabs
- Rusted iron gate screeches, rattling shackles & distant subterranean bunker klaxon dread
"""
import math
import os
import subprocess
import wave
import numpy as np

RAW_DIR = "/Users/nuralynuriden/.gemini/antigravity/brain/82e1ee24-45f6-40ac-bee9-281e1704219a/scratch/raw_cc0"
OUT_WAV = "/Users/nuralynuriden/Desktop/GP and Mark/Хоррор игра/game/assets/audio/chase_theme.wav"

SR = 32000
LOOP_SEC = 12.8  # Exact 8 bars of 4/4 at 150.0 BPM -> 32 beats, 0.400s/beat
N = int(round(SR * LOOP_SEC))  # 409,600 samples exact!
BAR_N = N // 8                 # 51,200 samples (1.600s)
BEAT_N = N // 32               # 12,800 samples (0.400s)
EIGHTH_N = N // 64             # 6,400 samples (0.200s)
SIXTEENTH_N = N // 128         # 3,200 samples (0.100s)


def load_raw_mono(sid: str, start_sec: float = 0.0, dur_sec: float = 4.0, rate_mult: float = 1.0) -> np.ndarray:
    src = None
    for ext in ("ogg", "mp3", "wav"):
        p = os.path.join(RAW_DIR, f"{sid}.{ext}")
        if os.path.exists(p):
            src = p
            break
    if src is None:
        raise FileNotFoundError(f"Missing CC0 source {sid}")
    eff_rate = int(round(44100 * rate_mult))
    cmd = [
        "ffmpeg", "-v", "error",
        "-ss", f"{start_sec:.3f}",
        "-t", f"{dur_sec:.3f}",
        "-i", src,
        "-af", f"asetrate={eff_rate},aresample={SR}",
        "-ac", "1", "-ar", str(SR),
        "-f", "f32le", "-"
    ]
    raw = subprocess.run(cmd, capture_output=True, check=True).stdout
    arr = np.frombuffer(raw, dtype=np.float32).copy()
    if arr.size == 0:
        return np.zeros(1024, dtype=np.float32)
    peak = float(np.max(np.abs(arr)))
    if peak > 1e-6:
        arr /= peak
    return arr


def env_fade(arr: np.ndarray, in_ms: float = 4.0, out_ms: float = 45.0) -> np.ndarray:
    out = arr.copy()
    ni = min(int(SR * in_ms / 1000.0), out.size // 2)
    no = min(int(SR * out_ms / 1000.0), out.size // 2)
    if ni > 1:
        out[:ni] *= np.linspace(0.0, 1.0, ni, dtype=np.float32)
    if no > 1:
        out[-no:] *= np.linspace(1.0, 0.0, no, dtype=np.float32) ** 1.6
    return out


def add_circular(buf: np.ndarray, clip: np.ndarray, pos_samples: int, gain_l: float, gain_r: float) -> None:
    m = clip.size
    if m == 0:
        return
    start = pos_samples % N
    end = start + m
    if end <= N:
        buf[start:end, 0] += clip * gain_l
        buf[start:end, 1] += clip * gain_r
    else:
        first = N - start
        buf[start:, 0] += clip[:first] * gain_l
        buf[start:, 1] += clip[:first] * gain_r
        rem = m - first
        rem_clip = clip[first:]
        pos = 0
        while pos < rem:
            chunk = min(N, rem - pos)
            buf[:chunk, 0] += rem_clip[pos:pos + chunk] * gain_l
            buf[:chunk, 1] += rem_clip[pos:pos + chunk] * gain_r
            pos += chunk


def fft_bandpass(x: np.ndarray, lo_hz: float = 0.0, hi_hz: float = 16000.0, order: float = 3.0) -> np.ndarray:
    """Zero-phase periodic FFT filter preserving exact circular loop continuity."""
    n = x.size
    freqs = np.fft.rfftfreq(n, d=1.0 / SR)
    spec = np.fft.rfft(x)
    gain = np.ones_like(freqs, dtype=np.float64)
    if lo_hz > 0.0:
        gain *= 1.0 / np.sqrt(1.0 + (lo_hz / np.maximum(freqs, 1e-4)) ** (2.0 * order))
        gain[0] = 0.0
    if hi_hz < SR * 0.49:
        gain *= 1.0 / np.sqrt(1.0 + (freqs / hi_hz) ** (2.0 * order))
    return np.fft.irfft(spec * gain, n=n).astype(np.float32)


def circular_cavern_reverb(stereo: np.ndarray, wet: float = 0.42) -> np.ndarray:
    """Circular multi-tap damp concrete bunker reverb with ZERO loop-boundary discontinuity."""
    taps = [
        (31,  0.22, 0.14),
        (59,  0.14, 0.21),
        (89,  0.17, 0.12),
        (137, 0.12, 0.16),
        (211, 0.13, 0.09),
        (307, 0.08, 0.12),
        (431, 0.09, 0.06),
        (599, 0.06, 0.08),
        (787, 0.05, 0.04),
    ]
    rev = np.zeros_like(stereo)
    for ms, gl, gr in taps:
        shift = int(SR * ms / 1000.0)
        rev[:, 0] += np.roll(stereo[:, 0] * 0.72 + stereo[:, 1] * 0.28, shift) * gl
        rev[:, 1] += np.roll(stereo[:, 1] * 0.72 + stereo[:, 0] * 0.28, shift) * gr
    rev[:, 0] = fft_bandpass(rev[:, 0], 90.0, 3200.0, order=2.0)
    rev[:, 1] = fft_bandpass(rev[:, 1], 90.0, 3200.0, order=2.0)
    return stereo + rev * wet


def periodic_freq(target_hz: float) -> float:
    return max(1, int(round(target_hz * LOOP_SEC))) / LOOP_SEC


def make_muted_cello_hit(freq_hz: float, dur_sec: float = 0.195, accent: float = 1.0) -> np.ndarray:
    """Aggressive, gritty, palm-muted subterranean contrabass/cello col-legno ostinato note."""
    m = int(SR * dur_sec)
    tt = np.arange(m, dtype=np.float32) / SR
    # Sharp bow bite attack + tense choked release
    env = (1.0 - np.exp(-tt / 0.006)) * np.exp(-tt / (0.095 if accent < 1.1 else 0.135))
    # Slightly detuned unison pair (3 cellos sawing in dark concrete room)
    out = np.zeros(m, dtype=np.float32)
    for det in (0.996, 1.000, 1.005):
        ph = 2.0 * np.pi * (freq_hz * det) * tt
        saw = (
            1.00 * np.sin(ph)
            + 0.62 * np.sin(2.0 * ph + 0.3)
            + 0.44 * np.sin(3.0 * ph + 0.8)
            + 0.30 * np.sin(4.0 * ph + 1.4)
            + 0.20 * np.sin(5.0 * ph + 0.2)
            + 0.14 * np.sin(6.0 * ph + 1.9)
        )
        out += saw
    out = np.tanh(out * 0.82 * accent) * env
    return env_fade(out.astype(np.float32), 3.0, 26.0)


def make_horror_violin_shriek(dur_sec: float, start_hz: float, end_hz: float, rng: np.random.Generator) -> np.ndarray:
    """
    Tortured 'Psycho / Outlast' dissonant bowed horror violin screech cluster (NO clean bell tone!).
    Uses 3 microtonally clashing sawed strings with aggressive rosin scrape & unstable tremolo.
    """
    m = int(SR * dur_sec)
    tt = np.arange(m, dtype=np.float32) / SR
    norm_t = tt / max(dur_sec, 1e-4)
    # Sharp jagged bow attack, screaming sustain, choking decay
    env = (1.0 - np.exp(-tt / 0.018)) * np.exp(-norm_t * 2.1)
    trem = 0.72 + 0.28 * np.sin(2.0 * np.pi * 14.5 * tt + rng.uniform(0, 6.28))

    out = np.zeros(m, dtype=np.float32)
    # 3 clashing horror cluster voices: root, +semitone (1.059), +tritone/flat-5th (1.414)
    cluster_ratios = [1.0, 1.058, 1.122]
    for ci, cr in enumerate(cluster_ratios):
        f_curve = (start_hz + (end_hz - start_hz) * (norm_t ** 1.35)) * cr
        # Nervous pitch shiver
        f_curve *= (1.0 + 0.011 * np.sin(2.0 * np.pi * (12.0 + ci * 2.3) * tt))
        ph = 2.0 * np.pi * np.cumsum(f_curve) / SR + rng.uniform(0, 6.28)
        # Harsh sul-ponticello (bow near bridge) upper harmonics
        v = (
            0.55 * np.sin(ph)
            + 0.48 * np.sin(2.0 * ph + 0.5)
            + 0.40 * np.sin(3.0 * ph + 1.2)
            + 0.30 * np.sin(4.0 * ph + 0.1)
            + 0.22 * np.sin(5.0 * ph + 2.0)
            + 0.16 * np.sin(7.0 * ph + 0.7)
        )
        out += v * (0.85 if ci < 2 else 0.55)

    # Layer harsh bow-scrape friction noise right onto the string attack
    scrape = rng.standard_normal(m).astype(np.float32)
    out = np.tanh((out * 0.72 + scrape * 0.14) * 1.65) * env * trem
    # Shape through narrow horror string bridge resonance (700 Hz - 4600 Hz)
    pad = max(2048, 1 << (m - 1).bit_length())
    padded = np.zeros(pad, dtype=np.float32)
    padded[:m] = out
    freqs = np.fft.rfftfreq(pad, d=1.0 / SR)
    spec = np.fft.rfft(padded)
    bp = (1.0 / np.sqrt(1.0 + (620.0 / np.maximum(freqs, 1.0)) ** 6.0)) * (1.0 / np.sqrt(1.0 + (freqs / 4200.0) ** 6.0))
    # Subtle nasal horror formant peak around 1850 Hz
    bp *= (1.0 + 0.55 * np.exp(-0.5 * ((freqs - 1850.0) / 480.0) ** 2))
    out = np.fft.irfft(spec * bp, n=pad)[:m].astype(np.float32)
    return env_fade(out, 6.0, 90.0)


def make_sub_boom(dur_sec: float = 0.30, start_hz: float = 96.0, end_hz: float = 34.0) -> np.ndarray:
    """Deep visceral cinema sub-thump with tight punch (zero bouncy tom/bongo resonance)."""
    m = int(SR * dur_sec)
    tt = np.arange(m, dtype=np.float32) / SR
    freq = end_hz + (start_hz - end_hz) * np.exp(-tt / 0.026)
    phase = 2.0 * np.pi * np.cumsum(freq) / SR
    env = (1.0 - np.exp(-tt / 0.004)) * np.exp(-tt / 0.105)
    sig = np.tanh(np.sin(phase) * 2.2 + 0.22 * np.sin(2.0 * phase)) * env
    return env_fade(sig.astype(np.float32), 3.0, 25.0)


def build_oppressive_string_drone(t: np.ndarray, rng: np.random.Generator) -> np.ndarray:
    """Continuous dark subterranean contrabass pressure + rising panicked high violin tremolo."""
    stereo = np.zeros((N, 2), dtype=np.float32)

    # Suffocating low bass pressure bed (D1 + Eb1 + Ab1 minor-2nd & tritone rub)
    swell_bar = 0.78 + 0.22 * (0.5 - 0.5 * np.cos(2.0 * np.pi * t / LOOP_SEC))
    heave = 0.84 + 0.16 * np.sin(2.0 * np.pi * (8.0 / LOOP_SEC) * t)
    low_voices = [
        (36.71, 0.52, 0.52, 0.48),  # D1
        (38.89, 0.34, 0.43, 0.57),  # Eb1 (crushing physical beat!)
        (51.91, 0.28, 0.58, 0.42),  # Ab1 (tritone)
        (73.42, 0.20, 0.48, 0.52),  # D2
    ]
    for hz, amp, pl, pr in low_voices:
        f0 = periodic_freq(hz)
        vib = 0.009 * np.sin(2.0 * np.pi * periodic_freq(0.47) * t + rng.uniform(0, 6.28))
        ph = 2.0 * np.pi * f0 * t + vib
        w = np.tanh((np.sin(ph) + 0.50 * np.sin(2 * ph + 0.4) + 0.26 * np.sin(3 * ph + 1.0)) * 1.18).astype(np.float32)
        w *= amp * swell_bar * heave
        stereo[:, 0] += w * pl
        stereo[:, 1] += w * pr

    # Panicked sul-ponticello high violin tremolo cluster tightening across the 8 bars!
    trem = 0.65 + 0.35 * np.sin(2.0 * np.pi * periodic_freq(12.5) * t)
    # Two suffocating climbing swells (peaks at Bar 4 and screaming climax at Bars 7-8)
    s1 = np.exp(-0.5 * ((t - 4.8) / 1.35) ** 2) * 0.52
    s2 = np.exp(-0.5 * ((t - 10.6) / 1.95) ** 2) * 1.00
    s2_wrap = np.exp(-0.5 * ((t + LOOP_SEC - 10.6) / 1.95) ** 2) * 1.00
    hi_env = (0.18 + s1 + s2 + s2_wrap).astype(np.float32)

    w_mod = 2.0 * np.pi * (2.0 / LOOP_SEC)
    hi_voices = [
        (466.16, 0.14, 0.78, 0.22),  # Bb4
        (493.88, 0.15, 0.24, 0.76),  # B4 (semitone rub!)
        (554.37, 0.13, 0.70, 0.30),  # C#5
        (587.33, 0.14, 0.30, 0.70),  # D5 (semitone rub!)
        (622.25, 0.11, 0.65, 0.35),  # Eb5 (3-note cluster!)
    ]
    hi_buf = np.zeros((N, 2), dtype=np.float32)
    for hz, amp, pl, pr in hi_voices:
        f0 = periodic_freq(hz)
        # Periodic unsettling micro-glissando
        ph = 2.0 * np.pi * f0 * t + (2.0 * np.pi * f0 * (-0.038 / w_mod) * np.cos(w_mod * t - 1.1))
        s = np.tanh((0.7 * np.sin(ph) + 0.45 * np.sin(2 * ph) + 0.32 * np.sin(3 * ph) + 0.18 * np.sin(5 * ph)) * 1.35).astype(np.float32)
        s *= amp * trem * hi_env
        hi_buf[:, 0] += s * pl
        hi_buf[:, 1] += s * pr

    # Bowed rosin scratch air
    nl = fft_bandpass(rng.standard_normal(N).astype(np.float32), 1600.0, 4800.0, order=2.0)
    nr = fft_bandpass(rng.standard_normal(N).astype(np.float32), 1600.0, 4800.0, order=2.0)
    hi_buf[:, 0] += nl * hi_env * 0.055
    hi_buf[:, 1] += nr * hi_env * 0.055

    stereo[:, 0] = fft_bandpass(stereo[:, 0], 30.0, 380.0, order=2.0) + fft_bandpass(hi_buf[:, 0], 380.0, 4800.0, order=2.0)
    stereo[:, 1] = fft_bandpass(stereo[:, 1], 30.0, 380.0, order=2.0) + fft_bandpass(hi_buf[:, 1], 380.0, 4800.0, order=2.0)
    return stereo


def main() -> None:
    rng = np.random.default_rng(70749)
    t = np.arange(N, dtype=np.float64) / SR

    print("1/6 Loading real CC0 horror foley...")
    slam_deep = env_fade(load_raw_mono("1501", 0.11, 0.50, rate_mult=0.50), 3.0, 80.0)
    slam_mid  = env_fade(load_raw_mono("1084", 6.86, 0.38, rate_mult=0.58), 2.0, 55.0)
    steel_hit = env_fade(load_raw_mono("0103", 0.00, 0.55, rate_mult=0.62), 2.0, 85.0)

    hb_lub = env_fade(load_raw_mono("0243", 0.04, 0.20, rate_mult=0.88), 3.0, 30.0)
    hb_dub = env_fade(load_raw_mono("0243", 0.24, 0.20, rate_mult=0.94), 3.0, 30.0)

    # Real rusted steel creaks & grinding gates (dark, organic horror screams!)
    screech_a = env_fade(load_raw_mono("0616", 0.16, 1.10, rate_mult=0.66), 25.0, 180.0)
    screech_b = env_fade(load_raw_mono("0303", 0.00, 1.00, rate_mult=0.58), 25.0, 160.0)
    screech_c = env_fade(load_raw_mono("0304", 0.00, 1.05, rate_mult=0.72), 25.0, 160.0)

    # Shackle chains & metallic anxious ticks
    chain_a = env_fade(load_raw_mono("0359", 1.00, 0.26, rate_mult=1.05), 3.0, 40.0)
    chain_b = env_fade(load_raw_mono("0619", 0.18, 0.20, rate_mult=1.22), 3.0, 35.0)
    ratchet = env_fade(load_raw_mono("0964", 0.26, 0.12, rate_mult=1.35), 2.0, 20.0)

    # Slowed distant bunker evacuation klaxon groan
    siren_dread = env_fade(load_raw_mono("3411", 0.00, 2.20, rate_mult=0.35), 320.0, 550.0)

    sub_boom = make_sub_boom(0.32, 92.0, 34.0)
    sub_ghost = make_sub_boom(0.20, 78.0, 38.0)

    print("2/6 Synthesizing oppressive contrabass drone & 150 BPM panic cello ostinato...")
    drone_bed = build_oppressive_string_drone(t, rng)

    # Relentless 150 BPM driving dark-horror cello/bass 8th-note ostinato!
    # Phrygian/Locrian horror riff: D2(73.4), Eb2(77.8), Ab1(51.9), G1(49.0), F#2(92.5)
    # Keeps the heart rate pinned at 150 BPM with ZERO breathing room!
    ost = np.zeros((N, 2), dtype=np.float32)
    D2, Eb2, E2, F2, Ab1, G1, A1, Bb1 = 73.42, 77.78, 82.41, 87.31, 51.91, 49.00, 55.00, 58.27
    patterns = [
        # Bars 0-3: Stalking dark Locrian grind (D2 - D2 - Eb2 - D2 | D2 - Ab1 - Eb2 - D2)
        [(D2, 1.15), (D2, 0.72), (Eb2, 1.05), (D2, 0.76), (D2, 1.02), (Ab1, 1.12), (Eb2, 0.92), (D2, 0.78)],
        [(D2, 1.15), (D2, 0.72), (Eb2, 1.08), (D2, 0.75), (F2, 1.08), (Eb2, 0.96), (Ab1, 1.14), (G1,  0.85)],
        # Bars 4-7: Escalated frantic octave/tritone surge (adds higher gritty octave double!)
        [(D2, 1.24), (Eb2, 0.90), (D2, 0.85), (Eb2, 1.16), (D2, 1.12), (Ab1, 1.22), (Bb1, 1.02), (A1,  0.96)],
        [(D2, 1.26), (Eb2, 0.96), (F2, 1.18), (Eb2, 0.96), (E2, 1.22), (Eb2, 1.08), (D2,  1.24), (Ab1, 1.26)],
    ]
    note_cache = {}
    for bar in range(8):
        pat = patterns[(bar % 2) + (2 if bar >= 4 else 0)]
        b0 = bar * BAR_N
        gain_bar = 0.56 if bar < 4 else (0.68 if bar < 6 else 0.76)
        for ei, (hz, acc) in enumerate(pat):
            key = (hz, round(acc, 2))
            if key not in note_cache:
                note_cache[key] = make_muted_cello_hit(hz, 0.192, acc)
            pos = b0 + ei * EIGHTH_N
            # Slight stereo width alternation on gritty cello bowings
            pl, pr = (gain_bar * 0.92, gain_bar * 1.08) if (ei % 2 == 0) else (gain_bar * 1.08, gain_bar * 0.92)
            add_circular(ost, note_cache[key], pos, pl, pr)
            # In Bars 4-7, double accented notes one octave up with screaming distorted cello grit!
            if bar >= 4 and ei in (0, 2, 5, 7):
                hi_key = (hz * 2.0, 1.1)
                if hi_key not in note_cache:
                    note_cache[hi_key] = make_muted_cello_hit(hz * 2.0, 0.165, 1.15)
                add_circular(ost, note_cache[hi_key], pos, gain_bar * 0.42, gain_bar * 0.34)

    ost[:, 0] = fft_bandpass(ost[:, 0], 42.0, 2600.0, order=2.0)
    ost[:, 1] = fft_bandpass(ost[:, 1], 42.0, 2600.0, order=2.0)

    print("3/6 Sequencing 150 BPM cardiac sub-thumps & concrete steel slams...")
    perc = np.zeros((N, 2), dtype=np.float32)
    for bar in range(8):
        b0 = bar * BAR_N
        intense = bar >= 4
        climax = bar >= 6
        dyn = 0.88 if not intense else (1.02 if not climax else 1.14)

        # Beat 1: Crushing chest-thump + concrete door slam + heartbeat lub
        # Offset beat 0 of bar 0 by +2ms (64 samples) so loop boundary sample 0 stays super smooth!
        b1_pos = b0 + (64 if bar == 0 else 0)
        add_circular(perc, sub_boom, b1_pos, 0.80 * dyn, 0.80 * dyn)
        add_circular(perc, slam_deep, b1_pos, 0.56 * dyn, 0.54 * dyn)
        add_circular(perc, hb_lub, b1_pos, 0.52 * dyn, 0.52 * dyn)

        # Heartbeat "dub" on 1.5 (racing 150 BPM cardiac throb!)
        dub1 = b0 + int(SIXTEENTH_N * 1.8)
        add_circular(perc, hb_dub, dub1, 0.42 * dyn, 0.42 * dyn)

        # Beat 2: Tense off-beat stomp in Bars 4-7
        if intense:
            p2 = b0 + BEAT_N
            add_circular(perc, sub_ghost, p2, 0.44 * dyn, 0.44 * dyn)
            add_circular(perc, slam_mid, p2, 0.36 * dyn, 0.40 * dyn)

        # Beat 3: Heavy pounding slam + dark steel clang
        p3 = b0 + BEAT_N * 2
        add_circular(perc, sub_boom, p3, 0.74 * dyn, 0.74 * dyn)
        add_circular(perc, hb_lub, p3, 0.48 * dyn, 0.48 * dyn)
        if bar % 2 == 1 or intense:
            pl, pr = (0.44, 0.28) if (bar % 2 == 0) else (0.28, 0.44)
            add_circular(perc, steel_hit, p3, pl * dyn, pr * dyn)
        add_circular(perc, hb_dub, p3 + int(SIXTEENTH_N * 1.8), 0.40 * dyn, 0.40 * dyn)

        # Beat 4 & rushing 4.5 slam into next bar
        p4 = b0 + BEAT_N * 3
        if bar in (1, 3) or intense:
            add_circular(perc, sub_ghost, p4, 0.46 * dyn, 0.46 * dyn)
            add_circular(perc, slam_mid, p4, 0.40 * dyn, 0.38 * dyn)
        if climax:
            p45 = b0 + BEAT_N * 3 + EIGHTH_N
            add_circular(perc, sub_ghost, p45, 0.50, 0.50)
            add_circular(perc, slam_deep, p45, 0.40, 0.42)
            if bar == 7:
                # Breathless double-time surge crashing straight into Bar 1!
                add_circular(perc, slam_mid, b0 + BEAT_N * 3 + SIXTEENTH_N * 3, 0.44, 0.46)

        # Anxious metallic shackle rattles & machinery ratchet on 16th off-beats
        for s in range(16):
            sp = b0 + s * SIXTEENTH_N
            if s in (2, 6, 10, 14):
                g = (0.14 if not intense else 0.22)
                pl, pr = (g, g * 0.42) if ((s // 4) % 2 == 0) else (g * 0.42, g)
                add_circular(perc, chain_b, sp, pl, pr)
            elif intense and s in (3, 7, 11, 15):
                g = 0.12 if not climax else 0.18
                pl, pr = (g * 0.4, g) if (s % 2 == 0) else (g, g * 0.4)
                add_circular(perc, ratchet, sp, pl, pr)
            if s == 0 and bar % 2 == 0:
                add_circular(perc, chain_a, sp + SIXTEENTH_N, 0.18 * dyn, 0.12 * dyn)

    perc[:, 0] = fft_bandpass(perc[:, 0], 28.0, 6500.0, order=2.0)
    perc[:, 1] = fft_bandpass(perc[:, 1], 28.0, 6500.0, order=2.0)

    print("4/6 Layering tortured horror violin shrieks, rusted steel screeches & klaxon dread...")
    scares = np.zeros((N, 2), dtype=np.float32)

    # Real rusted steel door/gate horror screeches lurking in wide stereo
    add_circular(scares, screech_a, BAR_N * 1 + BEAT_N * 1, 0.44, 0.16)
    add_circular(scares, screech_b, BAR_N * 3 + BEAT_N * 0, 0.16, 0.46)
    add_circular(scares, screech_c, BAR_N * 5 + BEAT_N * 1, 0.48, 0.22)
    add_circular(scares, screech_a, BAR_N * 6 + BEAT_N * 3, 0.22, 0.48)

    # Screeching 'Outlast / Psycho' bowed horror violin stabs (ZERO bright bell tones!)
    shriek_events = [
        # (pos, dur, start_hz, end_hz, gain_l, gain_r)
        (BAR_N * 0 + BEAT_N * 3 + EIGHTH_N, 0.95,  622.2,  660.0, 0.16, 0.34),  # Eb5 creeping up
        (BAR_N * 2 + BEAT_N * 2 + EIGHTH_N, 1.15,  740.0,  784.0, 0.36, 0.16),  # F#5 -> G5 razor saw
        (BAR_N * 4 + BEAT_N * 1 + EIGHTH_N, 1.05,  830.6,  880.0, 0.18, 0.38),  # Ab5 -> A5 panic shriek
        (BAR_N * 5 + BEAT_N * 3,            1.25,  932.3,  987.8, 0.42, 0.20),  # Bb5 -> B5 slash
        (BAR_N * 7 + BEAT_N * 1 + EIGHTH_N, 1.35, 1108.7, 1174.7, 0.28, 0.44),  # C#6 -> D6 climax screech!
    ]
    for pos, dur, shz, ehz, gl, gr in shriek_events:
        shriek = make_horror_violin_shriek(dur, shz, ehz, rng)
        add_circular(scares, shriek, pos, gl, gr)

    # Distant suffocating slowed subterranean klaxon groan swelling behind Bars 5-8
    siren_filt = fft_bandpass(siren_dread, 110.0, 860.0, order=2.0)
    add_circular(scares, siren_filt, BAR_N * 4 + BEAT_N * 2, 0.26, 0.30)
    add_circular(scares, siren_filt, BAR_N * 6 + BEAT_N * 1, 0.34, 0.28)

    scares[:, 0] = fft_bandpass(scares[:, 0], 120.0, 5600.0, order=2.0)
    scares[:, 1] = fft_bandpass(scares[:, 1], 120.0, 5600.0, order=2.0)

    print("5/6 Applying circular concrete bunker reverb & mastering...")
    # Keep bass ostinato & sub-kick tight and visceral; drown violin shrieks & steel slams in cold concrete reverb!
    wet_bus = circular_cavern_reverb(scares * 0.90 + perc * 0.36, wet=0.44)
    total = drone_bed * 0.56 + ost * 0.68 + perc * 0.84 + wet_bus * 0.72

    total[:, 0] = fft_bandpass(total[:, 0], 28.0, 11000.0, order=2.0)
    total[:, 1] = fft_bandpass(total[:, 1], 28.0, 11000.0, order=2.0)

    # Analog horror tape saturation glue -> oppressive density without harsh clipping
    rms_before = float(np.sqrt(np.mean(total ** 2)))
    drive = 0.26 / max(rms_before, 1e-5)
    total = np.tanh(total * drive * 1.42) / np.tanh(1.42)

    # Peak-safe ceiling at -1.0 dBFS (~0.891)
    peak = float(np.max(np.abs(total)))
    if peak > 1e-6:
        total *= (0.891 / peak)

    rms_after = float(np.sqrt(np.mean(total ** 2)))
    rms_db = 20.0 * math.log10(max(rms_after, 1e-6))
    seam_jump = float(np.max(np.abs(total[0] - total[-1])))
    print(f"   Master stats: duration={LOOP_SEC:.3f}s (150 BPM), stereo {SR}Hz, RMS={rms_db:.2f} dBFS, seam_delta={seam_jump:.5f}")

    print("6/6 Writing 16-bit stereo WAV...")
    pcm = np.clip(np.round(total * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(OUT_WAV, "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())

    print(f"WROTE {OUT_WAV} ({os.path.getsize(OUT_WAV) // 1024} KB)")


if __name__ == "__main__":
    main()
