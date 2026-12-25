from PIL import Image,ImageDraw
import sys
ids=list(map(int,sys.argv[1:])) or list(range(1,100,3))
img=Image.new('RGB',(1000,142*((len(ids)+3)//4)))
for j,i in enumerate(ids):
 a=Image.open('/tmp/ddmovie/p%04d.jpg'%i).resize((250,141));ImageDraw.Draw(a).text((3,2),str(i),fill='white',stroke_width=1,stroke_fill='black');img.paste(a,(j%4*250,j//4*142))
img.save('/tmp/ddmovie/sheet.jpg',quality=90)
