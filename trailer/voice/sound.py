"""Guide track made only with the in-game wav files. No dialogue or TTS."""
import wave
from functools import lru_cache
from pathlib import Path

import numpy as np

from lines import SCENES

RATE = 48000
PAD = 3
AUDIO = Path(__file__).resolve().parents[2] / 'game/assets/audio'


@lru_cache(None)
def load(name, speed):
    with wave.open(str(AUDIO / (name + '.wav'))) as file:
        data = np.frombuffer(file.readframes(file.getnframes()), dtype='<i2').astype(float).reshape(-1, file.getnchannels())
        ramp = np.arange(0, len(data) - 1, file.getframerate() * speed / RATE)
        stereo = np.column_stack([np.interp(ramp, np.arange(len(data)), data[:, j % data.shape[1]]) for j in range(2)])
        return stereo / max(1, abs(stereo).max())


def guide(n):
    sc = SCENES[n-1]
    result = np.zeros(((sc.length + PAD) * RATE, 2))

    def hit(t, name, peak, pan=0, speed=1, end=None):
        idx = round((t+PAD)*RATE)
        limit = round((PAD + (end if end is not None else sc.endcard)) * RATE)
        audio = load(name, speed)[:max(0, limit-idx)] * (10 ** (peak/20)) * np.sqrt([1-pan, 1+pan])
        fade = min(len(audio) // 2, int(0.035*RATE))
        if fade:
            audio[-fade:] *= np.linspace(1,0,fade)[:,None]
        result[idx:idx+len(audio)] += audio

    def steps(when, peak, side=0):
        for j,t in enumerate(when):
            hit(t, ['monster_step','monster_step_1','monster_step_2'][j%3], peak+min(8,j*1.15), side)

    def attack(t):
        hit(t, 'flashlight_click', -19, 0, .72)
        hit(t+.15, 'jumpscare_screech', -12, 0, .91)
        hit(t+.64, 'catch_slam', -7)

    for t in [-3,-2,-1]:
        hit(t+.02,'ui_click',-24,0,1.15)
    hit(3.83 if n == 4 else 0, 'ambient_drone', -21, 0, 1.0)
    if n == 1:
        hit(0, 'monster_breath_rasp', -11, -.25)
        steps([.11,.89,1.49], -15, -.2)
        hit(2.02,'monster_click_idle',-14,.25)
        for j in range(5):
            hit(3.03 + .7*j, 'monster_step_2', -15-1.6*j, .15)
        hit(7.22, 'monster_chatter', -13, .28)
        steps([7.79, 8.31, 8.87], -19)
        result[round((PAD+9.45)*RATE):round((PAD+9.5)*RATE)] *= np.linspace(1,0,2400)[:,None]
        result[round((PAD+9.5)*RATE):round((PAD+10)*RATE)] = 0
        hit(10.11, 'monster_breath_rasp', -19, .05)
        hit(11.26, 'locker_clang', -9, -.12, .73)
        attack(352/30)
    if n == 2:
        hit(.08,'amb_metal_distant_0',-16)
        for j in range(2):
            hit(.5+.72*j,'step_tile_'+str(j+1),-16)
        hit(3.25,'amb_drip_0',-20,-.45)
        hit(7.48,'monster_snarl',-13,-.44)
        steps([7.79,8.15,8.54,8.93,9.29],-20,-.35)
        for t in [9.91,10.74,11.49,12.15]:
            hit(t, 'heartbeat', -16)
    if n == 3:
        hit(.16, 'amb_lamp_buzz', -25)
        for t in [.1,1.31,2.54,3.26]:
            hit(t,'step_crouch',-20,-.27)
        hit(5.24,'step_tile',-19,.32)
        hit(5.55,'glass_crunch',-10)
        hit(6.07,'bottle_shatter',-16,.21)
        hit(7.33,'monster_click_idle',-13,-.17)
        hit(8.12,'monster_snarl',-14)
        steps([8.24,8.61,8.99,9.33,9.66,9.97,10.30,10.59],-20)
        attack(10.80)
    if n == 4:
        hit(1.72,'ui_click',-20)
        hit(3.74,'ui_click',-12)
        hit(4.09,'amb_drip_2',-20)
        for t in [4.33,5.51,6.71,7.99]:
            hit(t,'step_crouch',-18,.15)
        hit(7.67,'monster_breath_rasp',-16,.3)
        hit(9.16,'monster_chatter',-12,.17)
        steps([9.71,10.19,10.71,11.02,11.38],-19)
        attack(349/30)
    return result


def write_audio(path):
    x = np.concatenate([guide(i) for i in range(1, 5)])
    with wave.open(str(path),'wb') as file:
        file.setparams((2,2,RATE,len(x),'NONE','not compressed'))
        file.writeframes((x * (29204/max(.001,abs(x).max()))).astype('<i2').tobytes())
