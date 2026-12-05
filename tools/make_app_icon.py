"""Draw the Poleward app icon: the four-colour ring with the white pole star on dark graphite.

The geometry follows Omen/UI/PolewardLogo.swift: four quarter arcs with a narrow gap, clockwise from the top left
blue, violet, red, green, and a four-pointed star with pulled-in flanks. The colours are those of the logo file.

Needs Pillow: pip install pillow. The generated PNG is committed, so this only runs when the icon changes.
With --proof FILE it also writes a sheet with the icon at home-screen sizes down to 32 pixels.
The former icon (the O with its orbit) is kept in tools/make_omen_mark_icon.py and no longer used.
"""
import math, sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

ROOT=Path(__file__).resolve().parents[1]
S=1024; K=4                      # final size and supersampling
RING_OUT=318                     # ring radius in final pixels: about 62 % of the icon, safe inside the rounded mask
RING_IN=RING_OUT*0.775
GAP=2.2                          # degrees left open at each end of a quarter
STAR=RING_OUT*0.62               # tip of the star from the centre
WAIST=STAR*0.2
COLOURS=[(26,124,244),(119,60,235),(230,45,57),(43,176,92)]   # blue, violet, red, green

def background():
    image=Image.new('RGB',(S,S)); pixels=image.load(); far=math.hypot(S/2,S/2)
    for y in range(S):
        for x in range(S):
            t=min(1,math.hypot(x-S/2,y-S*0.46)/far); t=t*t
            pixels[x,y]=tuple(round(a+(b-a)*t) for a,b in zip((30,34,42),(8,9,12)))
    return image

def logo(scale):
    """The logo on a transparent layer, supersampled."""
    size=S*scale; layer=Image.new('RGBA',(size,size),(0,0,0,0)); draw=ImageDraw.Draw(layer); c=size/2
    for quarter,colour in enumerate(COLOURS):
        start=180+quarter*90+GAP; end=start+90-2*GAP; steps=90
        outer=[(c+RING_OUT*scale*math.cos(math.radians(start+(end-start)*i/steps)),c+RING_OUT*scale*math.sin(math.radians(start+(end-start)*i/steps))) for i in range(steps+1)]
        inner=[(c+RING_IN*scale*math.cos(math.radians(end-(end-start)*i/steps)),c+RING_IN*scale*math.sin(math.radians(end-(end-start)*i/steps))) for i in range(steps+1)]
        draw.polygon(outer+inner,fill=colour+(255,))
    points=[]
    for index in range(4):
        angle=index*math.pi/2-math.pi/2; nxt=angle+math.pi/2; mid=angle+math.pi/4
        tip=(c+STAR*scale*math.cos(angle),c+STAR*scale*math.sin(angle)); end=(c+STAR*scale*math.cos(nxt),c+STAR*scale*math.sin(nxt))
        pull=(c+WAIST*scale*math.cos(mid),c+WAIST*scale*math.sin(mid))
        for i in range(40):
            t=i/40; points.append(((1-t)**2*tip[0]+2*(1-t)*t*pull[0]+t*t*end[0],(1-t)**2*tip[1]+2*(1-t)*t*pull[1]+t*t*end[1]))
    draw.polygon(points,fill=(255,255,255,255))
    return layer.resize((S,S),Image.LANCZOS)

def render():
    icon=background().convert('RGBA'); mark=logo(K)
    glow=mark.filter(ImageFilter.GaussianBlur(26)); glow.putalpha(glow.getchannel('A').point(lambda a:int(a*0.55)))
    icon.alpha_composite(glow); icon.alpha_composite(mark)
    return icon.convert('RGB')    # opaque: the App Store rejects icons with an alpha channel

def proof(icon,path):
    """The icon as iOS shows it: masked with rounded corners, at home-screen sizes down to 32 pixels."""
    sizes=[360,180,120,60,32]; sheet=Image.new('RGB',(sum(sizes)+40*(len(sizes)+1),440),(52,56,64)); x=40
    for s in sizes:
        small=icon.resize((s,s),Image.LANCZOS); mask=Image.new('L',(s*4,s*4),0)
        ImageDraw.Draw(mask).rounded_rectangle([0,0,s*4-1,s*4-1],radius=int(s*4*0.2237),fill=255)
        sheet.paste(small,(x,(440-s)//2),mask.resize((s,s),Image.LANCZOS)); x+=s+40
    sheet.save(path)

if __name__=='__main__':
    icon=render()
    out=ROOT/'Omen/Resources/Assets.xcassets/AppIcon.appiconset'; out.mkdir(parents=True,exist_ok=True)
    icon.save(out/'icon-1024.png',optimize=True)
    print('App icon written:',icon.size,icon.mode)
    if '--proof' in sys.argv:
        target=Path(sys.argv[sys.argv.index('--proof')+1]); proof(icon,target); print('Proof sheet written:',target)
