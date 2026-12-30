"""python3 compare.py pages <got.json>   : did the app find the same as the PC version on the drawn pages?
   python3 compare.py site <log> a|b      : did the app read the test site through, in the right order, and nothing else?"""
import json,re,sys,pathlib,difflib
P=pathlib.Path(__file__).parent/"pages"; truth=json.load(open(P/"truth.json")); bad=[]
same=lambda s:re.sub(r"[^a-z0-9]","",s.lower())
if sys.argv[1]=="pages":
    got=json.load(open(sys.argv[2])); exp=json.load(open(P/"expected.json")); text=json.load(open(P/"text.json"))
    if "error" in got: sys.exit("the app stopped: "+got["error"])
    for k in("unglue","glue"):
        d=[(a,b) for a,b in zip(text[k],got[k]) if a!=b]; print(f"{k}: {len(text[k])-len(d)} of {len(text[k])} the same",d or ""); bad+=d
    def iou(a,b): i=max(0,min(a[2],b[2])-max(a[0],b[0]))*max(0,min(a[3],b[3])-max(a[1],b[1])); s=lambda c:(c[2]-c[0])*(c[3]-c[1]); return i/(s(a)+s(b)-i)
    for n,e in exp.items():
        g=got["pages"][n]; E,G=e["units"],g["units"]; ok=len(E)==len(G); low=1; diff=[]
        for a,b in zip(E,G):
            low=min(low,iou(a["box"],b["box"])); 
            if a["text"]!=b["text"]: diff.append((a["text"],b["text"]))
            if a["said"]!=b["said"] or a["free"]!=b["free"]: bad.append((n,"said/free",a["text"]))
            if len(b["words"])!=len(b["text"].split()): bad.append((n,"words",b["text"]))
        near=all(difflib.SequenceMatcher(None,x,y).ratio()>.9 for x,y in diff); 
        if not ok or low<.8 or not near or g["panels"]!=e["panels"]: bad.append((n,len(E),len(G),low,diff,e["panels"],g["panels"]))
        print(f"{n}: bubbles {len(G)} (PC {len(E)}), smallest overlap {low:.2f}, panels {g['panels']} (PC {e['panels']}), text the same {len(E)-len(diff)} of {len(E)} {diff or ''} | find {g['find']:.2f} s, order {g['order']:.2f} s, read {g['read']:.2f} s")
    print(f"models loaded in {got['load']:.1f} s, memory {got['memory']:.0f} MB")
else:
    log=open(sys.argv[2],encoding="utf8").read(); pages={"a":["rows","slanted","dark","double"],"b":["dark","strip","slanted"]}[sys.argv[3]]
    want=[same(i["text"]) for n in pages for i in truth[n]["items"] if i["read"]]; said=[same(m) for m in re.findall(r"^ *[\d.]+ say \d+ (.*)$",log,re.M)]
    match=[next((k for k,w in enumerate(want) if difflib.SequenceMatcher(None,w,s).ratio()>.85),None) for s in said]; hits=[k for k in match if k is not None]
    extra=[s for s,k in zip(said,match) if k is None]; missing=[w for k,w in enumerate(want) if k not in hits]; words=len(re.findall(r" word \d+ \d+",log))
    print(f"site {sys.argv[3]}: read {len(set(hits))} of {len(want)}, in order {hits==sorted(hits)}, twice {len(hits)-len(set(hits))}, not on the pages {extra}, missing {missing}, words lit {words} of {sum(len(i['text'].split()) for n in pages for i in truth[n]['items'] if i['read'])}, reached the end {'end' in log.split()}")
    if len(set(hits))<len(want) or hits!=sorted(hits) or len(hits)>len(set(hits)) or extra or "end" not in log.split(): bad.append("site")
if bad: sys.exit("NOT THE SAME: "+str(bad)[:3000])
print("all fine")
