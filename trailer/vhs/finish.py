"""Film timing, color timing and analogue video composite. Run via export.sh."""
import concurrent.futures
import math
import os
import sys
from pathlib import Path
import cv2 as cv
import numpy as np
from PIL import Image, ImageDraw, ImageFont

cv.setNumThreads(1)
D=Path(os.environ.get('DD_FRAMES',f'/tmp/dd-vhs-{os.getuid()}'))
ROOT=Path(__file__).resolve().parents[2]
LANG=os.environ.get('DD_LANG','ru')
W,H=960,720
FLARES={int(n):(x,y) for n,x,y in np.loadtxt(D/'f.csv',delimiter=',')}
DROP={190,267,277,380,419,429,439,477,700,736}
def smooth(lo,hi,x):
    f=min(1.,max(0.,(x-lo)/(hi-lo)))
    return f*f*(3-2*f)

# Each ramp is keyed to the exposure of its own take. Color is recorded separately
# from luminance, making the brief changes of stock possible without relighting.
def ramp(knots, colors):
    rgb=np.array([[int(x[i:i+2],16) for i in [4,2,0]] for x in colors.split()])
    return np.round(np.stack([np.interp(np.arange(256),knots,v) for v in rgb.T],axis=1)).astype('uint8').reshape(256,1,3)
gold=ramp([0,15,48,86,142,193,226,255],'251b10 41301c 785c31 ac8a46 c8a95c e3c879 f6e6a4 fff5c0')
dusk=ramp([0,10,28,51,80,121,171,219,255],'0b0712 170d19 241322 311c31 422846 563459 765077 966d8b e9bbc5')
cell=ramp([0,10,27,42,77,112,158,206,255],'060410 0b071e 0e092e 150e3e 201667 2a2273 473360 76596c e9bd9f')
stairs=ramp([0,20,40,83,128,168,255],'060511 110a17 281021 421c36 5b2a47 713146 914457')
spy=ramp([0,13,28,52,92,132,186,227,255],'130917 22121a 391721 6e2b2a a34742 b45042 c66b50 e89279 ffc5b5')
run=ramp([0,19,45,70,104,161,204,250,255],'170e10 321b17 592e22 874131 b35d45 d77c59 e19a70 f3c092 fbd5af')
entry=ramp([0,17,40,77,114,166,219,240,255],'120915 45151a 88322c bf433b d95949 e78972 f4ad96 f7d5c7 ffe3db')
white=ramp([0,22,56,89,138,190,222,244,255],'351522 762529 be4442 d76863 e28f7c f4bcab f7c4b5 f8dbce fff5f7')
reverse=ramp([0,12,33,66,110,170,236,255],'020207 08070c 0a090f 130f16 27212a 4a3d47 958689 fff7f7')
ochre=ramp([0,13,38,66,98,137,190,238,255],'100e11 261c13 47331f 6a4f2b 92703c ae8849 c5a35b e6c977 f2db8e')
uv=ramp([0,10,22,39,64,94,131,173,220,255],'190923 2d0c38 40114d 521863 62217b 702789 802d8f 9b429c bd59aa db86ba')
hide=ramp([0,8,19,33,66,100,135,182,232,255],'090812 180a14 350f19 54202a 86272b 9e302c b43c31 c84438 e36d55 f49377')
bottle=ramp([0,18,45,105,163,216,239,249,255],'070711 0c0b12 302022 523536 76565b 9c7983 c4a4be f4dcfb ffffff')
exit_door=ramp([0,9,22,43,72,104,140,204,255],'090819 1b0923 290d30 381338 481b49 632559 7a356d 9c537e e1abc1')
Y,X=np.mgrid[:H,:W].astype('float32')
X=X/W-.5; Y=Y/H-.5
rad=(X*X+.76*Y*Y)*2.28
vign=np.clip(1.01-.16*rad-.17*rad*rad,.64,1)
hot=np.exp(-((X*1.31)**2+(Y+.25)**2)*3.7).astype('float32')
WEAR=(np.exp(-((Y+.498)*173)**2)*.41+np.exp(-((Y-.498)*187)**2)*.36).astype('float32')
vign3=cv.merge([vign]*3)
nudge=(X+.5)*(W-1); path=(Y+.5)*(H-1)
def blend(a,b,f):
    return cv.addWeighted(a,1-f,b,f,0)
def gain(a,k):
    return cv.addWeighted(a,k,a,0,0)
def colors(src,lut,amount=0.,gray=None):
    if gray is None:gray=cv.cvtColor(src,cv.COLOR_BGR2GRAY)
    color=cv.LUT(cv.cvtColor(gray,cv.COLOR_GRAY2BGR),lut)
    if amount:
        sat=cv.addWeighted(src,amount,cv.cvtColor(gray,cv.COLOR_GRAY2BGR),-amount,128)
        color=cv.addWeighted(color,1,sat,1,-128)
    return color

def grade(a,i):
    b,g,r=cv.split(a)
    if i<107:
        a=colors(a,gold,.023)
    elif i<146:
        a=colors(a,dusk,.11)
    elif i<191:
        a=colors(a,cell,.095)
    elif i<213:
        a=gain(colors(a,stairs),1.14-.27*smooth(193,210,i))
    elif i<226:
        # See only the backlit hat and shoulders against the alarm light.
        h=cv.subtract(r,g)
        a=cv.merge([gain(h,.076)+6,gain(h,.015),cv.add(gain(h,.542),32)])
    elif i<278:
        y=cv.cvtColor(a,cv.COLOR_BGR2GRAY)
        # Keep the foreground observer in shadow, even under a bright alarm.
        mask=1-.71*np.clip((.057-X)*6.6,0,1)
        y=cv.multiply(y,mask,dtype=cv.CV_8U)
        a=colors(a,spy,.065,y)
        a=gain(a,1-(.13*smooth(232,266,i)+.08*(i>266)))
        if i>247:
            refl=cv.inRange(cv.min(cv.min(b,g),r),155,255)
            # Preserve small emissive details, never the large white head plate.
            refl=cv.morphologyEx(refl,cv.MORPH_TOPHAT,cv.getStructuringElement(cv.MORPH_ELLIPSE,(11,11)))
            a=cv.add(a,cv.cvtColor(gain(refl,.53),cv.COLOR_GRAY2BGR))
    elif i<315:
        a=gain(colors(a,run,.10),.94+.15*smooth(279,311,i))
    elif i<381:
        a=colors(a,entry,.072)
    elif i<430:
        a=colors(a,white,.19)
        field=(1-hot)*(62 if i<420 else 31)
        a=cv.subtract(a,cv.merge([field,field*1.42,field*.18]),dtype=cv.CV_8U)
        if i>=420: a=cv.addWeighted(a,.92,a,0,17)
    elif i<440:
        a=colors(a,reverse,.018)
    elif i<478:
        a=colors(a,ochre,.024)
    elif i<537:
        a=colors(a,uv,.115)
        # Let the light from the monocular sensor burn into the negative.
        gleam=cv.inRange(cv.min(cv.min(b,g),r),237,255)
        gleam[:,0:W//2]=0
        a=cv.add(a,cv.cvtColor(gain(gleam,.51),cv.COLOR_GRAY2BGR))
    elif i<604:
        a=colors(a,hide,.105)
        violet=cv.subtract(b,r)
        a=cv.add(a,cv.merge([gain(violet,.78),gain(violet,.235),gain(violet,.27)]))
    elif i<634:
        a=colors(a,bottle,.28)
    else:
        a=colors(a,exit_door,.085)
        leak=cv.subtract(cv.subtract(r,g),12)
        a=cv.add(a,cv.merge([gain(leak,.0),gain(leak,.025),gain(leak,.555)]))
        z=cv.inRange(cv.min(cv.min(b,g),r),179,255)
        a=cv.add(a,cv.cvtColor(gain(z,.46),cv.COLOR_GRAY2BGR))
    return a

def title_mask(msg,face,h,w=None,weight=0):
    font=ImageFont.truetype(str(ROOT/'game/assets/fonts'/(face+'.ttf')),h*3)
    if weight:font.set_variation_by_axes([weight])
    x,y,r,b=font.getbbox(msg)
    im=Image.new('L',(r-x+6,b-y+6))
    ImageDraw.Draw(im).text((3-x,3-y),msg,fill=255,font=font)
    return np.asarray(im.resize((w or round((r-x)*h/(b-y)),h),Image.Resampling.LANCZOS))
title=title_mask('DEAD DECIBEL','Oswald-Variable',84,421,700)
lines=['Ты меня звал?', 'Нет.'] if LANG=='ru' else ['Did you call my name?', 'No.']
subtitles=[title_mask(t,'IBMPlexSans-SemiBold',32) for t in lines]
def put(a,mask,x,y,col,opacity=1.,shadow=0):
    h,w=mask.shape
    x-=w//2;y-=h//2
    if shadow:
        dark=cv.GaussianBlur(cv.copyMakeBorder(mask,12,12,12,12,cv.BORDER_CONSTANT),(19,19),4)
        put(a,dark,x+w//2-2,y+h//2+3,(19,8,15),shadow*opacity)
    roi=a[y:y+h,x:x+w]
    m=mask.astype('float32')[:,:,None]*(opacity/255)
    roi[:]=roi*(1-m)+np.float32(col[::-1])*m
def console_mask(txt,width,h):
    # Hard, square pixels and narrow phosphor glow, like a text-mode game over.
    m=title_mask(txt,'IBMPlexMono-Regular',16)
    m=cv.resize(m,(round(width/h*15),15),interpolation=cv.INTER_AREA)
    return cv.resize(np.where(m>83,255,0).astype(np.uint8),(width,h),interpolation=cv.INTER_NEAREST)
endtext=['ВАС УСЛЫШАЛИ.','ВЫЖИВШИХ  0/4'] if LANG=='ru' else ['IT HEARD YOU.','SURVIVORS 0/4']
def build_end():
    a=np.zeros((H,W,3),np.uint8)
    a[:,:,0]=31+4*hot
    a[:,:,1]=24+5*hot
    a[:,:,2]=162+10*hot
    for j,m in enumerate(endtext):
        put(a,console_mask(m,449,43),480,351+j*60,(255,237,209),1,.68)
    other=a.copy()
    put(other,console_mask("DEAD DECIBEL",531,54),480,96,(255,240,220),1,.65)
    return a,other
END=build_end()

fy,fx=np.mgrid[:240,:320].astype('float32')
def flare(a,i):
    x,y=FLARES[i]
    # The flare follows a practical fixture in the animated camera.
    x*=320;y*=240
    k=(smooth(113,128,i)*.91+.06) if i<146 else (.68*(1-smooth(651,692,i))+.08)
    dx=fx-x;dy=fy-y
    r=np.hypot(dx,dy)
    angle=np.arctan2(dy,dx)
    halo=93*np.exp(-r*.034)+130*np.exp(-r*.13)+201*np.exp(-r*r*.061)
    star=217*np.exp(-r*.084)*np.cos(angle*4+i*.004+.7)**42
    ghost=np.zeros_like(halo)
    for u,w,amp in [(.32,4,35),(.48,2,36),(1.24,9,26),(1.61,12,33),(1.94,5,39),(2.43,10,42)]:
        d=np.hypot(dx-(160-x)*u,dy-(120-y)*u)/w
        ghost+=amp*(.42*np.exp(-d*d*.76)+np.exp(-((d-1)**2)*29))
    l=halo+star
    light=cv.merge([l*1.11+ghost*.78,l*.96+ghost*.8,l+ghost])
    return cv.add(a,cv.resize(light*k,(W,H)),dtype=cv.CV_8U)

def input_frame(n):
    a=cv.imread(str(D/('f%03d.jpg'%n)))
    if a is None:raise ValueError(f'Run shoot.sh full first, missing {n}')
    return cv.resize(a,(W,H),interpolation=cv.INTER_AREA)

def cut(i):
    if i in DROP:return np.zeros((H,W,3),np.uint8)
    if i>736:return np.full((H,W,3),(11,6,6),np.uint8)
    if i>700:
        return END[int(i<715 or i>=724)].copy()
    n=max(108,i) if i>=107 else i
    a=grade(input_frame(n),n)
    if i<92:put(a,title,480,623,(255,253,248),1-smooth(77,91,i),.88)
    if 107<=i<146 or 634<=i<700:a=flare(a,n)
    if 142<=i<=150:
        j=max(146,i)
        a=blend(grade(input_frame(min(i,145)),145),grade(input_frame(j),j),smooth(141,151,i))
    if 212<=i<218:a=blend(grade(input_frame(212),212),a,smooth(211,218,i))
    if 315<=i<380:
        sub=0 if i<358 else 1
        glyph=subtitles[sub]
        border=cv.dilate(glyph,cv.getStructuringElement(cv.MORPH_ELLIPSE,(8,8)))
        put(a,border,480,653,(32,10,14),.92,.98)
        put(a,glyph,480,652,(255,249,235),1)
    if i in (105,106,107):a=gain(a,{105:.81,106:.12,107:.5}[i])
    return a

def tape(a,i):
    rng=np.random.default_rng(7202+i)
    if i in DROP:return a
    if i>736:
        snow=rng.normal(0,1.5,(H,W)).astype('int16')
        return cv.add(a,cv.merge([snow]*3),dtype=cv.CV_8U)
    # Diffusion on the highlight edges and low frequency stray light.
    m=cv.resize(a,(160,120),interpolation=cv.INTER_AREA)
    soft=cv.GaussianBlur(m,(0,0),2.4)
    glow=cv.GaussianBlur(cv.subtract(m,96),(0,0),3.6)
    haze=cv.addWeighted(soft,.15,glow,.28,0)
    a=cv.addWeighted(a,.85,cv.resize(haze,(W,H)),1,0)
    if i>=701:
        letters=cv.GaussianBlur(cv.subtract(m,132),(0,0),1.9)
        a=cv.addWeighted(a,1.,cv.resize(letters,(W,H)),.87,0)
    # Delayed and band-limited chroma, slightly unstable luma.
    y,cr,cb=cv.split(cv.cvtColor(a,cv.COLOR_BGR2YCrCb))
    cr=cv.GaussianBlur(np.roll(cr,3,axis=1),(15,5),3.76)
    cb=cv.GaussianBlur(np.roll(cb,-3,axis=1),(17,7),4.65)
    y=cv.GaussianBlur(y,(9,7),1.45 if i<105 or i>=701 else 1.72,sigmaY=1.17)
    y=cv.addWeighted(y,.902,np.roll(y,5,axis=1),.098,0)
    a=cv.cvtColor(cv.merge([y,cr,cb]),cv.COLOR_YCrCb2BGR)
    a=cv.multiply(a,vign3,dtype=cv.CV_8U)
    if 226<=i<277:
        bands=np.sin(2*math.pi*(np.arange(H)/314-i*.008))
        u=(11.2*bands).astype('float32')
        v=(9.2*np.sin(np.arange(H)/50+.73-i*.05)).astype('float32')
        bars=np.stack([u,-u,v],axis=1)[:,None,:]
        a=cv.add(a,cv.resize(bars,(W,H)),dtype=cv.CV_8U)
    # Wind at the edge of the gate, weave and one or two white RF drop-outs.
    wave=.37*math.sin(i*.42)+.43*math.sin(i*.063)+rng.normal(0,.29)
    drift=cv.resize(rng.normal(0,.26,(36,1)).astype('float32'),(1,H),interpolation=cv.INTER_CUBIC)
    sx=nudge+1.7*X+wave+drift+np.float32(rng.normal(0,.14,(H,1)))
    sy=path+1.7*Y+.37*math.sin(i*.19)+rng.normal(0,.19)
    a=cv.remap(a,sx,sy,cv.INTER_LINEAR,borderMode=cv.BORDER_REFLECT_101)
    if i<701:
        e=np.clip(WEAR*(.66+.17*np.sin(13*X+i*.13)),0,1)
        if i<107 or 278<=i<478:
            a=cv.add(a,cv.merge([e*45,e*112,e*116]),dtype=cv.CV_8U)
        elif i>=191:
            a=cv.add(a,cv.merge([e*10,e*11,e*39]),dtype=cv.CV_8U)
    if rng.random()<.58:
        line=int(rng.uniform(0,H-3))
        x0=int(rng.uniform(-W*.15,W))
        width=int(rng.uniform(31,235))
        xx=np.arange(max(0,x0),min(W,x0+width))
        if len(xx):
            mag=(rng.uniform(10,72)*np.sin((xx-x0)*math.pi/width)*rng.uniform(.45,1,len(xx)))[:,None]
            a[line,xx]=np.minimum(255,a[line,xx]+mag)
            a[line+1,xx]=np.minimum(255,a[line+1,xx]+mag*.34)
    # Emulsion-sized noise plus a little coloured chroma crawl.
    amount=5.2 if i<107 or 278<=i<478 else 3.7
    if 226<=i<315 or 589<=i<604:amount=6.8
    if i>=701:amount=3.2
    grain=cv.resize(rng.standard_normal((H//2,W//2),dtype=np.float32),(W,H),interpolation=cv.INTER_LINEAR)
    grain=amount*grain+rng.standard_normal((H,W),dtype=np.float32)*1.52
    grain+=rng.standard_normal((H,1),dtype=np.float32)*.61
    grain+=np.float32(1.07*np.sin(2.13*np.arange(H)+i*.05)[:,None])
    noise=cv.resize(rng.standard_normal((90,120,3),dtype=np.float32),(W,H))
    noise=cv.addWeighted(noise,1.86,cv.merge([grain]*3),1.,0.)
    a=cv.addWeighted(a,1.+rng.normal(0,.006),noise,1,0,dtype=cv.CV_8U)
    return a

def final_frame(i):
    a=tape(cut(i),i)
    return cv.resize(a,(1440,1080),interpolation=cv.INTER_CUBIC)

if __name__=='__main__':
    if len(sys.argv)>1:
        for n in map(int,sys.argv[1:]):
            a=final_frame(n)
            cv.imwrite(str(D/('look%03d.jpg'%n)),a,[cv.IMWRITE_JPEG_QUALITY,95])
    else:
        with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
            for first in range(0,786,24):
                for frame in pool.map(final_frame,range(first,min(786,first+24))):
                    sys.stdout.buffer.write(frame.tobytes())
                if first%120==0: print('VHS',first,file=sys.stderr)
