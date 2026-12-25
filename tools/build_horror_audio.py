#!/usr/bin/env python3
"""
DEAD DECIBEL / НИИ-07 — Real-Foley Horror Sound Design Pipeline
Masters 56+ real CC0 studio recordings (BigSoundBank Public Domain CC0)
into damp, unsettling, visceral Soviet bunker horror WAVs for Godot 4.
"""
import os
import subprocess
import sys
import concurrent.futures

RAW_DIR = "/Users/nuralynuriden/.gemini/antigravity/brain/82e1ee24-45f6-40ac-bee9-281e1704219a/scratch/raw_cc0"
OUT_DIR = "/Users/nuralynuriden/Desktop/GP and Mark/Хоррор игра/game/assets/audio"
os.makedirs(OUT_DIR, exist_ok=True)


def raw_path(sid: str) -> str:
    for ext in ("ogg", "mp3", "wav"):
        p = os.path.join(RAW_DIR, f"{sid}.{ext}")
        if os.path.exists(p):
            return p
    raise FileNotFoundError(f"Missing raw CC0 source {sid}")


def run_ffmpeg(args: list, name: str) -> tuple:
    cmd = ["ffmpeg", "-y", "-v", "error"] + args
    p = subprocess.run(cmd, capture_output=True, text=True)
    if p.returncode != 0:
        return (name, False, p.stderr.strip())
    out_p = args[-1]
    sz = os.path.getsize(out_p) if os.path.exists(out_p) else 0
    return (name, sz > 256, f"{sz // 1024} KB")


def out_wav(name: str) -> str:
    return os.path.join(OUT_DIR, f"{name}.wav")


def mono_sfx(name: str, inputs: list, filt: str, peak_db: float = -1.5, sr: int = 44100) -> tuple:
    """Render mono 16-bit PCM WAV with peak-safe normalization and DC removal."""
    args = []
    for inp in inputs:
        args += ["-i", inp]
    full_filt = (
        f"{filt},"
        f"highpass=f=28,"
        f"alimiter=limit={10**(peak_db/20.0):.4f}:attack=3:release=40:level=disabled"
    )
    args += [
        "-filter_complex", full_filt,
        "-map", "[out]" if "[out]" in filt else "0:a",
    ]
    # Simpler: always require caller to end filter_complex on [mix], then append post chain
    raise RuntimeError("Use build_sfx helper")


def build_sfx(name: str, inputs: list, filt_to_mix: str, gain_db: float = 0.0,
              limit: float = 0.90, sr: int = 44100, channels: int = 1) -> tuple:
    args = []
    for inp in inputs:
        args += ["-i", inp]
    post = (
        f"{filt_to_mix};"
        f"[mix]highpass=f=28,"
        f"dynaudnorm=f=120:g=7:p={limit:.2f}:m=18:s=6,"
        f"volume={gain_db:+.1f}dB,"
        f"alimiter=limit={limit:.2f}:attack=2:release=35:level=disabled[out]"
    )
    args += [
        "-filter_complex", post,
        "-map", "[out]",
        "-ac", str(channels),
        "-ar", str(sr),
        "-c:a", "pcm_s16le",
        out_wav(name),
    ]
    return run_ffmpeg(args, name)


def build_sfx_exact(name: str, inputs: list, filt_to_out: str,
                    sr: int = 44100, channels: int = 1) -> tuple:
    args = []
    for inp in inputs:
        args += ["-i", inp]
    args += [
        "-filter_complex", filt_to_out,
        "-map", "[out]",
        "-ac", str(channels),
        "-ar", str(sr),
        "-c:a", "pcm_s16le",
        out_wav(name),
    ]
    return run_ffmpeg(args, name)


def build_seamless_loop(name: str, inputs: list, filt_to_raw: str,
                        loop_sec: float, xfade_sec: float = 2.5,
                        sr: int = 32000, channels: int = 2) -> tuple:
    """
    Create a click-free, truly seamless loop of exact length `loop_sec`
    by generating `loop_sec + xfade_sec` seconds and crossfading the tail onto the head.
    """
    total = loop_sec + xfade_sec
    args = []
    for inp in inputs:
        args += ["-i", inp]
    # Split [raw] into head [0..xfade], body [xfade..loop], tail [loop..loop+xfade]
    # Crossfade tail (fading out) + head (fading in) -> new seamless head, then concat with body!
    fc = (
        f"{filt_to_raw};"
        f"[raw]atrim=0:{total:.3f},asetpts=PTS-STARTPTS,asplit=3[s_head][s_body][s_tail];"
        f"[s_head]atrim=0:{xfade_sec:.3f},asetpts=PTS-STARTPTS,afade=t=in:st=0:d={xfade_sec:.3f}:curve=qsin[h_in];"
        f"[s_tail]atrim={loop_sec:.3f}:{total:.3f},asetpts=PTS-STARTPTS,afade=t=out:st=0:d={xfade_sec:.3f}:curve=qsin[t_out];"
        f"[h_in][t_out]amix=inputs=2:duration=shortest:normalize=0[seam];"
        f"[s_body]atrim={xfade_sec:.3f}:{loop_sec:.3f},asetpts=PTS-STARTPTS[mid];"
        f"[seam][mid]concat=n=2:v=0:a=1,"
        f"alimiter=limit=0.88:attack=5:release=60:level=disabled[out]"
    )
    args += [
        "-filter_complex", fc,
        "-map", "[out]",
        "-ac", str(channels),
        "-ar", str(sr),
        "-c:a", "pcm_s16le",
        out_wav(name),
    ]
    return run_ffmpeg(args, name)


def main() -> int:
    jobs = []

    # =========================================================================
    # 1. REAL FOOTSTEPS ON DAMP CONCRETE / STONE TILES (5 distinct variations!)
    # Sources: 0606 (Shoe on Stone Staircase), 0514 (Shoe on Concrete), 1318 (Concrete Steps)
    # =========================================================================
    step_slices = [
        ("step_tile",   "0606", 1.48, 0.24, 1.00, 14.0),
        ("step_tile_1", "0606", 2.28, 0.24, 0.96, 15.0),
        ("step_tile_2", "1318", 2.52, 0.22, 1.02, 16.0),
        ("step_tile_3", "1318", 1.88, 0.22, 0.94, 16.0),
        ("step_tile_4", "0514", 0.35, 0.22, 0.98, 13.0),
    ]
    for nm, sid, st, dur, rate, gain in step_slices:
        fc = (
            f"[0:a]atrim={st:.3f}:{st+dur:.3f},asetpts=PTS-STARTPTS,"
            f"asetrate=44100*{rate:.3f},aresample=44100,"
            f"highpass=f=55,equalizer=f=145:t=q:w=1.2:g=3.5,equalizer=f=3200:t=q:w=1.4:g=2.5,"
            f"volume={gain:.1f}dB,"
            f"afade=t=in:st=0:d=0.005,afade=t=out:st={dur*0.62:.3f}:d={dur*0.36:.3f},"
            f"alimiter=limit=0.86:attack=2:release=25:level=disabled[out]"
        )
        jobs.append((build_sfx_exact, (nm, [raw_path(sid)], fc)))

    # WET PUDDLE FOOTSTEPS (3 variations: concrete heel + real water puddle splash 1290/1529)
    wet_specs = [
        ("step_wet",   "0606", 1.48, "1529", 0.08, 1.15),
        ("step_wet_1", "0606", 2.28, "1290", 0.65, 1.02),
        ("step_wet_2", "1318", 2.52, "1529", 0.09, 1.28),
    ]
    for nm, s_step, st1, s_wat, st2, w_rate in wet_specs:
        fc = (
            f"[0:a]atrim={st1:.3f}:{st1+0.24:.3f},asetpts=PTS-STARTPTS,highpass=f=60,volume=11dB,"
            f"afade=t=in:st=0:d=0.004,afade=t=out:st=0.14:d=0.09[a];"
            f"[1:a]atrim={st2:.3f}:{st2+0.28:.3f},asetpts=PTS-STARTPTS,"
            f"asetrate=44100*{w_rate:.2f},aresample=44100,highpass=f=350,lowpass=f=6200,volume=6dB,"
            f"afade=t=in:st=0:d=0.006,afade=t=out:st=0.15:d=0.12[b];"
            f"[a][b]amix=inputs=2:duration=longest:normalize=0,"
            f"alimiter=limit=0.86:attack=2:release=30:level=disabled[out]"
        )
        jobs.append((build_sfx_exact, (nm, [raw_path(s_step), raw_path(s_wat)], fc)))

    # SOFT CROUCH / STEALTH STEPS (2 variations: muffled sole + subtle cloth rustle 1515)
    for idx, (nm, st) in enumerate([("step_crouch", 2.02), ("step_crouch_1", 2.93)]):
        fc = (
            f"[0:a]atrim={st:.3f}:{st+0.24:.3f},asetpts=PTS-STARTPTS,"
            f"highpass=f=65,lowpass=f=1850,volume=11dB,"
            f"afade=t=in:st=0:d=0.012,afade=t=out:st=0.13:d=0.10,"
            f"alimiter=limit=0.78:attack=3:release=30:level=disabled[out]"
        )
        jobs.append((build_sfx_exact, (nm, [raw_path("1515")], fc)))

    # =========================================================================
    # 2. REAL BROKEN GLASS CRUNCH UNDERFOOT (3 visceral variations!) & BOTTLE SHATTER
    # Sources: 0771 (Real Broken Glass Foley!), 0148 (Glass Burst), 1591 (Glass Explode), 0387 (Mirror)
    # =========================================================================
    glass_specs = [
        ("glass_crunch",   0.12, 0.42, 1.00, 1.48),
        ("glass_crunch_1", 1.92, 0.44, 0.94, 2.28),
        ("glass_crunch_2", 3.82, 0.42, 1.08, 1.48),
    ]
    for nm, g_st, g_dur, g_rate, boot_st in glass_specs:
        fc = (
            f"[0:a]atrim={g_st:.3f}:{g_st+g_dur:.3f},asetpts=PTS-STARTPTS,"
            f"asetrate=44100*{g_rate:.2f},aresample=44100,"
            f"highpass=f=450,equalizer=f=4800:t=q:w=1.2:g=5.0,equalizer=f=8500:t=q:w=1.2:g=3.5,volume=10dB,"
            f"afade=t=in:st=0:d=0.004,afade=t=out:st={g_dur*0.65:.3f}:d={g_dur*0.33:.3f}[g];"
            f"[1:a]atrim={boot_st:.3f}:{boot_st+0.22:.3f},asetpts=PTS-STARTPTS,lowpass=f=900,volume=9dB,"
            f"afade=t=out:st=0.12:d=0.09[b];"
            f"[2:a]atrim=0.22:0.55,asetpts=PTS-STARTPTS,highpass=f=1800,volume=4dB,"
            f"afade=t=in:st=0:d=0.02,afade=t=out:st=0.20:d=0.12[s];"
            f"[g][b][s]amix=inputs=3:duration=longest:normalize=0,"
            f"alimiter=limit=0.92:attack=2:release=30:level=disabled[out]"
        )
        jobs.append((build_sfx_exact, (nm, [raw_path("0771"), raw_path("0606"), raw_path("0148")], fc)))

    # BOTTLE SHATTER (real glass burst 0148 + champagne shatter 1591 + thick mirror shards 0387)
    fc_shatter = (
        "[0:a]atrim=0.0:1.15,asetpts=PTS-STARTPTS,volume=11dB[a];"
        "[1:a]atrim=0.03:1.10,asetpts=PTS-STARTPTS,highpass=f=900,volume=13dB[b];"
        "[2:a]atrim=0.23:1.20,asetpts=PTS-STARTPTS,highpass=f=1400,volume=6dB[c];"
        "[a][b][c]amix=inputs=3:duration=longest:normalize=0,"
        "equalizer=f=5200:t=q:w=1.2:g=3.0,"
        "afade=t=out:st=0.95:d=0.22,"
        "alimiter=limit=0.94:attack=1:release=35:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("bottle_shatter", [raw_path("0148"), raw_path("1591"), raw_path("0387")], fc_shatter)))

    # =========================================================================
    # 3. REAL HEAVY RUSTED DOORS, LOCKERS, DRAWERS, VENTS, SMASHES
    # =========================================================================
    # Door Creak Open (3 gritty, heavy, rusted variations!)
    fc_door0 = (
        # Iron latch click (1539) + heavy creaking metal door (0616)
        "[0:a]atrim=1.56:1.90,asetpts=PTS-STARTPTS,volume=11dB,afade=t=out:st=0.22:d=0.10[latch];"
        "[1:a]atrim=0.16:1.12,asetpts=PTS-STARTPTS,asetrate=44100*0.86,aresample=44100,"
        "highpass=f=90,equalizer=f=650:t=q:w=1.2:g=4.0,volume=11dB,"
        "adelay=55|55,afade=t=in:st=0:d=0.02,afade=t=out:st=0.78:d=0.22[creak];"
        "[latch][creak]amix=inputs=2:duration=longest:normalize=0,"
        "aecho=0.85:0.75:45|92:0.25|0.14,"
        "alimiter=limit=0.90:attack=2:release=40:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("door_creak", [raw_path("1539"), raw_path("0616")], fc_door0)))

    fc_door1 = (
        # Grinding apartment door opening (1702) + rusty gate groan (0303)
        "[0:a]atrim=0.06:0.88,asetpts=PTS-STARTPTS,asetrate=44100*0.88,aresample=44100,volume=12dB,afade=t=out:st=0.68:d=0.20[a];"
        "[1:a]atrim=0.0:0.92,asetpts=PTS-STARTPTS,asetrate=44100*0.82,aresample=44100,highpass=f=120,volume=13dB,adelay=60|60,afade=t=out:st=0.72:d=0.22[b];"
        "[a][b]amix=inputs=2:duration=longest:normalize=0,"
        "aecho=0.85:0.75:52|105:0.24|0.12,"
        "alimiter=limit=0.90:attack=2:release=40:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("door_creak_1", [raw_path("1702"), raw_path("0303")], fc_door1)))

    fc_door2 = (
        # Creaking door #2 (3205) pitched down heavy + grinding metal gate #2 (0304)
        "[0:a]atrim=0.14:1.10,asetpts=PTS-STARTPTS,asetrate=44100*0.84,aresample=44100,volume=12dB,afade=t=out:st=0.80:d=0.24[a];"
        "[1:a]atrim=0.0:0.95,asetpts=PTS-STARTPTS,asetrate=44100*0.80,aresample=44100,volume=11dB,afade=t=out:st=0.74:d=0.22[b];"
        "[a][b]amix=inputs=2:duration=longest:normalize=0,"
        "aecho=0.85:0.75:48|98:0.24|0.12,"
        "alimiter=limit=0.90:attack=2:release=40:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("door_creak_2", [raw_path("3205"), raw_path("0304")], fc_door2)))

    # Door Close (2 solid heavy latch-shut variations!)
    fc_dclose0 = (
        "[0:a]atrim=2.55:3.25,asetpts=PTS-STARTPTS,asetrate=44100*0.92,aresample=44100,volume=11dB,afade=t=in:st=0:d=0.01,afade=t=out:st=0.52:d=0.18[a];"
        "[1:a]atrim=0.12:0.55,asetpts=PTS-STARTPTS,lowpass=f=850,volume=4dB,adelay=180|180,afade=t=out:st=0.28:d=0.15[b];"
        "[a][b]amix=inputs=2:duration=longest:normalize=0,"
        "alimiter=limit=0.90:attack=2:release=35:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("door_close", [raw_path("1704"), raw_path("1501")], fc_dclose0)))

    fc_dclose1 = (
        "[0:a]atrim=0.10:0.85,asetpts=PTS-STARTPTS,asetrate=44100*0.88,aresample=44100,volume=13dB,afade=t=out:st=0.60:d=0.18[a];"
        "[1:a]atrim=0.13:0.55,asetpts=PTS-STARTPTS,lowpass=f=900,volume=3dB,adelay=260|260,afade=t=out:st=0.28:d=0.15[b];"
        "[a][b]amix=inputs=2:duration=longest:normalize=0,"
        "alimiter=limit=0.90:attack=2:release=35:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("door_close_1", [raw_path("3211"), raw_path("1501")], fc_dclose1)))

    # Heavy Monster Door Smash (violent door slam 1501 + heavy impact 1084 + rusted gate bang 0303 + wood snap 1299)
    fc_dsmash = (
        "[0:a]atrim=0.10:0.88,asetpts=PTS-STARTPTS,asetrate=44100*0.78,aresample=44100,volume=9dB[a];"
        "[1:a]atrim=6.88:7.35,asetpts=PTS-STARTPTS,asetrate=44100*0.72,aresample=44100,volume=16dB[b];"
        "[2:a]atrim=3.68:4.05,asetpts=PTS-STARTPTS,volume=8dB,adelay=25|25[c];"
        "[3:a]atrim=0.0:0.55,asetpts=PTS-STARTPTS,highpass=f=300,volume=10dB,adelay=40|40,afade=t=out:st=0.35:d=0.18[d];"
        "[a][b][c][d]amix=inputs=4:duration=longest:normalize=0,"
        "equalizer=f=85:t=q:w=1.0:g=6.0,aecho=0.85:0.75:60|125:0.32|0.18,"
        "afade=t=out:st=0.75:d=0.22,"
        "alimiter=limit=0.95:attack=1:release=40:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("door_smash", [raw_path("1501"), raw_path("1084"), raw_path("1299"), raw_path("0303")], fc_dsmash)))

    # Hollow Metal Locker Clang (2 variations: metal filing cabinet 0773 + metal scrape 0322 + creak 0616)
    fc_lock0 = (
        "[0:a]atrim=0.96:1.58,asetpts=PTS-STARTPTS,asetrate=44100*0.86,aresample=44100,volume=13dB,afade=t=out:st=0.45:d=0.16[a];"
        "[1:a]atrim=0.18:0.58,asetpts=PTS-STARTPTS,highpass=f=350,volume=10dB,adelay=30|30,afade=t=out:st=0.28:d=0.12[b];"
        "[a][b]amix=inputs=2:duration=longest:normalize=0,"
        "equalizer=f=420:t=q:w=1.6:g=4.0,aecho=0.85:0.7:35|75:0.22|0.12,"
        "alimiter=limit=0.90:attack=2:release=35:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("locker_clang", [raw_path("0773"), raw_path("0322")], fc_lock0)))

    fc_lock1 = (
        "[0:a]atrim=5.80:6.38,asetpts=PTS-STARTPTS,asetrate=44100*0.92,aresample=44100,volume=14dB,afade=t=out:st=0.42:d=0.16[a];"
        "[1:a]atrim=0.20:0.65,asetpts=PTS-STARTPTS,highpass=f=280,volume=11dB,afade=t=out:st=0.30:d=0.14[b];"
        "[a][b]amix=inputs=2:duration=longest:normalize=0,"
        "aecho=0.85:0.7:38|78:0.22|0.12,"
        "alimiter=limit=0.90:attack=2:release=35:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("locker_clang_1", [raw_path("0773"), raw_path("0616")], fc_lock1)))

    # Metal Drawer Slide (2 variations: 0792 & 0793 real metal drawers)
    fc_drw0 = (
        "[0:a]atrim=2.30:3.08,asetpts=PTS-STARTPTS,highpass=f=110,volume=13dB,"
        "afade=t=in:st=0:d=0.015,afade=t=out:st=0.58:d=0.18,"
        "alimiter=limit=0.88:attack=2:release=35:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("drawer_slide", [raw_path("0792")], fc_drw0)))

    fc_drw1 = (
        "[0:a]atrim=7.42:8.22,asetpts=PTS-STARTPTS,highpass=f=110,volume=14dB,"
        "afade=t=in:st=0:d=0.015,afade=t=out:st=0.60:d=0.18,"
        "alimiter=limit=0.88:attack=2:release=35:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("drawer_slide_1", [raw_path("0792")], fc_drw1)))

    # Vent Grate Unscrew & Clatter (metal grinding 0322 + wrench ratchet 0964 + metal clatter 0793)
    fc_vent = (
        "[0:a]atrim=0.18:0.62,asetpts=PTS-STARTPTS,highpass=f=240,volume=13dB,afade=t=out:st=0.30:d=0.14[a];"
        "[1:a]atrim=0.28:0.62,asetpts=PTS-STARTPTS,highpass=f=320,volume=8dB,adelay=120|120,afade=t=out:st=0.22:d=0.12[b];"
        "[2:a]atrim=3.78:4.15,asetpts=PTS-STARTPTS,volume=12dB,adelay=280|280,afade=t=out:st=0.25:d=0.12[c];"
        "[a][b][c]amix=inputs=3:duration=longest:normalize=0,"
        "alimiter=limit=0.90:attack=2:release=35:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("vent_open", [raw_path("0322"), raw_path("0964"), raw_path("0793")], fc_vent)))

    # =========================================================================
    # 4. TOOLS, ITEMS, LOCKS, ELECTRICAL, GENERATOR, AIRLOCK, UI
    # =========================================================================
    # Item Pickup (2 grounded tactile foley pickups: real keys/metal gear 0445 + subtle cloth 1515)
    fc_pick0 = (
        "[0:a]atrim=0.28:0.50,asetpts=PTS-STARTPTS,highpass=f=260,volume=9dB,afade=t=in:st=0:d=0.008,afade=t=out:st=0.13:d=0.09[a];"
        "[1:a]atrim=2.04:2.24,asetpts=PTS-STARTPTS,highpass=f=180,lowpass=f=3200,volume=8dB,afade=t=out:st=0.12:d=0.08[b];"
        "[a][b]amix=inputs=2:duration=longest:normalize=0,"
        "alimiter=limit=0.84:attack=2:release=25:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("item_pickup", [raw_path("0445"), raw_path("1515")], fc_pick0)))

    fc_pick1 = (
        "[0:a]atrim=3.74:3.96,asetpts=PTS-STARTPTS,highpass=f=260,volume=8dB,afade=t=in:st=0:d=0.008,afade=t=out:st=0.13:d=0.09[a];"
        "[1:a]atrim=2.94:3.14,asetpts=PTS-STARTPTS,highpass=f=180,lowpass=f=3200,volume=8dB,afade=t=out:st=0.12:d=0.08[b];"
        "[a][b]amix=inputs=2:duration=longest:normalize=0,"
        "alimiter=limit=0.84:attack=2:release=25:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("item_pickup_1", [raw_path("0445"), raw_path("1515")], fc_pick1)))

    # Heavy Iron Tool Clatter Drop (2 variations: anvil/iron strike 3589 + bouncing metal keys/chain 0445/0619)
    fc_clat0 = (
        "[0:a]atrim=1.34:1.72,asetpts=PTS-STARTPTS,asetrate=44100*1.22,aresample=44100,highpass=f=200,volume=11dB,afade=t=out:st=0.22:d=0.14[a];"
        "[1:a]atrim=2.72:3.18,asetpts=PTS-STARTPTS,highpass=f=450,volume=11dB,adelay=45|45,afade=t=out:st=0.30:d=0.15[b];"
        "[a][b]amix=inputs=2:duration=longest:normalize=0,"
        "aecho=0.85:0.75:45|95:0.25|0.14,"
        "alimiter=limit=0.90:attack=2:release=35:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("item_clatter", [raw_path("3589"), raw_path("0445")], fc_clat0)))

    fc_clat1 = (
        "[0:a]atrim=2.39:2.76,asetpts=PTS-STARTPTS,asetrate=44100*1.12,aresample=44100,highpass=f=200,volume=11dB,afade=t=out:st=0.22:d=0.14[a];"
        "[1:a]atrim=2.04:2.48,asetpts=PTS-STARTPTS,highpass=f=380,volume=9dB,adelay=55|55,afade=t=out:st=0.28:d=0.15[b];"
        "[a][b]amix=inputs=2:duration=longest:normalize=0,"
        "aecho=0.85:0.75:48|100:0.24|0.13,"
        "alimiter=limit=0.90:attack=2:release=35:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("item_clatter_1", [raw_path("3589"), raw_path("0619")], fc_clat1)))

    # Crowbar Plank Rip (wood groan 0518 + brutal wood snap 1299 + 1300 + heavy pull thud 1084)
    fc_plank = (
        "[0:a]atrim=0.48:0.95,asetpts=PTS-STARTPTS,asetrate=44100*0.85,aresample=44100,volume=14dB,afade=t=out:st=0.35:d=0.14[groan];"
        "[1:a]atrim=3.67:4.08,asetpts=PTS-STARTPTS,asetrate=44100*0.78,aresample=44100,volume=9dB,adelay=140|140[snap1];"
        "[2:a]atrim=0.12:0.55,asetpts=PTS-STARTPTS,asetrate=44100*0.84,aresample=44100,volume=9dB,adelay=240|240[snap2];"
        "[3:a]atrim=6.88:7.26,asetpts=PTS-STARTPTS,lowpass=f=700,volume=13dB,adelay=320|320,afade=t=out:st=0.22:d=0.15[thud];"
        "[groan][snap1][snap2][thud]amix=inputs=4:duration=longest:normalize=0,"
        "aecho=0.85:0.75:50|105:0.24|0.12,"
        "alimiter=limit=0.92:attack=2:release=35:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("plank_rip", [raw_path("0518"), raw_path("1299"), raw_path("1300"), raw_path("1084")], fc_plank)))

    # Bolt Cutters Wire Snip (heavy steel shear 0008 pitched down + crackling welding electric arc spark 0952!)
    fc_wire = (
        "[0:a]atrim=2.55:2.95,asetpts=PTS-STARTPTS,asetrate=44100*0.72,aresample=44100,volume=14dB,afade=t=out:st=0.25:d=0.12[snip];"
        "[1:a]atrim=2.76:3.28,asetpts=PTS-STARTPTS,highpass=f=600,volume=10dB,adelay=60|60,afade=t=out:st=0.32:d=0.18[spark];"
        "[snip][spark]amix=inputs=2:duration=longest:normalize=0,"
        "alimiter=limit=0.92:attack=2:release=30:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("wire_snip", [raw_path("0008"), raw_path("0952")], fc_wire)))

    # Heavy Iron Padlock Open (big old key turning 0378 + barn lock latch snapping open 1539)
    fc_pad = (
        "[0:a]atrim=1.00:1.58,asetpts=PTS-STARTPTS,volume=13dB,afade=t=out:st=0.45:d=0.12[k];"
        "[1:a]atrim=1.54:1.96,asetpts=PTS-STARTPTS,volume=12dB,adelay=240|240,afade=t=out:st=0.28:d=0.14[u];"
        "[k][u]amix=inputs=2:duration=longest:normalize=0,"
        "alimiter=limit=0.90:attack=2:release=30:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("padlock_open", [raw_path("0378"), raw_path("1539")], fc_pad)))

    # Industrial Generator Power On (huge industrial breaker switch 3062 + generator crank 0761 + heavy transformer hum 2118)
    fc_gen = (
        "[0:a]atrim=0.0:0.42,asetpts=PTS-STARTPTS,volume=11dB[sw];"
        "[1:a]atrim=0.12:1.65,asetpts=PTS-STARTPTS,volume=15dB,adelay=180|180,afade=t=in:st=0:d=0.05,afade=t=out:st=1.20:d=0.32[crank];"
        "[2:a]atrim=0.0:1.75,asetpts=PTS-STARTPTS,asetrate=44100*0.85,aresample=44100,lowpass=f=900,volume=4dB,adelay=220|220,afade=t=in:st=0:d=0.30,afade=t=out:st=1.30:d=0.45[hum];"
        "[sw][crank][hum]amix=inputs=3:duration=longest:normalize=0,"
        "equalizer=f=90:t=q:w=1.2:g=5.0,"
        "alimiter=limit=0.92:attack=2:release=40:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("generator_on", [raw_path("3062"), raw_path("0761"), raw_path("2118")], fc_gen)))

    # Massive Evacuation Airlock Opening (heavy industrial lock 3061 + pressurized pneumatic hiss 0227 + massive grinding blast door 0580!)
    fc_airlock = (
        "[0:a]atrim=0.0:0.40,asetpts=PTS-STARTPTS,volume=12dB[clunk];"
        "[1:a]atrim=0.0:1.70,asetpts=PTS-STARTPTS,highpass=f=320,volume=6dB,adelay=120|120,afade=t=in:st=0:d=0.08,afade=t=out:st=1.15:d=0.55[hiss];"
        "[2:a]atrim=0.22:2.60,asetpts=PTS-STARTPTS,asetrate=44100*0.76,aresample=44100,volume=9dB,adelay=240|240,afade=t=in:st=0:d=0.15,afade=t=out:st=1.95:d=0.60[grind];"
        "[clunk][hiss][grind]amix=inputs=3:duration=longest:normalize=0,"
        "equalizer=f=70:t=q:w=1.0:g=6.0,aecho=0.85:0.75:80|165:0.32|0.18,"
        "alimiter=limit=0.94:attack=2:release=50:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("victory_airlock", [raw_path("3061"), raw_path("0227"), raw_path("0580")], fc_airlock)))

    # Flashlight Switch Click (real tactile mechanical lamp switch 0036 + old switch 0540)
    fc_flash = (
        "[0:a]atrim=3.38:3.50,asetpts=PTS-STARTPTS,highpass=f=180,volume=11dB,afade=t=in:st=0:d=0.002,afade=t=out:st=0.06:d=0.05,"
        "alimiter=limit=0.88:attack=1:release=20:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("flashlight_click", [raw_path("0036")], fc_flash)))

    # UI Terminal Relay Micro-Switch (crisp restrained Soviet Bakelite switch 0036 short click!)
    fc_ui = (
        "[0:a]atrim=1.88:1.98,asetpts=PTS-STARTPTS,highpass=f=280,lowpass=f=4800,volume=14dB,"
        "afade=t=in:st=0:d=0.002,afade=t=out:st=0.055:d=0.040,"
        "alimiter=limit=0.82:attack=1:release=18:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("ui_click", [raw_path("0036")], fc_ui)))

    # Soviet Safe Keypad Beep (mechanical switch 0036 + brief muted vintage analog tone 1616)
    fc_kp = (
        "[0:a]atrim=1.88:1.96,asetpts=PTS-STARTPTS,volume=12dB[sw];"
        "[1:a]atrim=0.0:0.085,asetpts=PTS-STARTPTS,asetrate=44100*1.18,aresample=44100,bandpass=f=1100:w=500,volume=16dB,afade=t=in:st=0:d=0.004,afade=t=out:st=0.055:d=0.03[tp];"
        "[sw][tp]amix=inputs=2:duration=longest:normalize=0,"
        "alimiter=limit=0.85:attack=1:release=20:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("keypad_beep", [raw_path("0036"), raw_path("1616")], fc_kp)))

    # Safe Keypad Error (harsh cold industrial lockout buzz 1685 pitched down)
    fc_kerr = (
        "[0:a]atrim=0.0:0.38,asetpts=PTS-STARTPTS,asetrate=44100*0.65,aresample=44100,"
        "lowpass=f=1900,highpass=f=110,volume=6dB,"
        "afade=t=in:st=0:d=0.006,afade=t=out:st=0.26:d=0.12,"
        "alimiter=limit=0.88:attack=2:release=30:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("keypad_error", [raw_path("1685")], fc_kerr)))

    # Distant Echoing Soviet PA Intercom Siren (real Evacuation Alarm 3411 through tinny corridor horn + cavern reverb!)
    fc_siren = (
        "[0:a]atrim=0.0:2.10,asetpts=PTS-STARTPTS,asetrate=44100*0.88,aresample=44100,"
        "highpass=f=380,lowpass=f=2800,acrusher=bits=11:mode=log:aa=1:mix=0.25,volume=4dB[al];"
        "[1:a]atrim=0.0:2.10,asetpts=PTS-STARTPTS,highpass=f=600,lowpass=f=3600,volume=-4dB[st];"
        "[al][st]amix=inputs=2:duration=shortest:normalize=0,"
        "aecho=0.85:0.75:95|195|310:0.38|0.24|0.14,"
        "afade=t=in:st=0:d=0.03,afade=t=out:st=1.65:d=0.45,"
        "alimiter=limit=0.92:attack=2:release=40:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("pa_siren", [raw_path("3411"), raw_path("2118")], fc_siren)))

    # Sonic Strobe Flare Ignite & Scorching Magnesium Hiss (sparkler flare 1278 + high-pressure steam hiss 0228 + electric crack 0952)
    fc_flare = (
        "[0:a]atrim=2.76:3.18,asetpts=PTS-STARTPTS,highpass=f=700,volume=11dB[pop];"
        "[1:a]atrim=0.70:2.00,asetpts=PTS-STARTPTS,highpass=f=1200,volume=14dB,adelay=30|30,afade=t=out:st=0.95:d=0.35[spk];"
        "[2:a]atrim=0.10:1.45,asetpts=PTS-STARTPTS,highpass=f=1600,volume=5dB,adelay=40|40,afade=t=out:st=0.90:d=0.42[hs];"
        "[pop][spk][hs]amix=inputs=3:duration=longest:normalize=0,"
        "aecho=0.85:0.75:55|120:0.25|0.14,"
        "alimiter=limit=0.93:attack=1:release=35:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("flare_stun", [raw_path("0952"), raw_path("1278"), raw_path("0228")], fc_flare)))

    # Rusted Wheelchair Squeak (creaking metal 0616 pitched up slightly + rusty wood/floor squeak 0518)
    fc_wc = (
        "[0:a]atrim=4.30:4.85,asetpts=PTS-STARTPTS,asetrate=44100*1.38,aresample=44100,highpass=f=500,volume=17dB,afade=t=out:st=0.30:d=0.14[a];"
        "[1:a]atrim=1.65:2.22,asetpts=PTS-STARTPTS,asetrate=44100*1.28,aresample=44100,highpass=f=420,volume=14dB,afade=t=out:st=0.36:d=0.15[b];"
        "[a][b]amix=inputs=2:duration=longest:normalize=0,"
        "aecho=0.85:0.75:48|98:0.22|0.12,"
        "alimiter=limit=0.88:attack=2:release=30:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("wheelchair_squeak", [raw_path("0616"), raw_path("0518")], fc_wc)))

    # =========================================================================
    # 5. HUMAN BODY: REAL CINEMA HEARTBEAT + TENSE BREATHING
    # =========================================================================
    # Heartbeat (real studio heartbeat 0243 + 0244 layered deep & claustrophobic!)
    fc_hb = (
        "[0:a]atrim=0.04:0.46,asetpts=PTS-STARTPTS,asetrate=44100*0.88,aresample=44100,lowpass=f=240,volume=5dB,"
        "afade=t=in:st=0:d=0.008,afade=t=out:st=0.34:d=0.10,"
        "alimiter=limit=0.92:attack=2:release=35:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("heartbeat", [raw_path("0243")], fc_hb)))

    # Player Tense Breath Hold Inhale (2195 slow tense inhale)
    fc_bin = (
        "[0:a]atrim=0.18:0.92,asetpts=PTS-STARTPTS,highpass=f=180,lowpass=f=3600,volume=10dB,"
        "afade=t=in:st=0:d=0.06,afade=t=out:st=0.58:d=0.16,"
        "alimiter=limit=0.80:attack=4:release=35:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("breath_hold_in", [raw_path("2195")], fc_bin)))

    # Player Ragged Shaky Exhale (1103 breathless man exhale)
    fc_bout = (
        "[0:a]atrim=0.15:0.95,asetpts=PTS-STARTPTS,highpass=f=160,lowpass=f=3800,volume=14dB,"
        "afade=t=in:st=0:d=0.04,afade=t=out:st=0.60:d=0.20,"
        "alimiter=limit=0.82:attack=4:release=35:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("breath_release", [raw_path("1103")], fc_bout)))

    # =========================================================================
    # 6. MONSTER (LISTENER-07) — WET, ORGANIC, BONE-CHILLING HORROR!
    # =========================================================================
    # Monster Heavy Wet Steps + Rusted Iron Shackle Clink (3 variations!)
    mstep_specs = [
        ("monster_step",   "0165", 1.08, "0359", 1.02, 0.58),
        ("monster_step_1", "0165", 1.70, "0619", 0.20, 0.54),
        ("monster_step_2", "0165", 2.34, "0359", 2.18, 0.62),
    ]
    for nm, s_st, t1, s_ch, t2, r_st in mstep_specs:
        fc = (
            f"[0:a]atrim={t1:.2f}:{t1+0.26:.2f},asetpts=PTS-STARTPTS,"
            f"asetrate=44100*{r_st:.2f},aresample=44100,"
            f"lowpass=f=900,equalizer=f=75:t=q:w=1.0:g=7.0,volume=14dB,afade=t=out:st=0.30:d=0.14[thud];"
            f"[1:a]atrim={t2:.2f}:{t2+0.34:.2f},asetpts=PTS-STARTPTS,"
            f"highpass=f=1200,volume=8dB,adelay=45|45,afade=t=out:st=0.20:d=0.14[chain];"
            f"[2:a]atrim=0.08:0.26,asetpts=PTS-STARTPTS,"
            f"asetrate=44100*0.75,aresample=44100,bandpass=f=650:w=900,volume=2dB,adelay=20|20,afade=t=out:st=0.14:d=0.08[wet];"
            f"[thud][chain][wet]amix=inputs=3:duration=longest:normalize=0,"
            f"aecho=0.85:0.75:58|122:0.26|0.14,"
            f"alimiter=limit=0.92:attack=2:release=40:level=disabled[out]"
        )
        jobs.append((build_sfx_exact, (nm, [raw_path(s_st), raw_path(s_ch), raw_path("1529")], fc)))

    # Monster Idle Bone-Jaw Clicking (real bone cracking 0596 + 1408 in a dark tiled corridor!)
    fc_mclick = (
        "[0:a]atrim=3.83:4.02,asetpts=PTS-STARTPTS,asetrate=44100*1.12,aresample=44100,highpass=f=450,volume=8dB[c1];"
        "[0:a]atrim=5.48:5.64,asetpts=PTS-STARTPTS,asetrate=44100*0.95,aresample=44100,highpass=f=450,volume=8dB,adelay=110|110[c2];"
        "[1:a]atrim=0.23:0.42,asetpts=PTS-STARTPTS,asetrate=44100*1.18,aresample=44100,highpass=f=450,volume=10dB,adelay=210|210[c3];"
        "[0:a]atrim=6.93:7.12,asetpts=PTS-STARTPTS,asetrate=44100*0.88,aresample=44100,highpass=f=450,volume=7dB,adelay=320|320[c4];"
        "[c1][c2][c3][c4]amix=inputs=4:duration=longest:normalize=0,"
        "aecho=0.85:0.75:55|118|210:0.35|0.22|0.12,"
        "afade=t=out:st=0.58:d=0.18,"
        "alimiter=limit=0.90:attack=1:release=30:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("monster_click_idle", [raw_path("0596"), raw_path("1408")], fc_mclick)))

    # Monster Alert Rapid Jaw Chatter + Sharp Predatory Hiss (bone cracks 0596 + barn owl hiss 1400!)
    fc_mchat = (
        "[0:a]atrim=3.83:3.97,asetpts=PTS-STARTPTS,asetrate=44100*1.25,aresample=44100,volume=8dB[c1];"
        "[0:a]atrim=6.93:7.07,asetpts=PTS-STARTPTS,asetrate=44100*1.10,aresample=44100,volume=8dB,adelay=65|65[c2];"
        "[0:a]atrim=3.83:3.97,asetpts=PTS-STARTPTS,asetrate=44100*1.32,aresample=44100,volume=9dB,adelay=125|125[c3];"
        "[0:a]atrim=5.48:5.62,asetpts=PTS-STARTPTS,asetrate=44100*1.15,aresample=44100,volume=8dB,adelay=195|195[c4];"
        "[0:a]atrim=6.93:7.07,asetpts=PTS-STARTPTS,asetrate=44100*1.28,aresample=44100,volume=8dB,adelay=255|255[c5];"
        "[1:a]atrim=0.45:0.95,asetpts=PTS-STARTPTS,asetrate=44100*0.72,aresample=44100,highpass=f=600,volume=6dB,adelay=90|90,afade=t=in:st=0:d=0.05,afade=t=out:st=0.42:d=0.22[hiss];"
        "[c1][c2][c3][c4][c5][hiss]amix=inputs=6:duration=longest:normalize=0,"
        "aecho=0.85:0.75:48|105:0.30|0.16,"
        "alimiter=limit=0.92:attack=1:release=30:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("monster_chatter", [raw_path("0596"), raw_path("1400")], fc_mchat)))

    # Specimen-07 Biological Echolocation Click-Burst (deep echoing bone clicks + ghostly warped sonar resonance!)
    fc_echo = (
        "[0:a]atrim=3.83:3.99,asetpts=PTS-STARTPTS,asetrate=44100*1.38,aresample=44100,volume=9dB[k1];"
        "[0:a]atrim=6.93:7.09,asetpts=PTS-STARTPTS,asetrate=44100*1.52,aresample=44100,volume=9dB,adelay=85|85[k2];"
        "[0:a]atrim=3.83:3.99,asetpts=PTS-STARTPTS,asetrate=44100*1.26,aresample=44100,volume=10dB,adelay=160|160[k3];"
        "[0:a]atrim=5.48:5.64,asetpts=PTS-STARTPTS,asetrate=44100*1.44,aresample=44100,volume=8dB,adelay=245|245[k4];"
        "[1:a]atrim=0.0:0.42,asetpts=PTS-STARTPTS,asetrate=44100*1.45,aresample=44100,bandpass=f=1850:w=900,volume=7dB,adelay=40|40,afade=t=in:st=0:d=0.02,afade=t=out:st=0.16:d=0.14[sn];"
        "[k1][k2][k3][k4][sn]amix=inputs=5:duration=longest:normalize=0,"
        "aecho=0.82:0.80:72|155|265|390:0.44|0.32|0.22|0.12,"
        "afade=t=out:st=0.85:d=0.25,"
        "alimiter=limit=0.92:attack=1:release=35:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("echolocate_click", [raw_path("0596"), raw_path("1920")], fc_echo)))

    # Monster Wet Phlegmy Breath Rasp (heavy animal panting 1547 pitched down + low zombie wheeze 2106 + faint shackle 0619)
    fc_mbreath = (
        "[0:a]atrim=2.50:3.55,asetpts=PTS-STARTPTS,asetrate=44100*0.64,aresample=44100,highpass=f=90,lowpass=f=2800,volume=5dB,afade=t=in:st=0:d=0.08,afade=t=out:st=1.05:d=0.35[pant];"
        "[1:a]atrim=0.15:1.10,asetpts=PTS-STARTPTS,asetrate=44100*0.76,aresample=44100,lowpass=f=1800,volume=9dB,afade=t=in:st=0:d=0.10,afade=t=out:st=0.85:d=0.35[zmb];"
        "[2:a]atrim=0.20:0.55,asetpts=PTS-STARTPTS,highpass=f=1600,volume=2dB,adelay=540|540,afade=t=out:st=0.22:d=0.12[ch];"
        "[pant][zmb][ch]amix=inputs=3:duration=longest:normalize=0,"
        "aecho=0.85:0.75:55|115:0.25|0.14,"
        "alimiter=limit=0.90:attack=2:release=40:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("monster_breath_rasp", [raw_path("1547"), raw_path("2106"), raw_path("0619")], fc_mbreath)))

    # Monster Alert Snarl (real zombie growl 2107 + low animal grunt 0486 + predatory hiss 1400)
    fc_msnarl = (
        "[0:a]atrim=0.0:0.92,asetpts=PTS-STARTPTS,asetrate=44100*0.78,aresample=44100,volume=7dB,afade=t=in:st=0:d=0.03,afade=t=out:st=0.82:d=0.30[z];"
        "[1:a]atrim=2.10:3.10,asetpts=PTS-STARTPTS,asetrate=44100*0.82,aresample=44100,lowpass=f=1500,volume=8dB,afade=t=out:st=0.85:d=0.30[g];"
        "[2:a]atrim=0.38:1.15,asetpts=PTS-STARTPTS,asetrate=44100*0.66,aresample=44100,highpass=f=700,volume=3dB,adelay=80|80,afade=t=out:st=0.75:d=0.30[h];"
        "[z][g][h]amix=inputs=3:duration=longest:normalize=0,"
        "equalizer=f=120:t=q:w=1.2:g=5.0,aecho=0.85:0.75:62|135:0.28|0.16,"
        "alimiter=limit=0.93:attack=2:release=40:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("monster_snarl", [raw_path("2107"), raw_path("0486"), raw_path("1400")], fc_msnarl)))

    # Monster Chase Roar (pitched-down feral cat shriek 1881 + zombie growl 2112 + screaming rusted steel 0616!)
    fc_mroar = (
        "[0:a]atrim=0.04:1.10,asetpts=PTS-STARTPTS,asetrate=44100*0.60,aresample=44100,volume=11dB,afade=t=out:st=1.20:d=0.45[cat];"
        "[1:a]atrim=0.05:1.18,asetpts=PTS-STARTPTS,asetrate=44100*0.72,aresample=44100,volume=11dB,afade=t=out:st=1.15:d=0.42[zmb];"
        "[2:a]atrim=0.20:1.15,asetpts=PTS-STARTPTS,asetrate=44100*1.12,aresample=44100,highpass=f=700,volume=11dB,adelay=40|40,afade=t=out:st=0.65:d=0.28[met];"
        "[cat][zmb][met]amix=inputs=3:duration=longest:normalize=0,"
        "equalizer=f=95:t=q:w=1.1:g=6.0,aecho=0.85:0.78:75|165:0.35|0.20,"
        "alimiter=limit=0.94:attack=1:release=40:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("monster_roar", [raw_path("1881"), raw_path("2112"), raw_path("0616")], fc_mroar)))

    # Brutal Catch Slam (real punch/body impacts 0806 + 2460 + shovel slam 1084 + bone crack 0596 + steel door slam 0103!)
    fc_cslam = (
        "[0:a]atrim=1.08:1.45,asetpts=PTS-STARTPTS,asetrate=44100*0.74,aresample=44100,volume=12dB[p1];"
        "[1:a]atrim=6.88:7.35,asetpts=PTS-STARTPTS,asetrate=44100*0.66,aresample=44100,volume=18dB[p2];"
        "[2:a]atrim=3.83:4.10,asetpts=PTS-STARTPTS,asetrate=44100*0.85,aresample=44100,volume=10dB,adelay=15|15[bone];"
        "[3:a]atrim=0.0:0.90,asetpts=PTS-STARTPTS,asetrate=44100*0.82,aresample=44100,volume=12dB,adelay=20|20,afade=t=out:st=0.65:d=0.35[slam];"
        "[p1][p2][bone][slam]amix=inputs=4:duration=longest:normalize=0,"
        "equalizer=f=68:t=q:w=1.0:g=8.0,aecho=0.85:0.75:60|135:0.30|0.18,"
        "alimiter=limit=0.96:attack=1:release=40:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("catch_slam", [raw_path("0806"), raw_path("1084"), raw_path("0596"), raw_path("0103")], fc_cslam)))

    # Pure Nightmare Jumpscare Screech (feral shriek 1881 + distorted owl hiss 1400 + screaming rusted metal 0616 + zombie roar 2112 + sub slam 1501!)
    fc_js = (
        "[0:a]atrim=0.04:0.95,asetpts=PTS-STARTPTS,asetrate=44100*0.68,aresample=44100,volume=13dB[cat];"
        "[1:a]atrim=0.40:1.25,asetpts=PTS-STARTPTS,asetrate=44100*1.15,aresample=44100,highpass=f=900,volume=11dB[hiss];"
        "[2:a]atrim=0.18:1.05,asetpts=PTS-STARTPTS,asetrate=44100*1.45,aresample=44100,highpass=f=800,volume=15dB[met];"
        "[3:a]atrim=0.05:1.05,asetpts=PTS-STARTPTS,asetrate=44100*0.68,aresample=44100,volume=12dB[zmb];"
        "[4:a]atrim=0.13:0.65,asetpts=PTS-STARTPTS,asetrate=44100*0.58,aresample=44100,lowpass=f=350,volume=12dB[sub];"
        "[cat][hiss][met][zmb][sub]amix=inputs=5:duration=longest:normalize=0,"
        "acrusher=bits=9:mode=log:aa=1:mix=0.35,"
        "equalizer=f=75:t=q:w=1.0:g=6.0,equalizer=f=2400:t=q:w=1.2:g=4.0,"
        "afade=t=in:st=0:d=0.005,afade=t=out:st=0.82:d=0.28,"
        "alimiter=limit=0.96:attack=1:release=35:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("jumpscare_screech", [raw_path("1881"), raw_path("1400"), raw_path("0616"), raw_path("2112"), raw_path("1501")], fc_js)))

    # =========================================================================
    # 7. NEW 3D LIVING DAMP BUNKER MICRO-AMBIENCE (drips, pipe groans, distant metal, lamp buzz!)
    # =========================================================================
    drip_specs = [
        ("amb_drip_0", "1384", 0.14, 0.36, 1.00),
        ("amb_drip_1", "1384", 2.98, 0.36, 0.88),
        ("amb_drip_2", "1384", 5.84, 0.36, 1.14),
    ]
    for nm, sid, st, dur, rate in drip_specs:
        fc = (
            f"[0:a]atrim={st:.2f}:{st+dur:.2f},asetpts=PTS-STARTPTS,"
            f"asetrate=44100*{rate:.2f},aresample=44100,highpass=f=320,volume=6dB,"
            f"aecho=0.80:0.82:85|195|330:0.45|0.30|0.16,"
            f"afade=t=in:st=0:d=0.003,afade=t=out:st=0.45:d=0.22,"
            f"alimiter=limit=0.85:attack=2:release=30:level=disabled[out]"
        )
        jobs.append((build_sfx_exact, (nm, [raw_path(sid)], fc)))

    # Distant Rusty Pipe Groan / Building Settle (ultra-slow pitched rusted metal 0616 & 0304 in cavern reverb!)
    fc_pg0 = (
        "[0:a]atrim=0.18:1.15,asetpts=PTS-STARTPTS,asetrate=44100*0.32,aresample=44100,"
        "highpass=f=55,lowpass=f=1200,volume=18dB,"
        "aecho=0.80:0.85:110|245:0.42|0.24,"
        "afade=t=in:st=0:d=0.25,afade=t=out:st=2.20:d=0.80,"
        "alimiter=limit=0.84:attack=4:release=50:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("amb_pipe_groan_0", [raw_path("0616")], fc_pg0)))

    fc_pg1 = (
        "[0:a]atrim=0.0:1.15,asetpts=PTS-STARTPTS,asetrate=44100*0.36,aresample=44100,"
        "highpass=f=55,lowpass=f=1350,volume=18dB,"
        "aecho=0.80:0.85:125|265:0.40|0.22,"
        "afade=t=in:st=0:d=0.25,afade=t=out:st=2.10:d=0.85,"
        "alimiter=limit=0.84:attack=4:release=50:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("amb_pipe_groan_1", [raw_path("0304")], fc_pg1)))

    # Distant Unnerving Corridor Metal Clank / Chain Shift (makes player freeze!)
    fc_md0 = (
        "[0:a]atrim=0.98:1.65,asetpts=PTS-STARTPTS,asetrate=44100*0.74,aresample=44100,"
        "highpass=f=120,lowpass=f=1600,volume=11dB,"
        "aecho=0.75:0.85:130|280|430:0.48|0.32|0.18,"
        "afade=t=out:st=0.90:d=0.40,"
        "alimiter=limit=0.82:attack=3:release=40:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("amb_metal_distant_0", [raw_path("0773")], fc_md0)))

    fc_md1 = (
        "[0:a]atrim=2.04:2.62,asetpts=PTS-STARTPTS,asetrate=44100*0.80,aresample=44100,"
        "highpass=f=240,lowpass=f=2800,volume=14dB,"
        "aecho=0.75:0.85:120|260|410:0.48|0.32|0.18,"
        "afade=t=out:st=0.85:d=0.35,"
        "alimiter=limit=0.84:attack=3:release=40:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("amb_metal_distant_1", [raw_path("0619")], fc_md1)))

    # Fluorescent Tube Flicker Buzz & Electrical Crackle (2118 neon hum + 0952 spark flicker!)
    fc_lamp = (
        "[0:a]atrim=0.0:0.42,asetpts=PTS-STARTPTS,bandpass=f=150:w=220,volume=11dB,afade=t=in:st=0:d=0.01,afade=t=out:st=0.25:d=0.16[h];"
        "[1:a]atrim=5.40:5.72,asetpts=PTS-STARTPTS,highpass=f=1400,volume=13dB,afade=t=out:st=0.18:d=0.14[s];"
        "[h][s]amix=inputs=2:duration=longest:normalize=0,"
        "alimiter=limit=0.85:attack=2:release=25:level=disabled[out]"
    )
    jobs.append((build_sfx_exact, ("amb_lamp_buzz", [raw_path("2118"), raw_path("0952")], fc_lamp)))

    # =========================================================================
    # 8. SEAMLESS STEREO HORROR ATMOSPHERES:
    #    ambient_drone (22s quiet damp underground dread)
    #    menu_theme    (22s unsettling bowed-metal & cave void horror — ZERO cheesy bells!)
    #    chase_theme   (8s relentless pounding industrial horror panic!)
    # =========================================================================
    # A) QUIET, DAMP, OPPRESSIVE UNDERGROUND BUNKER AMBIENT (22s stereo seamless loop)
    fc_amb = (
        # Real subterranean cave damp air (2135, 24.5s)
        "[0:a]atrim=2.0:26.5,asetpts=PTS-STARTPTS,highpass=f=32,lowpass=f=1250,volume=11dB[cave];"
        # Real underground concrete garage/hallway room tone (0604, quiet section 15..39.5s)
        "[1:a]atrim=15.0:39.5,asetpts=PTS-STARTPTS,highpass=f=35,lowpass=f=380,volume=8dB[hall];"
        # Dying Soviet fluorescent neon ballast hum (2118 looped, very subtle & cold)
        "[2:a]aloop=loop=3:size=436149,atrim=0:24.5,asetpts=PTS-STARTPTS,bandpass=f=100:w=110,volume=-12dB,"
        "tremolo=f=0.18:d=0.35[neon];"
        # Deep subterranean concrete pressure rumble (0580 pitched way down 0.28x, lowpass 95Hz)
        "[3:a]atrim=4.6:13.0,asetpts=PTS-STARTPTS,asetrate=44100*0.28,aresample=44100,atrim=0:24.5,asetpts=PTS-STARTPTS,"
        "lowpass=f=95,volume=6dB,tremolo=f=0.12:d=0.45[sub];"
        "[cave][hall][neon][sub]amix=inputs=4:duration=shortest:normalize=0,"
        "stereotools=mlev=1.0:slev=1.25,"
        "equalizer=f=62:t=q:w=1.2:g=3.5,equalizer=f=2200:t=q:w=1.0:g=-4.0[raw]"
    )
    jobs.append((build_seamless_loop, ("ambient_drone", [raw_path("2135"), raw_path("0604"), raw_path("2118"), raw_path("0580")], fc_amb, 22.0, 2.5, 32000, 2)))

    # B) UNSETTLING DREAD-SOAKED MENU HORROR THEME (22s stereo seamless loop, FNAF 3 / Silent Hill vibe!)
    fc_menu = (
        # Damp subterranean cave void (2136)
        "[0:a]atrim=5.0:29.5,asetpts=PTS-STARTPTS,highpass=f=30,lowpass=f=1400,volume=13dB[void];"
        # Ultra-slow bowed rusted steel door (0616 at 0.22x -> terrifying hollow dark cello/metal swells!)
        "[1:a]atrim=0.20:7.50,asetpts=PTS-STARTPTS,asetrate=44100*0.22,aresample=44100,atrim=0:24.5,asetpts=PTS-STARTPTS,"
        "highpass=f=55,lowpass=f=950,volume=16dB,aecho=0.80:0.86:140|310:0.45|0.28,tremolo=f=0.14:d=0.55[bow1];"
        # Ultra-slow grinding steel gate (0303 looped & pitched 0.26x -> dissonant industrial dread!)
        "[2:a]aloop=loop=6:size=58653,atrim=0:6.8,asetpts=PTS-STARTPTS,asetrate=44100*0.26,aresample=44100,atrim=0:24.5,asetpts=PTS-STARTPTS,"
        "highpass=f=90,lowpass=f=1300,volume=11dB,aecho=0.78:0.85:185|370:0.42|0.25,tremolo=f=0.11:d=0.65[bow2];"
        # Heavy subterranean stone rumble sub-bed (0580 at 0.30x)
        "[3:a]atrim=4.6:13.0,asetpts=PTS-STARTPTS,asetrate=44100*0.30,aresample=44100,atrim=0:24.5,asetpts=PTS-STARTPTS,"
        "lowpass=f=110,volume=9dB,tremolo=f=0.22:d=0.40[sub];"
        # Faint distant echoing water drops in the dark (1384 sparse)
        "[4:a]atrim=0.0:20.0,asetpts=PTS-STARTPTS,apad=whole_dur=24.5,highpass=f=400,volume=-4dB,"
        "aecho=0.80:0.85:120|275:0.45|0.25[drips];"
        "[void][bow1][bow2][sub][drips]amix=inputs=5:duration=shortest:normalize=0,"
        "stereotools=mlev=1.0:slev=1.35,"
        "equalizer=f=58:t=q:w=1.0:g=4.0,volume=-1.5dB[raw]"
    )
    jobs.append((build_seamless_loop, ("menu_theme", [raw_path("2136"), raw_path("0616"), raw_path("0303"), raw_path("0580"), raw_path("1384")], fc_menu, 22.0, 2.5, 32000, 2)))

    # C) VISCERAL INDUSTRIAL PANIC CHASE LOOP (8.0s seamless stereo loop — pounding steel + shrieking metal + chains!)
    # 16 beats over 8.0s = 0.50s/beat (120 BPM heavy stomping) with frantic double-hits at +0.25s!
    fc_chase = (
        # Build a 0.50s heavy industrial stomp+double-kick cell from door slam 1501 + heavy punch 0806, then loop 20 times (10.0s)
        "[0:a]atrim=0.12:0.52,asetpts=PTS-STARTPTS,asetrate=44100*0.68,aresample=44100,apad=whole_dur=0.50,lowpass=f=420,volume=8dB[k1];"
        "[1:a]atrim=1.08:1.38,asetpts=PTS-STARTPTS,asetrate=44100*0.80,aresample=44100,adelay=250|250,apad=whole_dur=0.50,lowpass=f=650,volume=7dB[k2];"
        "[k1][k2]amix=inputs=2:duration=shortest:normalize=0,aloop=loop=20:size=22050,atrim=0:9.5,asetpts=PTS-STARTPTS,"
        "equalizer=f=65:t=q:w=1.0:g=6.0[drums];"
        # Screaming overdriven bowed rusty metal door (0616) — dissonant Outlast/Silent Hill screech!
        "[2:a]atrim=0.18:10.0,asetpts=PTS-STARTPTS,atrim=0:9.5,asetpts=PTS-STARTPTS,"
        "highpass=f=240,acrusher=bits=10:mode=log:aa=1:mix=0.30,volume=15dB,"
        "tremolo=f=4.0:d=0.45,aecho=0.80:0.75:65|140:0.32|0.18[screech];"
        # Rattling heavy chains + overloaded buzzing neon transformer (0359 + 2118)
        "[3:a]aloop=loop=3:size=187866,atrim=0:9.5,asetpts=PTS-STARTPTS,highpass=f=900,volume=12dB[chains];"
        "[4:a]atrim=0:9.5,asetpts=PTS-STARTPTS,asetrate=44100*0.62,aresample=44100,atrim=0:9.5,asetpts=PTS-STARTPTS,"
        "lowpass=f=320,acrusher=bits=9:mode=log:aa=1:mix=0.35,volume=4dB,tremolo=f=2.0:d=0.55[subbuzz];"
        "[drums][screech][chains][subbuzz]amix=inputs=4:duration=shortest:normalize=0,"
        "stereotools=mlev=1.0:slev=1.30,volume=-1.0dB[raw]"
    )
    jobs.append((build_seamless_loop, ("chase_theme", [raw_path("1501"), raw_path("0806"), raw_path("0616"), raw_path("0359"), raw_path("2118")], fc_chase, 8.0, 1.5, 32000, 2)))

    print(f"Mastering {len(jobs)} real-foley horror WAV clips into {OUT_DIR}...")
    ok_cnt = 0
    fails = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as ex:
        futs = [ex.submit(fn, *args) for fn, args in jobs]
        for fut in concurrent.futures.as_completed(futs):
            nm, ok, info = fut.result()
            if ok:
                ok_cnt += 1
            else:
                fails.append((nm, info))
                print(f"  FAIL {nm}: {info}")

    total_bytes = sum(
        os.path.getsize(os.path.join(OUT_DIR, f))
        for f in os.listdir(OUT_DIR) if f.endswith(".wav")
    )
    print(f"DONE: {ok_cnt}/{len(jobs)} clips mastered ({total_bytes / (1024*1024):.2f} MB total)")
    return 0 if not fails else 1


if __name__ == "__main__":
    sys.exit(main())
