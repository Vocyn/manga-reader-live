"""Draws test pages like a manga: panels (also slanted), balloons that touch, black panels, a double page, tight lettering. Everything is drawn and
written here, no page of any real comic. Writes pages/*.png and the right reading order into pages/truth.json. Free fonts (OFL)."""
import json,random,math,pathlib
from PIL import Image,ImageDraw,ImageFont
H=pathlib.Path(__file__).parent; F=lambda n,s:ImageFont.truetype(str(H/"fonts"/(n+".ttf")),s); random.seed(3); truth={}
def wrap(t,f,most):
    out=[""]
    for w in t.split():
        if out[-1] and f.getlength(out[-1]+" "+w)>most: out.append(w)
        else: out[-1]=(out[-1]+" "+w).strip()
    return out
class Page:
    def __init__(s,name,w,h,paper="white"): s.name,s.w,s.h=name,w,h; s.im=Image.new("RGB",(w,h),paper); s.d=ImageDraw.Draw(s.im); s.list=[]
    def panel(s,pts,fill="#cfd6dc",art=True):
        if len(pts)==2: (a,b),(c,e)=pts; pts=[(a,b),(c,b),(c,e),(a,e)]
        m=Image.new("L",s.im.size,0); ImageDraw.Draw(m).polygon(pts,fill=255); p=Image.new("RGB",s.im.size,fill); q=ImageDraw.Draw(p); x0,y0,x1,y1=min(x for x,_ in pts),min(y for _,y in pts),max(x for x,_ in pts),max(y for _,y in pts)
        if art:
            for _ in range(9): a=random.uniform(x0,x1); b=random.uniform(y0,y1); r=random.uniform(20,130); q.ellipse((a-r,b-r*1.3,a+r,b+r),outline="#30343a",width=3,fill=random.choice(("#e9d9c4","#8b98a8","#5d6b7c","#b7c6b0",None)))
            for _ in range(22): a=random.uniform(x0,x1); q.line((a,y0,a+random.uniform(-90,90),y1),fill="#6b7580",width=1)
        s.im.paste(p,(0,0),m); s.d.line(pts+[pts[0]],fill="black",width=5)
    def say(s,cx,cy,t,font="ComicNeue-Bold",size=25,most=190,kind="round",ink="black",read=True):
        f=F(font,size); ls=wrap(t,f,most); lh=int(size*1.12); tw=max(f.getlength(l) for l in ls); th=lh*len(ls); a,b=tw/2+(34 if kind=="round" else 20),th/2+(30 if kind=="round" else 18)
        if kind=="round": s.d.ellipse((cx-a*1.12,cy-b*1.15,cx+a*1.12,cy+b*1.15),fill="white",outline="black",width=4)
        if kind=="spiky": s.d.polygon([(cx+a*(1.45 if i%2 else 1.12)*math.cos(i*math.pi/14),cy+b*(1.75 if i%2 else 1.25)*math.sin(i*math.pi/14)) for i in range(28)],fill="white",outline="black",width=4)
        if kind=="box": s.d.rectangle((cx-a,cy-b,cx+a,cy+b),fill="#fffbe8",outline="black",width=4)
        for i,l in enumerate(ls): s.d.text((cx-f.getlength(l)/2,cy-th/2+i*lh),l,font=f,fill=ink,stroke_width=5 if kind=="sound" else 0,stroke_fill="black")
        s.list.append(dict(text=t,box=[cx-tw/2,cy-th/2,cx+tw/2,cy+th/2],read=read))
    def save(s): s.im.save(H/"pages"/(s.name+".png"),optimize=True); truth[s.name]=dict(right=not s.name.startswith("strip"),items=s.list)
p=Page("rows",1080,1620); p.panel([(560,40),(1040,520)]); p.panel([(40,40),(530,520)]); p.panel([(40,560),(1040,1030)]); p.panel([(700,1070),(1040,1580)]); p.panel([(40,1070),(670,1580)])
p.say(920,150,"THE TRAIN LEFT WITHOUT US."); p.say(680,390,"AGAIN? THAT'S THE THIRD TIME."); p.say(400,150,"I TOLD YOU TO SET TWO ALARMS!"); p.say(180,400,"I DID. I SLEPT THROUGH BOTH OF THEM.")
p.say(860,690,"THERE IS ANOTHER WAY INTO THE CITY."); p.say(860,850,"BUT NOBODY HAS USED IT FOR YEARS."); p.say(300,720,"AND WHY IS THAT?",kind="spiky",font="Bangers-Regular",size=34); p.say(560,960,"RUMBLE",kind="sound",font="Bangers-Regular",size=80,ink="#ffd23c",read=False)
p.say(870,1190,"BECAUSE OF THE THING IN THE TUNNEL.",most=170); p.say(520,1180,"WHAT THING?"); p.say(230,1450,"YOU'LL HEAR IT BEFORE YOU SEE IT."); p.save()
p=Page("slanted",1080,1620); p.panel([(600,40),(1040,40),(1040,600),(420,600)]); p.panel([(40,40),(560,40),(380,600),(40,600)],fill="#e7dfd2"); p.panel([(40,650),(1040,650),(1040,980),(40,1110)],fill="#d9d2e4"); p.panel([(40,1160),(1040,1030),(1040,1580),(40,1580)])
p.say(870,160,"KEEP YOUR VOICE DOWN."); p.say(660,480,"IT CAN SMELL FEAR, YOU KNOW."); p.say(360,150,"THAT ISN'T FUNNY."); p.say(190,430,"WHO SAID I WAS JOKING?")
p.say(860,790,"LISTEN. THE WATER HAS STOPPED.",font="ComicRelief-Bold",size=23); p.say(250,900,"SO HAVE THE RATS.",font="ComicRelief-Bold",size=23); p.say(840,1200,"RUN!!",kind="spiky",font="Bangers-Regular",size=54); p.say(300,1420,"NOT THAT WAY! LEFT, GO LEFT!",kind="spiky",font="Bangers-Regular",size=32); p.save()
p=Page("dark",1080,1620,"black"); p.panel([(60,60),(1020,640)],fill="#3a4250"); p.panel([(60,1000),(1020,1560)],fill="#3a4250")
p.say(840,190,"THREE DAYS LATER...",kind="box",font="ComicNeue-BoldItalic"); p.say(260,470,"ARE WE STILL ALIVE?"); p.say(540,820,"I COULD NOT FEEL MY HANDS, BUT I COULD STILL HEAR HER VOICE.",kind="none",ink="white",most=420,size=30); p.say(820,1150,"MORE OR LESS. YOU SNORE, BY THE WAY."); p.say(250,1420,"I DO NOT!",kind="spiky",font="Bangers-Regular",size=40); p.save()
p=Page("double",2160,1620); p.panel([(1130,40),(2120,780)]); p.panel([(1130,830),(2120,1580)]); p.panel([(40,40),(1030,780)]); p.panel([(40,830),(1030,1580)])
for x,y,t in((1880,180,"THIS MAP IS WRONG."),(1330,560,"NO, YOU ARE HOLDING IT UPSIDE DOWN."),(1900,960,"OH. THEN THE SEA IS ON THE OTHER SIDE."),(1360,1380,"WHICH MEANS THE SHIP IS TOO."),(820,170,"HOW FAR CAN YOU SWIM?"),(240,540,"I WAS HOPING YOU WOULD NOT ASK."),(800,980,"WE HAVE TWENTY MINUTES."),(260,1400,"THEN STOP TALKING AND HELP ME WITH THIS ROPE.")): p.say(x,y,t,size=30,most=260)
p.save()
p=Page("strip",1080,5200); y=200
for i,(t,k) in enumerate((("THE GATE OPENED AT MIDNIGHT.","box"),("STAY BEHIND ME.","round"),("YOU SAID THAT LAST TIME, AND THEN YOU FELL INTO A HOLE.","round"),("ONE HOLE. IT WAS ONE HOLE!","spiky"),("WARNING: YOUR HEALTH IS LOW.","box"),("THANKS, I NOTICED.","round"),("DOES IT ALWAYS TALK TO YOU LIKE THAT?","round"),("ONLY WHEN IT IS WORRIED.","round"),("LOOK UP. SLOWLY.","round"),("OH NO.","spiky"))):
    if i%2: p.panel([(0,y-60),(1080,y+300)])
    p.say((300,760,540)[i%3],y+110,t,kind=k,size=36,most=330,font="Bangers-Regular" if k=="spiky" else "ComicNeue-Bold"); y+=490
p.save(); json.dump(truth,open(H/"pages/truth.json","w"),indent=1); print({k:len(v["items"]) for k,v in truth.items()})
