from PIL import Image,ImageFont,ImageDraw,ImageChops
from pathlib import Path
import numpy as np,math,random,sys,functools,concurrent.futures
D=Path('/tmp/ddmovie')
W,H=1920,1080
Y,X=np.mgrid[-1:1:1080j,-1:1:1920j]
r=X**2+Y**2
vig=Image.fromarray(np.uint8(255*np.clip(1.04-.18*r-.154*r**2,.18,1)))
shade=Image.fromarray(np.uint8(255*np.clip((Y-.29)*1.5,0,.95)))
del X,Y,r
black=Image.new('RGB',(W,H),(2,6,9))
paper='#fff6df';red='#ff4933';mint='#85ffdd';yellow='#ffce53'
@functools.lru_cache(None)
def font(n,mono=False):
 f=ImageFont.truetype('game/assets/fonts/'+('IBMPlexMono-SemiBold.ttf' if mono else 'Oswald-Variable.ttf'),n)
 if not mono:f.set_variation_by_axes([690])
 return f
def label(draw,xy,txt,size,col=paper,mono=False,anchor='mm',stroke=0):
 draw.text(xy,txt,font=font(size,mono),anchor=anchor,fill=col,stroke_width=stroke,stroke_fill='#080d0e')
def glitch(im,seed,amp):
 g=random.Random(seed)
 for j in range(int(30*amp)):
  y=g.randrange(1080);h=g.randrange(2,56);dx=int(g.uniform(-130,130)*amp)
  strip=im.crop((0,y,W,y+h))
  if j%3==0:
   a,b,c=strip.split();strip=Image.merge('RGB',(ImageChops.offset(a,18,0),b,ImageChops.offset(c,-12,0)))
  im.paste(strip,(dx,y))
  if j%5==0:ImageDraw.Draw(im).rectangle((0,y,abs(dx)*6,y+3),fill=red if j%2 else mint)
def scope(draw,x,y,w,h,t,c):
 for k in range(-w,w,7):
  a=int(2+h*abs(math.sin(k*.022+t*10)*math.cos(k*.123+t*7))*(1-abs(k/w)**2))
  draw.line((x+k,y-a,x+k,y+a),fill=c,width=3)
def title(im,t):
 dr=ImageDraw.Draw(im)
 scope(dr,960,520,834,133,t,'#913329')
 label(dr,(960,315),'N I I   /   0 7',34,mint,True)
 label(dr,(960,490),'DEAD DECIBEL',212,paper,stroke=7)
 if t>50.86:
  label(dr,(960,715),'4 FRIENDS.   ONE RULE.',55,paper,True)
  label(dr,(960,802),'STAY QUIET.',78,red)
 if t>53.09:label(dr,(960,955),'[ Guys…? ]',46,mint,True)
def banner(im,line,c=yellow):
 im.paste(black,(0,0),shade)
 dr=ImageDraw.Draw(im)
 label(dr,(960,888),line,106,paper,stroke=4)
 length=int(font(106).getlength(line)/2)
 for k in [-1,1]:scope(dr,960+k*(length+105),898,69,46,0,c)
def dialogue(im,txt,c):
 dr=ImageDraw.Draw(im)
 w=int(font(54,True).getlength(txt)*.5)+37
 dr.rectangle((960-w,898,960+w,991),fill='#060e12')
 dr.rectangle((960-w,898,966-w,991),fill=c)
 label(dr,(960,942),txt,54,c,True)
def grade(im):
 im=im.point(lut)
 return Image.composite(im,black,vig)
lut=[max(0,min(255,int((x/255)**g*m+o))) for g,m,o in [(1.11,244,1),(.995,243,6),(.963,240,12)] for x in range(256)]
def frame(i):
 t=i/60
 if t<50:
  im=grade(Image.open(D/('f%04d.jpg'%max(1,i))))
  dr=ImageDraw.Draw(im)
  if t<.16:im=Image.blend(black,im,.08 if t<.1 else .45)
  if 12<=t<19:
   for y in [0,254,769,1035]:
    dr.rectangle((0,y,W,y+38),fill='#030609')
    dr.line((0,y,W,y),fill='#526263',width=3)
   amp=10+16*(14.5<t<15.26)+78*(16.27<t<16.85)
   scope(dr,960,710,335,amp,t,mint if amp<40 else red)
  if 19<=t<25.36:
   p=min(1,(t-19)/5.32);col=mint if p<.67 else yellow if p<.87 else red
   dr.rectangle((86,746,586,948),fill='#060c10')
   label(dr,(110,797),'CORE HEAT',42,paper,True,'lm')
   label(dr,(556,796),'%d%%'%round(p*100),56,col,True,'rm')
   for k in range(28):
    x=112+k*16
    dr.rectangle((x,848,x+11,887),fill=col if k<28*p else '#29393f')
   label(dr,(110,919),'FANS STOPPED' if p<1 else 'OVERHEAT',26,col,True,'lm')
  if 33.38<t<34.91:label(dr,(1146,240),'[ SOS ]',63,red,True,stroke=4)
  for a,b,line,col in [(4.34,7.57,'UP TO 4 PLAYERS',mint),(12.22,14.34,'IT HEARS YOUR VOICE',red),(25.37,26.02,'RUN.',red),(26.09,27.36,'DISTRACT IT',yellow),(28.36,31.65,'BREAK THE LOCKS',yellow),(34.45,36.87,'SAVE YOUR FRIENDS',mint),(44.14,46.98,'ESCAPE TOGETHER',red)]:
   if a<t<b:banner(im,line,col)
  for a,b,txt,col in [(.39,2.59,'Guys… be quiet.',yellow),(9.68,11.22,'Wait for me!',yellow),(14.37,15.92,'Is it gone?',mint),(16.2,16.93,'YEAH!',yellow),(33.5,34.43,'HELP!',mint),(37.81,40.23,'Who has the key?',yellow),(41.04,42.19,'Uh…',mint),(43.26,43.86,'OH SH—',mint)]:
   if a<t<b:dialogue(im,txt,col)
  for a in [2.96,11.78,18.47,24.34,33.24,43.89,49.77]:
   if a<t<a+.28:glitch(im,i,(1-(t-a)/.28)*.76)
  if 18.65<t<19 or 43.86<t<44:im=black.copy()
  if 35.8<t<36.22:im=Image.blend(im,Image.new('RGB',im.size,'#fff6d1'),.84*(1-(t-35.8)/.42)**2)
 else:
  im=black.copy()
  if 50.4<=t<54.32:
   title(im,t)
   if t<50.75:glitch(im,i,(50.75-t)*3.2)
  if 54.32<=t<54.75:
   im=grade(Image.open(D/('f%04d.jpg'%(1971+int((t-54.32)*35)))))
   glitch(im,i,.6)
 return im
if __name__=='__main__':
 if len(sys.argv)>1:
  for n in sys.argv[1:]:
   i=int(n);frame(i).resize((640,360)).save(D/('check%s.jpg'%n),quality=91)
 else:
  for i in range(3300):
   sys.stdout.buffer.write(frame(i).tobytes())
   if i%300==0:print(i,file=sys.stderr)
