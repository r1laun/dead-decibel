"""Internal voice previews, composited from Godot takes at 30 fps."""
import math
from functools import lru_cache
from pathlib import Path
import subprocess as sp
import sys

import cv2
from PIL import Image, ImageFont, ImageDraw
import numpy as np
from eleven_mix import WORK, OUT, NAMES, SCENES, ROOT, EN

FPS=30
DEST=OUT/'Previews'
DEST.mkdir(exist_ok=True)
WHITE='#fffbee'
GREEN='#90F5AE'
GOLD='#ffcf8a'
RED='#ff5946'

# Captions follow the performed takes, including the intake of breath.
HOOKS=[None,('Монстр в этом хорроре','слышит твой микрофон'),('Ты бы вернулся','за другом?'),
       ('15 минут тишины','и один «профи»'),('Интернет пропал.','А хоррор работает')]
CAPTIONS=[
 [],
 [(0.04,.82,'Тихо…'),(.97,1.99,'Вообще не дыши.'),(2.08,3.08,'Он прямо тут.'),(3.56,4.98,'Всё, уходит…',GREEN),
  (6.45,7.45,'АПЧХИ!',RED),(10,11.37,'Ну ты серьёзно…')],
 [(3.46,4.79,'Брат, у тебя шприц!',GOLD),(4.84,6.19,'Он отвлёкся, вернись!',GOLD),
  (6.20,7.73,'Я все замки открывал!',GOLD),(9.35,10.59,'Эй, ты чё делаешь?!',GOLD),
  (10.72,11.35,'Помним.'),(11.35,11.97,'Любим.'),(11.97,12.5,'Скорбим.')],
 [(.04,1.43,'Всё, последний ключ.'),(1.51,2.83,'Обойди стекло справа.'),(2.83,3.63,'Умоляю!'),
  (3.63,4.76,'Да не учи меня,',GOLD),(4.76,5.51,'я профи.',GOLD),(8.9,10.26,'Ладно, я пошёл!',GOLD)],
 [(.05,.92,'Интернет лёг,'),(.92,1.67,'делать нечего.'),(1.74,2.94,'Включай точку доступа,',GOLD),
  (2.94,4.15,'щас будет весело.',GOLD),(8.35,9.29,'ОН ТАМ!',RED),(9.67,11.18,'Я же сказал шёпотом!',GOLD),
  (11.18,12.98,'Ты нас обоих спалил!',GOLD)]
]
ENDS=[None,('Скинь другу, который','спалит вас за минуту'),('Вернулся бы за ним','или открыл шлюз?'),
      ('Скинь тому самому','«профи» из отряда'),('Скинь друзьям.','Можно играть без интернета')]
if EN:
    HOOKS=[None,('This monster can hear you','through your mic'),
           ('Would you go back','for your teammate?'),
           ('15 minutes of stealth.','One “pro” on the team.'),
           ('This co-op horror game','works offline')]
    CAPTIONS=[
        [],
        [(.04,.81,'Shh…'),(.93,2.08,'Don’t even breathe.'),(2.19,3.33,'He’s right here.'),
         (3.75,5.11,'Okay, he’s leaving…',GREEN),(6.53,7.45,'ACHOO!',RED),
         (10.04,11.35,'Are you kidding me?')],
        [(3.31,4.85,'Bro, you’ve got the syringe!',GOLD),(4.87,5.72,'He’s not looking!',GOLD),
         (5.73,6.45,'Come back!',GOLD),(6.48,7.81,'I picked every lock!',GOLD),
         (9.09,10.73,'Hey! What are you doing?!',GOLD),(10.96,12.47,'Rest in peace, buddy.')],
        [(.04,.93,'Last key.'),(.98,2.61,'Go right, around the glass.'),(2.66,3.46,'Please.'),
         (3.51,4.53,'Relax.',GOLD),(4.54,5.5,'I’m a pro.',GOLD),(8.92,10.33,'Nope, I’m out!',GOLD)],
        [(.04,1.12,'Internet’s down.'),(1.21,1.90,'Now what?'),
         (1.92,3.08,'Turn on your hotspot.',GOLD),(3.1,4.14,'This’ll be fun.',GOLD),
         (8.29,9.5,'HE’S RIGHT THERE!',RED),(9.53,10.98,'I said whisper!',GOLD),
         (11.17,12.97,'You got us both killed!',GOLD)]
    ]
    ENDS=[None,('Tag the friend who’d','get you both killed'),
          ('Go back for him','or open the airlock?'),
          ('Send this to the “pro”','in your squad'),
          ('Send this to your squad.','All you need is a hotspot.')]
STORE_LINE='Free on Google Play' if EN else 'Бесплатно в Google Play'
FONTS=ROOT/'game/assets/fonts'
@lru_cache(None)
def font(size,kind):
    f=ImageFont.truetype(str(FONTS/('Oswald-Variable.ttf' if kind=='title' else 'IBMPlexSans-SemiBold.ttf')),size)
    if kind=='title': f.set_variation_by_axes([650])
    return f


@lru_cache(None)
def label(txt,sz,col,kind='title',maxw=924):
    while font(sz,kind).getlength(txt)>maxw: sz-=2
    f=font(sz,kind)
    stroke=max(3,round(sz*.062))
    bb=f.getbbox(txt,stroke_width=stroke)
    h=bb[3]-bb[1]+20
    w=bb[2]-bb[0]+20
    img=Image.new('RGBA',(w,h))
    d=ImageDraw.Draw(img)
    d.text((10-bb[0],14-bb[1]),txt,font=f,fill='#000000',stroke_width=stroke+2,stroke_fill='#000000')
    d.text((10-bb[0],9-bb[1]),txt,font=f,fill=col,stroke_width=stroke,stroke_fill='#090b0a')
    return cv2.cvtColor(np.asarray(img),cv2.COLOR_RGBA2BGRA)


def put(pic,y,txt,sz,col=WHITE,kind='title',width=924,z=1.):
    sprite=label(txt,sz,col,kind,width)
    if z!=1: sprite=cv2.resize(sprite,None,fx=z,fy=z,interpolation=cv2.INTER_LINEAR)
    h,w=sprite.shape[:2]
    x0=(1080-w)//2
    y0=int(y-h*.5)
    bg=pic[y0:y0+h,x0:x0+w]
    a=sprite[:,:,3:4].astype(np.float32)/255
    bg[:]=bg*(1-a)+sprite[:,:,:3]*a


def ease(a,b,x):
    t=max(0,min(1,(x-a)/(b-a)))
    return t*t*(3-2*t)


def playfield(source,n,t,menu,grab):
    # Keep the actual acoustic HUD and native inventory visible in the crop.
    w=554
    center=640
    if n==1:
        center=640-58*(1-ease(0,1,t))
        w=590
    elif n==2:
        reach=ease(7.36,7.63,t)-ease(7.95,8.18,t)
        center=640-44*(ease(3,3.6,t)-ease(8.94,9.45,t))+55*reach
        w=612
    elif n==3:
        w=675 if t<5.27 else 562
        center=640
        if t>=6.73:
            w=609
    elif n==4:
        w=613
        center=640+111*(1-ease(7,8.35,t))
    if grab:
        w=562
        center=640
    top=0
    bottom=720
    if menu:
        w=849 if t<1.70 else (470 if EN else 430)
        center=1242-w/2
        top=32
        bottom=685 if t<1.70 else (555 if EN else 516)
    x1=round((center-w/2)*1.5)
    x2=round((center+w/2)*1.5)
    crop=source[round(top*1.5):round(bottom*1.5),x1:x2]
    h=min(1630,round(1080*crop.shape[0]/crop.shape[1]))
    h=min(h,round(1080*(bottom-top)/w))
    assert abs(h-1080*crop.shape[0]/crop.shape[1])<3
    y0=round(995-.5*h)
    if menu: y0=round(1090-.5*h)
    # A softened extension at the top and bottom only, never on game pixels.
    pic=cv2.resize(cv2.GaussianBlur(cv2.resize(crop,(26,38),interpolation=cv2.INTER_AREA),(11,11),4),(1080,1920))
    pic=cv2.convertScaleAbs(pic,alpha=.54)
    pic[y0:y0+h]=cv2.resize(crop,(1080,h))
    return pic,y0


@lru_cache(12)
def read_frame(n,i):
    x=cv2.imread(str(WORK/f'{n}-{i:04d}.jpg'))
    assert x is not None and x.shape[1]==1920
    return x


def frame(n,i):
    sc=SCENES[n-1]
    t=i/FPS
    take=5 if n==3 and 158<=i<202 else n
    menu=n==4 and i<115
    grab=[0,352,3000,324,349][n]
    key=min(i,[0,368,374,340,365][n])
    src=read_frame(take,key)
    pic,top=playfield(src,n,min(t,key/FPS),menu,grab/FPS if i>=grab else None)
    if t>=sc.endcard:
        # Hold on the attack. Keep the eye visible between the question and the title.
        f=i-round(sc.endcard*FPS)
        pic=cv2.convertScaleAbs(pic,alpha=.49)
        if f in (0,1,3,15):
            rng=np.random.default_rng(i)
            for _ in range(14):
                y=rng.integers(0,1870)
                pic[y:y+32]=np.roll(pic[y:y+32],rng.integers(-52,53),axis=1)
            pic[:,:,2]=np.roll(pic[:,:,2],7,axis=1)
        a,b=ENDS[n]
        base=662 if n==2 else 360
        put(pic,base,a,82)
        put(pic,base+106,b,86,GREEN)
        if t>=12:
            brand_y=(1196 if EN else 1276) if n==2 else 1360
            put(pic,brand_y,'DEAD DECIBEL',116)
            put(pic,brand_y+(120 if n==2 else 124),STORE_LINE,52,WHITE,'sans')
    else:
        htime=2.0 if n==3 else 2.5
        if t<htime:
            a,b=HOOKS[n]
            y=266
            put(pic,y-82,a,74)
            put(pic,y+4,b,78,GREEN)
        for start,end,txt,*clr in CAPTIONS[n]:
            if start<=t<end:
                col=clr[0] if clr else WHITE
                y=round(top+0.202*(1990-2*top))
                if menu: y=top-72
                if n==3 and t<5.27: y=359
                if n==4 and t>=(8.28 if EN else 9.67): y=239
                if n==4 and (1.70 if EN else 1.67)<=t<4.16: y=405
                z=1+(.085 if col==RED else .027)*(1-ease(start,start+.12,t))
                put(pic,y,txt,116 if col==RED else 73,col,'title',910,z)
    return pic


def proof():
    samples=[[0,43,84,122,198,313,360,412],[20,119,192,230,257,309,354,402],
             [10,70,135,175,250,282,321,390],[5,57,91,149,260,303,354,417]]
    for n,times in enumerate(samples,1):
        out=np.full((968,1096,3),39,np.uint8)
        for j,i in enumerate(times):
            x,y=j%4*274,j//4*484
            out[y:y+480,x:x+270]=cv2.resize(frame(n,i),(270,480),interpolation=cv2.INTER_AREA)
        cv2.imwrite(str(WORK/f'check{n}.jpg'),out,[cv2.IMWRITE_JPEG_QUALITY,96])


def export(n):
    name=NAMES[n]
    title=([None,'Locker','Airlock','The Pro','Hotspot'][n] + ' / Voice preview' if EN
           else SCENES[n-1].title+' / Проба озвучки')
    target=DEST/(name+'.mp4')
    temp=WORK/(name+'.mp4')
    cmd=['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','bgr24','-s','1080x1920','-r','30','-i','pipe:0',
        '-i',str(WORK/(name+'.wav')),'-af','volume=%.1fdB'%[0,.4,.1,.1,0][n],'-vf','scale=out_color_matrix=bt709','-c:v','libx264','-pix_fmt','yuv420p','-crf','16',
        '-preset','veryfast','-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-c:a','aac','-b:a','224k',
        '-movflags','+faststart','-metadata','title=Dead Decibel / '+title,
        '-metadata:s:a:0','language='+('eng' if EN else 'rus'),str(temp)]
    with sp.Popen(cmd,stdin=sp.PIPE) as pipe:
        for i in range(SCENES[n-1].length*FPS):
            pipe.stdin.write(frame(n,i).tobytes())
        pipe.stdin.close()
        if pipe.wait(): raise RuntimeError(name)
    temp.replace(target)
    print(target,flush=True)


if __name__=='__main__':
    cv2.setNumThreads(3)
    if 'proof' in sys.argv: proof()
    else:
        for n in range(1,5): export(n)
