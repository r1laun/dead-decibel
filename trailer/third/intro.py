"""3:4 prologue composited from the two R1laun Games source captures."""
from pathlib import Path
import os,math
import numpy as np
import cv2 as cv
from PIL import Image,ImageFont,ImageDraw,ImageFilter

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
D=Path(os.environ.get('DD_FRAMES',f'/tmp/dd-three-{os.getuid()}/terror'))
W,H=1440,1920
PROJECT=ROOT.parent/'Маркетинг'/'project'
MATH=PROJECT/'plusmath_001/step5/gameplay_1080x1920_60fps.mp4'
DUEL=PROJECT/'day17_plusduel_1v1_en/day17_plusduel_1v1_en.mp4'
MONO=ROOT/'game/assets/fonts/IBMPlexMono-SemiBold.ttf'
FONT=Path('/System/Library/Fonts')
SUP=FONT/'Supplemental'
AVENIR=FONT/'Avenir Next.ttc'
def font(face,size,index=0):
    return ImageFont.truetype(str(face),size,index=index)
def croptext(msg,face,size,color,index=0,stroke=0,line=(0,0,0,255)):
    f=font(face,size,index) if isinstance(face,(str,Path)) else face
    a,b,r,t=f.getbbox(msg,stroke_width=stroke)
    im=Image.new('RGBA',(r-a+4,t-b+4))
    ImageDraw.Draw(im).text((2-a,2-b),msg,font=f,fill=color,stroke_width=stroke,stroke_fill=line)
    return im
def center(im,layer,x,y):
    im.alpha_composite(layer,(round(x-layer.width/2),round(y-layer.height/2)))
def wordmark(mathgame):
    name='PlusMath' if mathgame else 'PlusDuel'
    icon=Image.open(ROOT.parent/name/'play-store'/'icon-512.png').convert('RGBA').resize((184,184),Image.Resampling.LANCZOS)
    mk=Image.new('L',icon.size)
    ImageDraw.Draw(mk).rounded_rectangle((0,0,183,183),radius=43,fill=255)
    icon.putalpha(mk)
    f=font(MONO,163)
    im=Image.new('RGBA',(1040,220))
    center(im,icon,102,110)
    dr=ImageDraw.Draw(im)
    for j,txt in enumerate(['Plus',name[4:]]):
        co=(('white','#151211') if mathgame else ('#ff701e','white'))[j]
        dr.text((239+f.getlength('Plus')*j,105),txt,font=f,anchor='lm',fill=co,stroke_width=2,stroke_fill=co)
    return im.resize((832,176),Image.Resampling.LANCZOS)
def caption(top,bottom):
    # Both halves use the exact same face, weight, outline and line spacing.
    im=Image.new('RGBA',(W,280))
    for j,msg in enumerate([top,bottom]):
        tx=croptext(msg,AVENIR,96,'white',2,13)
        center(im,tx,W/2,89+102*j)
    return im
def review():
    # A fictional one-star review. No real customer name, photo, or rating.
    im=Image.new('RGBA',(1400,561),'white')
    dr=ImageDraw.Draw(im)
    dr.ellipse((51,25,271,245),fill='#bec1c6')
    dr.ellipse((117,80,205,168),fill='#f9f9fb')
    dr.ellipse((82,184,240,300),fill='white')
    dr.text((162,286),'Игрок',font=font(SUP/'Arial.ttf',49),fill='black',anchor='mm')
    for j in range(5):
        x=451+196*j
        pts=[]
        for k in range(10):
            a=k*math.pi/5-math.pi/2; r=96 if k%2==0 else 52
            pts.append((x+math.cos(a)*r,105+math.sin(a)*r))
        dr.polygon(pts,fill='#050505' if not j else '#a9aaac')
    for j,m in enumerate(['Лучше сделайте','ХОРРОР!']):
        dr.text((362,287+j*132),m,font=font(SUP/'Arial.ttf',109),anchor='lm',fill='#010101')
    return im
def footage():
    # Take the puzzle and duel panels from their landscape-free vertical masters,
    # with the earlier post captions, CTA and outer margins outside the film.
    for path,numbers in [(MATH,np.interp(np.arange(48),[0,8,9,16,17,24,25,29,30,34,35,47],[0,52,214,242,297,369,512,588,672,736,747,824])),
                         (DUEL,np.interp(np.arange(48,156),[48,80,95,118,155],[220,391,460,529,674]))]:
        v=cv.VideoCapture(str(path))
        if not v.isOpened():raise FileNotFoundError(path)
        frame=-1
        for n in numbers.round().astype(int):
            while frame<n:
                if not v.grab():raise ValueError(n)
                frame+=1
            yield v.retrieve()[1]
        v.release()

def render():
    marks=[wordmark(True),wordmark(False)]
    card=review()
    for i,b in enumerate(footage()):
        pm=i<48
        if pm:
            # Small cuts on the four initial vocal repeats.
            z=1 if i<9 else 1.045 if i<17 else 1.095 if i<25 else 1.035 if i<30 else 1.085 if i<35 else 1.025
            zoom=z*1.53
            cy=747
            ty=981
            top=0
        else:
            z=1+.042*min((i-48)/48,1.)
            zoom=1.486*z
            cy=925
            ty=1184
            top=346
        b=b[top:] if pm else b[top:1351]
        mat=np.float32([[zoom,0,W*.5-zoom*540],[0,zoom,ty-zoom*(cy-top)]])
        a=cv.warpAffine(b,mat,(W,H),flags=cv.INTER_CUBIC,borderMode=cv.BORDER_REPLICATE)
        if not pm:
            # Continue the natural dark rust gradient above the round timer.
            edge=int(ty-zoom*(cy-top))
            if edge>0:
                strip=cv.GaussianBlur(a[edge:edge+1],(137,1),35)
                a[:edge]=np.uint8(np.linspace(.54,1,edge)[:,None,None]*strip)
            foot=int(ty+zoom*(1350-cy))
            strip2=cv.GaussianBlur(a[foot:foot+1],(137,1),35)
            if foot<H:
                a[foot:]=np.uint8(np.linspace(1,.57,H-foot)[:,None,None]*strip2)
        im=Image.fromarray(cv.cvtColor(a,cv.COLOR_BGR2RGB)).convert('RGBA')
        center(im,marks[int(not pm)],720,171 if pm else 161)
        # The fixed white headline is applied in finish.py after VHS transmission.
        if i>=96:
            blur=8 if i<125 else 13 if i<141 else 22
            im=im.filter(ImageFilter.GaussianBlur(blur))
            w=928 if i<125 else 1000 if i==125 else 1152 if i<141 else 1270 if i==141 else 1406
            w=round(w*.80)
            h=round(w*card.height/card.width)
            center(im,card.resize((w,h),Image.Resampling.LANCZOS),720,235 if i==96 else 926)
        yield cv.cvtColor(np.asarray(im),cv.COLOR_RGBA2BGR)
if __name__=='__main__':
    cv.setNumThreads(2)
    for i,a in enumerate(render()):
        cv.imwrite(str(D/f'i{i:03d}.png'),a,[cv.IMWRITE_PNG_COMPRESSION,1])
