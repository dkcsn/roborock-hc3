#!/bin/zsh
# Tests, then packs dist/Roborock-HC3-v<version>.fqa. Two things are adjusted for HC3:
# the classic renderer is switched on (needed for the SVG cards), and every row gets a name and no spacer, so hidden rows leave no empty space.
set -e
cd "${0:h}"; tests/run.sh
v=$(sed -n 's/^RR.VERSION = "\(.*\)"/\1/p' main.lua); out=dist/Roborock-HC3-v$v.fqa
mkdir -p dist; flua --tool pack main.lua -o $out -f --verify | tail -2
python3 -I - $out <<'P'
import json,sys
p=sys.argv[1]; d=json.load(open(p)); ip=d["initialProperties"]; ip["useUiView"]=False
body=ip["viewLayout"]["$jason"]["body"]["sections"]; rows=[]
def leaves(x):
    if x["type"]=="space": return []
    return [l for c in x["components"] for l in leaves(c)] if "components" in x else [x]
for item in body["items"]:
    c=leaves(item)
    rows.append({"type":"horizontal" if len(c)>1 else "vertical","name":"row_"+c[0]["name"],"visible":any(l["visible"] for l in c),"style":{"weight":"1.2"},"components":c})
body["items"]=rows
json.dump(d,open(p,"w"),ensure_ascii=False,separators=(",",":")); print(len(rows),"rows, useUiView=false ->",p)
P
(cd dist && shasum -a 256 *.fqa > SHA256SUMS)
