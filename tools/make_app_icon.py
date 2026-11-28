"""Draw the app icon: the atomic O as a reduced silhouette with one clear orbit.

Black graphite ground, a brushed steel ring, a dark glass core and a narrow ice-blue orbit that runs behind
the ring at the back and in front of it at the front. Original artwork, no template, no transparency.
The geometry is the one of the mark in the app (Omen/UI/OmenMark.swift) and on the website
(Preview/buehne/omen-zeichen.js); Tests/test_pipeline.py compares the three.

Needs Pillow: pip install pillow. The generated PNG is committed, so this only runs when the icon changes.
With --proof FILE it also writes a sheet with the icon at home-screen sizes down to 32 pixels.
"""
from pathlib import Path
import math, random, sys
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT=Path(__file__).resolve().parents[1]
S=1024; K=3; B=S*K
# Mark geometry in units of a 224 x 224 box, centre in the middle.
RING_IN=50; RING_OUT=72; CORE=27; ORBIT_X=97; ORBIT_Y=37; ORBIT_TURN=12; BEAD_AT=160
UNIT=S/250                      # the orbit spans about 77 % of the icon: safe inside the rounded mask
WIRE=9                          # orbit stroke in units: stays above one pixel at 32 pixels
GRAPHITE=(10,11,13); ICE=(169,220,255)

def lerp(a,b,t): return tuple(round(a[i]+(b[i]-a[i])*t) for i in range(3))

def orbit_point(deg,scale):
    a=math.radians(deg); t=math.radians(ORBIT_TURN)
    x=ORBIT_X*math.cos(a); y=ORBIT_Y*math.sin(a)
    return (B/2+(x*math.cos(t)-y*math.sin(t))*scale, B/2+(x*math.sin(t)+y*math.cos(t))*scale)

def orbit_mask(start,end,width,scale):
    """Stroke along the orbit between two angles (0 = right, 90 = front), with round ends."""
    mask=Image.new('L',(B,B),0); d=ImageDraw.Draw(mask); steps=max(2,round(abs(end-start)*6))
    # A round brush stamped along the path: an even stroke without the joint artefacts of a wide polyline.
    for i in range(steps+1):
        x,y=orbit_point(start+(end-start)*i/steps,scale); d.ellipse((x-width/2,y-width/2,x+width/2,y+width/2),fill=255)
    return mask

def disc(radius,scale):
    mask=Image.new('L',(B,B),0); r=radius*scale
    ImageDraw.Draw(mask).ellipse((B/2-r,B/2-r,B/2+r,B/2+r),fill=255); return mask

def ring_mask(scale):
    # One closed ring. The seams between the four segments of the in-app mark are left out here:
    # together with the core they would read as a reticle, and at 32 pixels they are noise.
    return ImageChops.subtract(disc(RING_OUT,scale),disc(RING_IN,scale))

def brushed_steel():
    """Brushed metal: two bright lobes across the ring and fine concentric streaks. Computed small, then enlarged."""
    n=512; img=Image.new('RGB',(n,n)); px=img.load(); rng=random.Random(11)
    streak=[rng.uniform(-0.035,0.035) for _ in range(n)]
    for y in range(n):
        for x in range(n):
            dx=x-n/2+0.5; dy=y-n/2+0.5; angle=math.atan2(dy,dx); radius=math.hypot(dx,dy)
            light=0.63+0.21*math.cos(2*(angle-math.radians(-135)))+streak[min(n-1,int(radius*2))]
            px[x,y]=(round(255*light*0.87),round(255*light*0.93),round(255*min(1,light*1.0)))
    return img.resize((B,B),Image.BICUBIC)

def render():
    scale=UNIT*K
    # Ground: black graphite, a little lighter at the top, with a faint cold haze behind the mark.
    ground=Image.new('RGB',(1,256)); gp=ground.load()
    for y in range(256): gp[0,y]=lerp((22,25,30),(7,8,10),y/255)
    img=ground.resize((B,B),Image.BICUBIC)
    haze=disc(104,scale).filter(ImageFilter.GaussianBlur(64*K))
    img=Image.composite(Image.new('RGB',(B,B),(52,66,82)),img,haze.point(lambda v:int(v*0.22)))

    wire=WIRE*scale
    # The far half of the orbit first: ring and core cover it. It dims towards the back and meets the near half at full strength.
    parts=20
    for i in range(parts):
        a0=180+180*i/parts; a1=180+180*(i+1)/parts; depth=math.sin(math.radians((a0+a1)/2-180))
        img=Image.composite(Image.new('RGB',(B,B),lerp(ICE,GRAPHITE,0.46*depth)),img,orbit_mask(a0,a1,wire*(1-0.14*depth),scale))

    ring=ring_mask(scale)
    shadow=ring.filter(ImageFilter.GaussianBlur(9*K)).point(lambda v:int(v*0.55))
    img=Image.composite(Image.new('RGB',(B,B),(0,0,0)),img,ImageChops.offset(shadow,0,6*K))
    img=Image.composite(brushed_steel(),img,ring)
    # Bevel: a light line on the outer edge, a dark one on the inner edge.
    edge=ImageChops.subtract(disc(RING_OUT,scale),disc(RING_OUT-1.6,scale))
    img=Image.composite(Image.new('RGB',(B,B),(232,240,247)),img,ImageChops.multiply(edge,ring).point(lambda v:int(v*0.55)))
    inner=ImageChops.subtract(disc(RING_IN+1.8,scale),disc(RING_IN,scale))
    img=Image.composite(Image.new('RGB',(B,B),(18,21,26)),img,ImageChops.multiply(inner,ring).point(lambda v:int(v*0.7)))

    # Core: dark glass with a cold glint from the upper left.
    core=disc(CORE,scale)
    img=Image.composite(Image.new('RGB',(B,B),(13,16,21)),img,core)
    r=CORE*scale; glint=Image.new('L',(B,B),0)
    ImageDraw.Draw(glint).ellipse((B/2-r*0.74,B/2-r*0.80,B/2+r*0.10,B/2+r*0.02),fill=255)
    glint=ImageChops.multiply(glint.filter(ImageFilter.GaussianBlur(r*0.22)),core)
    img=Image.composite(Image.new('RGB',(B,B),ICE),img,glint.point(lambda v:int(v*0.78)))
    rim=ImageChops.subtract(core,disc(CORE-1.5,scale))
    img=Image.composite(Image.new('RGB',(B,B),(120,138,156)),img,rim.point(lambda v:int(v*0.8)))

    # The near half passes in front. A graphite gap on ring and core keeps over and under readable.
    body=ImageChops.lighter(disc(RING_OUT,scale),core)
    gap=ImageChops.multiply(orbit_mask(0,180,wire*1.9,scale),body)
    img=Image.composite(Image.new('RGB',(B,B),GRAPHITE),img,gap)
    front=orbit_mask(0,180,wire,scale)
    glow=front.filter(ImageFilter.GaussianBlur(10*K)).point(lambda v:int(v*0.45))
    img=Image.composite(Image.new('RGB',(B,B),(90,160,220)),img,glow)
    img=Image.composite(Image.new('RGB',(B,B),ICE),img,front)

    # The bead on the orbit.
    bx,by=orbit_point(BEAD_AT,scale); br=wire*0.92
    bead=Image.new('L',(B,B),0); ImageDraw.Draw(bead).ellipse((bx-br,by-br,bx+br,by+br),fill=255)
    img=Image.composite(Image.new('RGB',(B,B),(120,190,245)),img,bead.filter(ImageFilter.GaussianBlur(12*K)).point(lambda v:int(v*0.7)))
    img=Image.composite(Image.new('RGB',(B,B),(240,248,255)),img,bead)
    return img.resize((S,S),Image.LANCZOS)

def proof(icon,path):
    """The icon as iOS shows it: masked with rounded corners, at home-screen sizes down to 32 pixels."""
    sizes=[180,120,87,60,40,32]; pad=28
    width=pad+sum(s+pad for s in sizes); height=2*(180+2*pad)
    sheet=Image.new('RGB',(width,height),(242,242,247))
    ImageDraw.Draw(sheet).rectangle((0,height//2,width,height),fill=(0,0,0))
    for row in range(2):
        x=pad
        for s in sizes:
            small=icon.resize((s,s),Image.LANCZOS)
            mask=Image.new('L',(s*4,s*4),0); ImageDraw.Draw(mask).rounded_rectangle((0,0,s*4-1,s*4-1),radius=round(s*4*0.2237),fill=255)
            sheet.paste(small,(x,row*height//2+pad+(180-s)//2),mask.resize((s,s),Image.LANCZOS)); x+=s+pad
    path.parent.mkdir(parents=True,exist_ok=True); sheet.save(path,optimize=True)

def main():
    icon=render()
    out=ROOT/'Omen/Resources/Assets.xcassets/AppIcon.appiconset'; out.mkdir(parents=True,exist_ok=True)
    icon.save(out/'icon-1024.png',optimize=True)
    print('App icon written:',icon.size,icon.mode)
    if '--proof' in sys.argv:
        target=Path(sys.argv[sys.argv.index('--proof')+1]); proof(icon,target); print('Proof sheet written:',target)

if __name__=='__main__':main()
