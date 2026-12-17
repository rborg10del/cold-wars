import json,sys,math
from PIL import Image,ImageDraw,ImageFont
d=json.load(open(sys.argv[1])); outdir=sys.argv[2]
S=2  # px per stud
CUT={'NoseStage':120}
import json as _j,os as _o
ANN=_j.load(open(_o.path.join(_o.path.dirname(__file__),'ann.json'))) if _o.path.exists(_o.path.join(_o.path.dirname(__file__),'ann.json')) else {}
def render(name,m):
    xs=[];zs=[]
    for p in m['parts']:
        if p['c'] and p['t']<1:
            xs.append(p['p'][0]); zs.append(p['p'][2])
    minx,maxx=min(xs)-40,max(xs)+40; minz,maxz=min(zs)-40,max(zs)+40
    minx=max(minx,-400); maxx=min(maxx,400); minz=max(minz,-560); maxz=min(maxz,560)
    W=int((maxx-minx)*S); H=int((maxz-minz)*S)
    img=Image.new('RGB',(W,H),(18,18,24)); dr=ImageDraw.Draw(img,'RGBA')
    def px(x,z): return ((x-minx)*S,(z-minz)*S)  # +Z down (attackers bottom), core at top
    parts=sorted(m['parts'],key=lambda p:p['p'][1])
    for p in parts:
        if p['t']>=0.95 and p['c']: continue
        x,y,z=p['p']; sx,sy,sz=p['s']; r=p['r']; l=p['l']
        # up vector = l x r
        up=(l[1]*r[2]-l[2]*r[1], l[2]*r[0]-l[0]*r[2], l[0]*r[1]-l[1]*r[0])
        top=y+abs(r[1])*sx/2+abs(up[1])*sy/2+abs(l[1])*sz/2
        bottom=y-(abs(r[1])*sx/2+abs(up[1])*sy/2+abs(l[1])*sz/2)
        if top<-30 and p['c']: continue
        if bottom>CUT.get(name,1e9): continue

        ax=[(r[0]*sx/2,r[2]*sx/2),(up[0]*sy/2,up[2]*sy/2),(l[0]*sz/2,l[2]*sz/2)]
        # footprint: convex hull of 8 corners projected
        pts=[]
        for a in(-1,1):
            for b in(-1,1):
                for c in(-1,1):
                    pts.append((x+a*ax[0][0]+b*ax[1][0]+c*ax[2][0], z+a*ax[0][1]+b*ax[1][1]+c*ax[2][1]))
        # hull
        pts=sorted(set(pts))
        def cross(o,a,b):return (a[0]-o[0])*(b[1]-o[1])-(a[1]-o[1])*(b[0]-o[0])
        lo=[];hi=[]
        for q in pts:
            while len(lo)>=2 and cross(lo[-2],lo[-1],q)<=0: lo.pop()
            lo.append(q)
        for q in reversed(pts):
            while len(hi)>=2 and cross(hi[-2],hi[-1],q)<=0: hi.pop()
            hi.append(q)
        hull=lo[:-1]+hi[:-1]
        if len(hull)<3: continue
        poly=[px(*q) for q in hull]
        if p['c']:
            h=max(0,min(1,(top+10)/80))
            col=(int(60+170*h),int(70+120*h),int(90+60*(1-h)),255)
            dr.polygon(poly,fill=col,outline=(10,10,14,255))
        else:
            c=p['col']; dr.polygon(poly,fill=(int(c[0]*255),int(c[1]*255),int(c[2]*255),40))
    f=ImageFont.load_default()
    try: big=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',18); small=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',14)
    except Exception: big=small=f
    for o in list(m.get('control') or []):
        cx,cz=px(o['p'][0],o['p'][2]); rr=o['r']*S
        dr.ellipse([cx-rr,cz-rr,cx+rr,cz+rr],outline=(80,230,230,200),width=2)
        dr.text((cx+rr+3,cz-8),'Dom '+str(o['id']),fill=(120,240,240,255),font=small)
    for o in list(m['objectives'] or []):
        cx,cz=px(o['p'][0],o['p'][2]); rr=o['r']*S
        dr.ellipse([cx-rr,cz-rr,cx+rr,cz+rr],outline=(255,220,60,255),width=4)
        dr.text((cx-6,cz-10),str(o['id']),fill=(255,240,120,255),font=big)
    for (lx,lz,text) in ANN.get(name,[]):
        cx,cz=px(lx,lz); bb=dr.textbbox((cx,cz),text,font=small,anchor='mm')
        dr.rectangle([bb[0]-3,bb[1]-2,bb[2]+3,bb[3]+2],fill=(0,0,0,170)); dr.text((cx,cz),text,fill=(255,255,255,255),font=small,anchor='mm')
    for s in (m['spawns'] or []):
        cx,cz=px(s['p'][0],s['p'][2])
        col=(90,170,255,255) if s['team']=='Immune' else (120,230,70,255)
        dr.ellipse([cx-4,cz-4,cx+4,cz+4],fill=col)
    for gz in range(int(minz//100)*100,int(maxz)+1,100):
        y=(gz-minz)*S; dr.line([(0,y),(W,y)],fill=(255,255,255,25)); dr.text((2,y+2),f"z={gz}",fill=(200,200,200,160),font=f)
    for gx in range(int(minx//100)*100,int(maxx)+1,100):
        x=(gx-minx)*S; dr.line([(x,0),(x,H)],fill=(255,255,255,25)); dr.text((x+2,2),f"x={gx}",fill=(200,200,200,160),font=f)
    img.save(f"{outdir}/{name}.png")
    print(name,W,H)
for k,v in d.items(): render(k,v)
