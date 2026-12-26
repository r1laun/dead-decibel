"""Vertical rehearsal monitor. Each scene starts its own clock after three clicks."""
from functools import lru_cache
import math
import os
from pathlib import Path
import subprocess
import sys
from PIL import Image, ImageDraw, ImageFont
from lines import SCENES
from sound import PAD, write_audio

ROOT = Path(__file__).resolve().parents[2]
FRAMES = Path(os.getenv('DD_FRAMES', f'/tmp/dd-lines-{os.getuid()}'))
OUT = ROOT / 'output'
OUT.mkdir(exist_ok=True)
FPS = 30
BG, WHITE, DIM, MUTED, RULE = '#0D1513', '#FBF9EE', '#CDD8D1', '#9DACAB', '#304139'
COL = [WHITE, '#83F2B6', '#FFB268']
FONT = ['IBMPlexSans-Regular', 'IBMPlexSans-SemiBold', 'IBMPlexMono-SemiBold', 'Oswald-Variable']


@lru_cache(None)
def font(which, size):
    f = ImageFont.truetype(str(ROOT / 'game/assets/fonts' / (FONT[which] + '.ttf')), size)
    if which == 3:
        f.set_variation_by_axes([580])
    return f


@lru_cache(None)
def lines(text, size, width, face):
    f = font(face, size)
    words = text.split()
    # Balance the line widths, avoiding a trailing one-word line.
    dp = [(0, [])]
    for i in range(1, len(words)+1):
        choices = []
        for j in range(i):
            row = ' '.join(words[j:i])
            w = f.getlength(row)
            if w <= width:
                cost = dp[j][0] + (width-w)**2 + (width*.5 if words[i-1].lower() in ('у','в','я','с','не','на','ты','он','и') else 0)**2
                choices.append((cost, dp[j][1]+[row]))
        dp.append(min(choices))
    return dp[-1][1]


def shot(n, frame):
    if n == 3 and 158 <= frame < 202:
        n = 5
    frame = max(0,min(frame,[0,373,374,344,369,214][n]))
    with Image.open(FRAMES / f'{n}-{frame:04d}.jpg') as source:
        if n == 4 and frame < 115:
            # Crop only the existing co-op tab during the opening conversation.
            w = round(846 - 385 * min(1,max(0,(frame-42)/26)))
            h = round(w*9/16)
            source = source.crop((1235-w,44,1235,44+h))
        return source.resize((1080,608), Image.Resampling.BILINEAR)


def screen(n, frame):
    sc = SCENES[n-1]
    t = frame / FPS
    image = Image.new('RGB',(1080,1920),BG)
    draw = ImageDraw.Draw(image)

    def text(x,y,s,size,color=WHITE,face=1,anchor='lm'):
        f = font(face,size)
        bb = draw.textbbox((x,y),s,font=f,anchor=anchor)
        assert min(bb[:2]) >= 0 and bb[2] <= 1080 and bb[3] <= 1920, (s, bb)
        draw.text((x,y),s,font=f,fill=color,anchor=anchor)

    def block(y,s,size,maxh,color=WHITE,face=1):
        while True:
            rows = lines(s,size,958,face)
            leading = round(size*1.14)
            if leading * len(rows) <= maxh: break
            size -= 2
        for j,row in enumerate(rows):
            text(540,round(y+(j-(len(rows)-1)*.5)*leading),row,size,color,face,'mm')

    def rule(y):
        draw.line((58,y,1022,y),RULE,3)

    text(58,96,f'{n:02d} / 04',34,MUTED,2)
    text(245,92,sc.title.upper(),48,WHITE,3)
    clock = f'{max(0,frame)//30:02d},{max(0,frame)%30//3} С'
    text(1020,96,'РЕПЕТИЦИЯ' if frame < 0 else clock,33,DIM,2,'rm')
    rule(157)
    image.paste(shot(n,frame),(0,650))
    cue_id = next((i for i,q in enumerate(sc.cues) if t < q.end), len(sc.cues))
    q = sc.cues[cue_id] if cue_id < len(sc.cues) else None
    active = q and t >= q.start
    color = COL[q.role] if q else MUTED
    if q:
        text(58,230,f'ИГРОК {q.role}',45,color,2)
        text(1020,230,q.mood.upper(),36,DIM,2,'rm')
        block(414,q.text,91,264,WHITE if active else '#A6B5AE')
        if active:
            status = 'ГОВОРИ'
            pct = (t-q.start)/(q.end-q.start)
        else:
            gap = q.start-t
            status = ('ТИШИНА' if n == 1 and t >= 9.5 and t < 10
                      else 'ВДОХ' if n == 1 and 6.2 <= t < 6.5
                      else f'ЧЕРЕЗ {math.ceil(gap*10-1e-5)/10:.1f} С'.replace('.',','))
            pct = 1 - min(1,gap/3)
        if t < 0:
            status = f'ДО СЦЕНЫ   {math.ceil(-t)}'
            pct = 1 + t/PAD
        text(58,593,status,32,color if active else DIM,2)
        draw.rectangle((400,588,1020,598),RULE)
        if pct > 0:
            draw.rectangle((400,588,400+round(620*pct),598),color if active else MUTED)
        if active and q.split:
            beat = 400+round(620*(q.split-q.start)/(q.end-q.start))
            draw.line((beat,578,beat,608),WHITE,3)
    else:
        text(58,230,'ПАУЗА',41,DIM,2)
        block(425,'Конец сцены' if t >= sc.endcard else 'Реплик больше нет',82,280)
    # Next cue stays readable while the actor is still finishing the current one.
    nxt = sc.cues[cue_id+1] if cue_id+1 < len(sc.cues) else None
    if q and nxt:
        text(58,1345,'ДАЛЬШЕ',34,MUTED,2)
        text(1020,1345,f'ИГРОК {nxt.role}    /    {nxt.start:g} С'.replace('.',','),34,COL[nxt.role],2,'rm')
        block(1496,nxt.text,57,194,DIM)
    elif q:
        text(58,1345,'ПОСЛЕДНЯЯ РЕПЛИКА',34,color,2)
        block(1490,q.direction,46,200,DIM,0)
    else:
        text(58,1345,'ДАЛЬШЕ' if n < 4 else 'ЗАПИСЬ',34,MUTED,2)
        block(1480,SCENES[n].title if n < 4 else 'Оставь секунду тишины в конце.',58,195,DIM)
    rule(1655)
    x0 = 58
    for role in [1,2]:
        y = 1716 + 68*(role-1)
        text(x0,y,f'ИГРОК {role}',29,COL[role],2)
        draw.rectangle((236,y-6,1020,y+6),RULE)
        for cue in sc.cues:
            if cue.role == role:
                draw.rectangle((236+round(784*cue.start/sc.length),y-10,236+round(784*cue.end/sc.length),y+10),COL[role])
    mark = 236 + round(784*max(t,0)/sc.length)
    draw.line((mark,1684,mark,1811), WHITE,5)
    return image


def export():
    wav = FRAMES / 'rehearsal.wav'
    write_audio(wav)
    path = OUT / 'Dead-Decibel-Rehearsal.mp4'
    filt = 'aresample=192000,lowpass=frequency=15500,volume=11.1dB,alimiter=limit=0.66:attack=3:release=70:level=0:latency=1,volume=0.4dB'
    args = ['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s','1080x1920','-r','30','-i','pipe:0',
            '-i',str(wav),'-c:v','libx264','-preset','veryfast','-crf','17','-pix_fmt','yuv420p',
            '-vf','scale=out_color_matrix=bt709','-colorspace','bt709','-color_trc','bt709','-color_primaries','bt709',
            '-af',filt,'-ar','48000','-c:a','aac','-b:a','224k','-movflags','+faststart',str(path)]
    with subprocess.Popen(args,stdin=subprocess.PIPE) as pipe:
        for number,scene in enumerate(SCENES,1):
            print(number,scene.title,flush=True)
            for j in range(-PAD*FPS,scene.length*FPS):
                pipe.stdin.write(screen(number,j).tobytes())
        pipe.stdin.close()
        if pipe.wait():
            raise SystemExit(pipe.returncode)


if __name__ == '__main__':
    if 'proof' in sys.argv:
        dest = ROOT/'tmp/pdfs'
        dest.mkdir(parents=True,exist_ok=True)
        for n,seconds in enumerate([[-2,0.6,4,6.3,6.7,9.6,10.2,12.3], [0,4,6,8.6,9.6,11,12,14], [1,3.7,5.6,6.6,8.8,9.3,10.5,11.7], [0.4,2.4,5,8.6,10,11.4,12.7,14.5]],1):
            sheet = Image.new('RGB',(4*328,2*584),'#425348')
            for i,sec in enumerate(seconds):
                sheet.paste(screen(n,round(sec*30)).resize((324,576)),((i%4)*328,(i//4)*584))
            sheet.save(dest/f'proof{n}.jpg',quality=95)
    else:
        export()
