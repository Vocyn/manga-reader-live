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
elif sys.argv[3]=="hands":
    L=[(float(a),b) for a,b in re.findall(r"^ *([\d.]+) (.*)$",open(sys.argv[2],encoding="utf8").read(),re.M)]
    if not any(x.startswith("hand ") for _,x in L): sys.exit("NOT THE SAME: the reading never started")
    def part(name,k=0):
        """what happened from a press to its end; at = the bubble that was being read when it was pressed"""
        global at; i=[n for n,(t,x) in enumerate(L) if re.fullmatch("hand "+re.escape(name)+r" @\d+",x)][k]; j=next((n for n in range(i+1,len(L)) if L[n][1].startswith("after ")),len(L)); at=int(L[i][1].split("@")[1]); return L[i][0],L[i+1:j],L[j][1] if j<len(L) else ""
    def test(what,ok): print(("fine  " if ok else "WRONG ")+what); 0 if ok else bad.append(what)
    says=lambda l:[int(x.split()[1]) for _,x in l if x.startswith("say ")]; w=lambda l:[t for t,x in l if x.startswith("word ")]
    t,l,a=part("pause"); test("pause: silent, and stays paused",len([x for x in w(l) if x>t+.35])<2 and a.endswith("paused"))
    t,l,a=part("resume"); test("resume: goes on",bool(w(l)))
    t,l,a=part("skip"); test("skip: next bubble",says(l)[:1]==[at+1] and bool(w(l)))
    t,l,a=part("back"); test("back: bubble before",says(l)[:1]==[max(0,at-1)] and bool(w(l)))
    t,l,a=part("tap 8"); test("tap: reads from there",says(l)[:1]==[8])
    t,l,a=part("back over a sound"); test("back, over a sound that is not read",says(l)[:1]==[6 if at==8 else at-1] and bool(w(l)))
    for k in range(3): t,l,a=part("three quick presses",k); s=[x for x in l if x[1].startswith("say ")]; test(f"three quick presses, time {k+1}: speaks",bool(s) and any(x>=s[min(2,len(s)-1)][0] for x in w(l)))
    t,l,a=part("tap 2 in the pause"); test("tap while paused: reads from there",says(l)[:1]==[2] and bool(w(l)))
    for k in range(4): t,l,a=part("skip in the pause",k); test(f"skip while paused, time {k+1}: speaks",bool(says(l)) and bool(w(l)))
    for k in range(3):
        t,l,a=part("pause as it starts",k); test(f"paused as a bubble starts, time {k+1}: silent",len(w(l))<2 and a.endswith("paused"))
        t,l,a=part("go on after that",k); test(f"goes on after that, time {k+1}",bool(w(l)) and a.endswith("reading"))
    t,l,a=part("scroll to the third page"); d={same(i["text"]) for i in truth["dark"]["items"]}; test("scrolled by hand: reads what is on the screen",any(same(x.split(" ",2)[2]) in d for _,x in l if x.startswith("say ")))
    t,l,a=part("other direction"); s=[same(x.split(" ",2)[2]) for _,x in l if x.startswith("say ")]; test("starts again after changing the direction",bool(s))
    t,l,a=part("load again"); test("loading again stops it",a.endswith("idle") and not [x for x in w(l) if x>t+.35])
    t,l,a=part("play again"); test("play after loading again",bool(says(l)) and a.endswith("reading"))
    slow=[next((u-t for u,y in L[i+1:] if y.startswith(("word ","say ","hand ")) and y.startswith("word ")),0) for i,(t,x) in enumerate(L) if x.startswith("say ")]; print(f"slowest first word {max(slow):.1f} s;",*[x for _,x in L if x.startswith("voice restarted")])
else:
    log=open(sys.argv[2],encoding="utf8").read(); pages={"a":["rows","slanted","dark","double"],"b":["dark","strip","slanted"]}[sys.argv[3]]
    want=[same(i["text"]) for n in pages for i in truth[n]["items"] if i["read"]]; said=[same(m) for m in re.findall(r"^ *[\d.]+ say \d+ (.*)$",log,re.M)]
    match=[next((k for k,w in enumerate(want) if difflib.SequenceMatcher(None,w,s).ratio()>.85),None) for s in said]; hits=[k for k in match if k is not None]
    extra=[s for s,k in zip(said,match) if k is None]; missing=[w for k,w in enumerate(want) if k not in hits]; words=sum(len(set(re.findall(r" word \d+ (\d+)",p))) for p in re.split(r" say ",log)[1:]); again=len(re.findall(" again ",log))
    print(f"site {sys.argv[3]}: read {len(set(hits))} of {len(want)}, in order {hits==sorted(hits)}, twice {len(hits)-len(set(hits))}, not on the pages {extra}, missing {missing}, words lit {words} of {sum(len(i['text'].split()) for n in pages for i in truth[n]['items'] if i['read'])}, reached the end {'end' in log.split()}, looked again {again} times")
    if len(set(hits))<len(want) or hits!=sorted(hits) or len(hits)>len(set(hits)) or extra or "end" not in log.split(): bad.append("site")
if bad: sys.exit("NOT THE SAME: "+str(bad)[:3000])
print("all fine")
