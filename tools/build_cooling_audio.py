"""Loopable fan with blade harmonics, and a one-shot pressure release."""
from pathlib import Path
import wave
import numpy as np

out = Path(__file__).resolve().parents[1] / "game/assets/audio"
rate = 24000
t = np.arange(rate * 2) / rate
rng = np.random.default_rng(7)
air = rng.normal(size=t.size)
low = np.convolve(air, np.hanning(32) / 16, "same")
rotor = 2*np.pi*73*t + .22*np.sin(np.pi*t)
fan = low + .18*np.sin(rotor) + .07*np.sin(3*rotor) + .03*np.sin(7*rotor)
valve = (air-low)*np.minimum(1,t*140)*np.exp(-3.2*t)
valve += .21*np.sin(2*np.pi*(1150*t-190*t*t))*np.exp(-6*t)
valve += .38*fan*np.minimum(1,t*6)*np.minimum(1,(2-t)*1.8)
for name, signal in [("fan_loop", fan), ("pressure_release", valve)]:
    with wave.open(str(out / (name+".wav")), "wb") as wav:
        wav.setparams((1,2,rate,0,"NONE",""))
        wav.writeframes((signal * (31000 / np.max(np.abs(signal)))).astype("<i2").tobytes())
