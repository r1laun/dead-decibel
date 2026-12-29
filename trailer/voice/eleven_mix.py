"""Edit the two downloaded takes per speaker. No network or billing calls."""
import math
import os
from pathlib import Path
import re
import subprocess as sp
import wave

import numpy as np
from lines import SCENES
from sound import guide, load, RATE, PAD

ROOT = Path(__file__).resolve().parents[2]
EN = os.environ.get('DD_LANG') == 'en'
OUT = ROOT / 'output' / ('ElevenLabs-EN' if EN else 'ElevenLabs')
WORK = Path(os.environ.get('DD_FRAMES', '/tmp/dd-%s-%s' % ('en' if EN else 'voice',os.getuid())))
WORK.mkdir(parents=True, exist_ok=True)
NAMES = ['', '01-Locker', '02-Airlock', '03-Glass', '04-WiFi']
# source, start/end in take, placement in scene, tempo, relative dB
CUTS = [
    [('mark2', 0,3.09,0.05,1,-2), ('mark2',3.31,4.87,3.50,1,-2),
     ('lev2',0.05,1.58,5.85,1,2), ('mark2',5.32,6.63,9.99,1,-1),
     ('mark2',6.70,8.15,11.29,1,1.5)],
    [('lev2',2.72,7.63,3.15,1.055,1), ('lev2',8.51,10.07,9.25,1.04,1),
     ('mark1',11.8,14.41,10.61,1.01,0)],
    [('mark2',11.92,15.90,0.01,1.05,-1), ('lev2',10.80,13.1,3.57,1.08,0),
     ('lev2',13.79,15.53,8.64,1.01,1)],
    [('mark1',20.15,22.25,0.01,1.12,0), ('lev2',16.31,19.29,1.68,1.13,0),
     ('mark1',22.74,24.16,8.05,1.025,2), ('lev2',19.78,24.11,9.23,1.14,1)]]

if EN:
    CUTS = [
        [('mark2',.10,3.67,.01,1.07,-2), ('mark2',4.06,5.55,3.68,1,-2),
         ('lev2',0,1.52,5.76,1,2), ('mark2',6.58,7.96,9.98,1,-1),
         ('mark1',8.75,10.91,11.43,1,1.5)],
        [('lev2',3.55,8.82,3.06,1.10,1), ('lev2',9.45,11.34,9.00,1.08,1),
         ('mark1',11.85,13.42,10.85,1,0)],
        [('mark2',12.84,16.39,.015,1.03,-1), ('lev2',12.01,14.25,3.42,1.055,0),
         ('lev2',14.97,16.63,8.65,1,1)],
        [('mark2',17.16,19.27,0.01,1.07,0), ('lev2',17.33,19.61,1.86,1.05,0),
         ('mark1',21.55,23.32,7.95,1.07,2), ('lev2',20.22,24.42,9.10,1.085,1)]]

def sec(t):
    return round(t*RATE)


def raw(args):
    return np.frombuffer(sp.check_output(['ffmpeg','-nostdin','-loglevel','error',*args,
        '-ar','48000','-ac','1','-f','f32le','-']), '<f4').astype('float64')


def save(f,x):
    with wave.open(str(f),'wb') as w:
        w.setparams((x.shape[1] if x.ndim > 1 else 1, 2, RATE, 0, 'NONE', ''))
        w.writeframes((x.clip(-1,1)*32766).astype('<i2').tobytes())


def cut(r, i, c):
    voice, a,b,start,tempo,db = c
    y = raw(['-i',str(OUT/'takes'/(voice+'.mp3')),'-ss',str(a),'-t',str(b-a)])
    # Preserve the three dry attacks while shortening the pauses between them.
    if not EN and r==2 and i==2:
        y=np.concatenate((y[:sec(.69)],y[sec(.91):sec(1.57)],y[sec(1.75):]))
    if not EN and r==4 and i==3:
        y=np.r_[y[:sec(2.25)],y[sec(2.38):]]
    save(WORK/'cut.wav',y)
    y=raw(['-i',str(WORK/'cut.wav'),'-af',f'highpass=f=85,atempo={tempo}'])
    y*=10**((-19+db)/20)/max(np.mean(y*y)**.5,.0001)
    y[:480]*=np.linspace(0,1,480)
    y[-1440:]*=np.linspace(1,0,1440)
    return y


def master(dst, x, target=-14):
    # Match integrated loudness of each finished file, including codec changes.
    save(WORK/'temp.wav',x * (.89/np.max(abs(x))))
    gain = 0.
    for k in range(4):
        args = ['ffmpeg','-v','error','-y','-i',str(WORK/'temp.wav'),
                '-af',f'aresample=192000,volume={gain}dB,alimiter=limit=0.71:attack=4:release=75:level=0:latency=1,aresample=48000']
        if dst.suffix == '.mp3':
            args.extend(['-c:a','libmp3lame','-b:a','192k'])
        sp.run([*args,str(dst)],check=True)
        log=sp.run(['ffmpeg','-nostats','-i',str(dst),'-af','ebur128=peak=true','-f','null','-'],capture_output=True,text=True,check=True).stderr
        lufs=float(re.findall(r'I:\s*(-?[0-9.]+) LUFS', log)[-1])
        if abs(target-lufs)<.15: break
        gain += (target-lufs)*(1.0 if k==0 else 1.15)
    print(dst.name,lufs,flush=True)


def main():
    short=[]
    mp3 = OUT/'MP3'
    mp3.mkdir(exist_ok=True)
    for n, (sc, edits) in enumerate(zip(SCENES,CUTS),1):
        assert len(sc.cues)==len(edits)
        vocals=np.zeros((sec(sc.length),2))
        mic=np.zeros(sec(sc.length))
        voices=[np.zeros(sec(sc.length)) for r in range(2)]
        for j,(q,c) in enumerate(zip(sc.cues,edits)):
            y=cut(n,j,c)
            a=sec(c[3])
            # One very brief scream cut at the locker hit.
            if n==1 and j==4:
                y=y[:sec(sc.endcard-c[3])]
                y[-288:]*=np.linspace(1,0,288)
            b=a+len(y)
            assert b<len(mic)
            voices[q.role-1][a:b]+=y
            short.append(np.r_[y, np.zeros(sec(.48 if j == len(edits)-1 else .23))])
            # Feed only the local player's voice to AcousticBus.
            local=(q.role==(2 if n==1 else 1))
            if local: mic[a:b]+=y*(.32 if (n,j) in [(1,2),(4,2)] else .037)
            pan=0 if local else (-.15 if n==2 else .16)
            if not local and n!=4:
                save(WORK/'radio.wav',np.tanh(y*1.4)/1.4)
                y=raw(['-i',str(WORK/'radio.wav'),'-af','highpass=f=180,lowpass=f=3880,aresample=8000,aresample=48000'])[:len(y)]
                for d,f in [(.025,.10),(.061,.07),(.091,.045)]:
                    vocals[a+sec(d):a+len(y)+sec(d)]+=y[:,None]*f
            vocals[a:a+len(y)]+=y[:,None]*np.sqrt([1-pan,1+pan])
        mic.astype('<f4').tofile(WORK/f'mic{n}.f32')
        # Master isolated speech and the preview with the in-game action.
        master(mp3/(NAMES[n]+'.mp3'),sum(voices),-16)
        fx=guide(n)[sec(PAD):]
        if EN and n==4:
            # Keep the last two words clear over the jump scare.
            fx *= np.interp(np.arange(len(fx))/RATE, [11.6,11.8,12.83,12.99],
                            [1.,.52,.52,1.])[:,None]
        # Retain the cut to silence, bring back the low room tone under the final still.
        if n!=1:
            k=sec(sc.endcard)
            ambience=load('ambient_drone',1)[k:k+len(fx)-k]
            fx[k:]+=ambience*np.linspace(.056,0,len(ambience))[:,None]
        mix=vocals+fx*.88
        master(WORK/(NAMES[n]+'.wav'),mix)
    master(OUT/'Dead-Decibel-Dialogues.mp3',np.concatenate(short),-16)


if __name__ == '__main__':
    main()
