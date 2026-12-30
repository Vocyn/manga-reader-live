"""Runs the PC version (class Lite, outside this repository) on the drawn pages and writes what it finds. The app must find the same.
python expected.py <folder with reader.py>. Also makes the word lists and the table of signs for the app."""
import sys,json,pathlib,cv2,numpy as np
H=pathlib.Path(__file__).parent; T=pathlib.Path(sys.argv[1]).resolve(); sys.path.insert(0,str(T)); import reader as R
out=H.parent/"ios/Resources"; f=R.Finder(threads=4); w=R.Lite(4)
json.dump([[i,x] for i,x in w.signs],open(out/"signs.json","w",encoding="utf8"),ensure_ascii=False)
(out/"words.txt").write_bytes("\n".join(sorted({x for x in R.KNOWN if x.isascii() and x})).encode()); (out/"common.txt").write_bytes((T/"models/freq_en.txt").read_bytes().replace(b"\r",b""))
truth=json.load(open(H/"pages/truth.json")); res={}
for n,t in truth.items():
    im=cv2.imread(str(H/f"pages/{n}.png")); found=f.look(im); fr=R.panels(im); us=R.order(R.units(found),fr,t["right"]); L=[]
    for u in us: u["text"],u["lines"]=w.read(im,u["box"]); L.append(dict(box=[round(float(v),1) for v in u["box"]],text=u["text"],sure=round(float(np.mean([l["s"] for l in u["lines"]])) if u["lines"] else 0,3),free=u["free"],said=bool(R.speak(u))))
    res[n]=dict(size=[im.shape[1],im.shape[0]],panels=len(fr),units=L)
    # against what was drawn
    c=lambda b:((b[0]+b[2])/2,(b[1]+b[3])/2); hit=[]
    for i,x in enumerate(t["items"]):
        a=c(x["box"]); k=next((j for j,u in enumerate(L) if u["box"][0]<=a[0]<=u["box"][2] and u["box"][1]<=a[1]<=u["box"][3]),None); hit.append(k)
        if x["read"] and (k is None or L[k]["text"].replace(" ","").lower()!=x["text"].replace(" ","").lower() or not L[k]["said"]): print("  ",n,x["text"],"->",None if k is None else (L[k]["text"],L[k]["said"]))
    seq=[k for x,k in zip(t["items"],hit) if x["read"] and k is not None]; print(n,"panels",len(fr),"found",sum(k is not None for x,k in zip(t["items"],hit) if x["read"]),"of",sum(x["read"] for x in t["items"]),"in order" if seq==sorted(seq) else f"ORDER {seq}","extra said",[u["text"] for j,u in enumerate(L) if u["said"] and j not in seq])
json.dump(res,open(H/"pages/expected.json","w"),indent=1)
# word clean-up on its own
cases=["BUTIFI","OFTHE","MATTERIFI'M","WE'RENOT","CALLED'STAND","MOLNTAIN","GLY","COLLDN'T","SLIDDENLY","WEKAPIPO","HIGUMA","O'CLOCK","Y'ALL","WOULD'VE","WAIT,SO WHICH\u2026 ONE?!","I'MSURE","Hereva","CAF\u00c9"]
lines=[["CON-","SCIENCE"],["MUSHROOM-","THINGIES"],["WELL--","MAYBE"],["  A ","B "]]
json.dump(dict(unglue=[[c,R.unglue(c)] for c in cases],glue=[[l,R.glue(l)] for l in lines]),open(H/"pages/text.json","w"),indent=1)
