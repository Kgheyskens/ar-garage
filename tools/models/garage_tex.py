import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
OUT='/home/claude/ar-garage/unity/StreetForge/Assets/Resources/Garage/'
rng=np.random.default_rng(7)
FW,FD=0.32,0.40   # vloer in meter (x, z)
# ---- vloer: epoxy met flakes, gele vakken, gestreepte zone
W,H=1024,1280
base=0.30+0.03*rng.standard_normal((H,W))
base=np.clip(np.array(Image.fromarray((base*255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2)))/255,0,1)
img=np.stack([base*0.95,base*0.97,base*1.02],-1)
fl=rng.random((H,W))<0.004
img[fl]=rng.choice([[0.55,0.55,0.58],[0.15,0.15,0.16],[0.7,0.15,0.15]],size=fl.sum())
im=Image.fromarray((np.clip(img,0,1)*255).astype(np.uint8)); d=ImageDraw.Draw(im)
def px(x,z): return ((x+FW/2)/FW*W, (1-(z+FD/2)/FD)*H)
Y=(240,190,20)
x0,y0=px(-0.078,0.145); x1,y1=px(0.078,-0.145)
for k in range(5): d.rectangle([x0+k,y0+k,x1-k,y1-k],outline=Y)
# gestreepte zone achteraan (bij de muur)
za,zb=px(0,-0.165)[1],px(0,-0.20)[1]
for i in range(-20,60):
    xs=i*40
    d.polygon([(xs,zb),(xs+20,zb),(xs+20+ (zb-za),za),(xs+(zb-za),za)],fill=Y)
d.rectangle([0,za-4,W,za],fill=(20,20,20))
# dambordstrook vooraan
zc=px(0,0.20)[1]; zd=px(0,0.19)[1]
s=int(zd-zc)
for i in range(0,W,s):
    for r in range(2):
        if (i//s+r)%2==0: d.rectangle([i,zc+r*s/2,i+s,zc+(r+1)*s/2],fill=(235,235,235))
        else: d.rectangle([i,zc+r*s/2,i+s,zc+(r+1)*s/2],fill=(15,15,15))
f=ImageFont.truetype('/usr/share/fonts/truetype/google-fonts/Poppins-Bold.ttf',46)
tx,ty=px(-0.074,-0.13); d.text((tx,ty),'BAY 01',font=f,fill=Y)
im.rotate(180).save(OUT+'floor.png')   # 180° gedraaid: zo lees je alles rechtop vanaf de voorkant
# ---- achterwand met logo
W,H=1280,600
im=Image.new('RGB',(W,H),(118,121,126)); d=ImageDraw.Draw(im)
for x in range(0,W,160): d.line([(x,0),(x,H)],fill=(95,98,102),width=4)
n=(rng.standard_normal((H,W))*5).astype(int)
a=np.clip(np.array(im).astype(int)+n[...,None],0,255).astype(np.uint8); im=Image.fromarray(a); d=ImageDraw.Draw(im)
d.rectangle([0,int(H*0.62),W,int(H*0.62)+38],fill=(241,27,31))
d.rectangle([0,int(H*0.62)+44,W,int(H*0.62)+52],fill=(240,240,240))
d.rectangle([0,H-60,W,H],fill=(40,40,44))
logo=Image.open('/home/claude/ar-garage/assets/branding/logo.png').convert('RGBA').resize((300,300))
im.paste(logo,(W//2-150,40),logo)
f=ImageFont.truetype('/usr/share/fonts/truetype/google-fonts/Poppins-Bold.ttf',40)
d.text((60,int(H*0.62)-60),'PERFORMANCE GARAGE',font=f,fill=(235,235,235))
d.text((W-330,int(H*0.62)-60),'EST. 2026',font=f,fill=(235,235,235))
im.save(OUT+'wall.png')
# ---- gereedschapskast (voorkant)
W,H=256,320
im=Image.new('RGB',(W,H),(200,25,30)); d=ImageDraw.Draw(im)
rows=[0,40,80,130,190,260,320]
for a,b in zip(rows[:-1],rows[1:]):
    d.rectangle([10,a+6,W-10,b-4],fill=(185,20,26),outline=(120,10,14),width=3)
    d.rectangle([W//2-50,a+12,W//2+50,a+18],fill=(200,200,205))
im.save(OUT+'chest.png')
# ---- zachte schaduw (alpha), auto-vorm met donkere plekken onder de wielen
W,H=256,512
A=np.zeros((H,W))
yy,xx=np.mgrid[0:H,0:W]; u=(xx-W/2)/(W*0.40); v=(yy-H/2)/(H*0.44)
A=np.clip(1-(np.abs(u)**4+np.abs(v)**4),0,1)**0.8*0.55
for vz in (-0.272,0.285):   # wielposities (z/lengte)
    for sx in (-1,1):
        cx=W/2+sx*W*0.30; cy=H/2-vz*H*0.93
        A+=0.35*np.exp(-(((xx-cx)/(W*0.07))**2+((yy-cy)/(H*0.06))**2))
A=np.clip(A,0,0.85)
A=np.array(Image.fromarray((A*255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(8)))
rgba=np.zeros((H,W,4),np.uint8); rgba[...,3]=A
Image.fromarray(rgba,'RGBA').save(OUT+'shadow.png')
print('ok')
