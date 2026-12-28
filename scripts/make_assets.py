"""앱 아이콘과 테스트용 그림을 만들어요. 그림은 docs/prototype의 그리기 코드를 그대로 써요.

    pip install pillow playwright && playwright install chromium && python3 scripts/make_assets.py
"""
import base64, io, pathlib, tempfile
from PIL import Image
from playwright.sync_api import sync_playwright
ROOT = pathlib.Path(__file__).resolve().parent.parent
s=(ROOT/'docs/prototype/index.html').read_text(encoding='utf-8').replace("sample();size();requestAnimationFrame(frame);","sample();window.P=P;window.G=G;window.shot=shot;",1)
tmp=pathlib.Path(tempfile.mkdtemp())/'fx.html'
tmp.write_text(s,encoding='utf-8')
O=str(ROOT)+'/'
(ROOT/'Tests/Fixtures').mkdir(parents=True,exist_ok=True)
with sync_playwright() as p:
    b=p.chromium.launch();pg=b.new_page();pg.goto(tmp.as_uri())
    d=pg.evaluate("""()=>{const c=document.createElement('canvas'),out=[];const add=(p,y,i)=>{shot(c,p,480);out.push([c.toDataURL('image/jpeg',.85),y,i])};
    G.forEach((g,k)=>g.it.forEach((p,j)=>add(p,2024+k,900+k*100+j)));P.filter(p=>!p.o).filter((_,i)=>i%26==0).forEach((p,i)=>add(p,p.year,i));return out}""")
    for n,(u,y,i) in enumerate(d):
        im=Image.open(io.BytesIO(base64.b64decode(u.split(',')[1])));ex=Image.Exif();ex[0x8769]={0x9003:f'{y}:{(i%12)+1 if i<900 else 6:02d}:{(i%27)+1 if i<900 else 10+(i//100-9):02d} 11:{20 if i>=900 else i%60:02d}:{(i%100) if i>=900 else 0:02d}'}
        im.save(f'{O}Tests/Fixtures/{n:02d}.jpg',exif=ex,quality=80)
    pg.set_viewport_size({'width':1024,'height':1024})
    ic=pg.evaluate("""()=>{const c=document.createElement('canvas');c.width=c.height=1024;const x=c.getContext('2d');x.fillStyle='#eceae5';x.fillRect(0,0,1024,1024);const g=x.createRadialGradient(512,512,0,512,512,420);g.addColorStop(0,'#fff');g.addColorStop(.35,'#fff');g.addColorStop(1,'#fff0');x.fillStyle=g;x.fillRect(0,0,1024,1024);
     const C=['#e4472f','#2f83a5','#e0a03a','#2f6f63','#1b1a18','#e2a58f','#8fc7e2'];const L=[];for(let i=0;i<64;i++){const r=Math.sqrt(1-i/64*.93),a=i%2*Math.PI-r*4.1;const X=Math.cos(a)*r*430,Y=Math.sin(a)*r*430*.8,t=-.32;L.push([512+X*Math.cos(t)-Y*Math.sin(t),512+X*Math.sin(t)+Y*Math.cos(t),30+r*52,i])}
     L.sort((a,b)=>a[2]-b[2]).forEach(([a,b,s,i])=>{x.fillStyle=C[i*5%7];x.beginPath();x.roundRect(a-s/2,b-s/2,s,s,s*.14);x.fill()});return c.toDataURL()}""")
    Image.open(io.BytesIO(base64.b64decode(ic.split(',')[1]))).convert('RGB').save(O+'PhotoGalaxy/Assets.xcassets/AppIcon.appiconset/icon.png')
