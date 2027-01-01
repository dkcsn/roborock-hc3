#!/bin/zsh
# Tests, then packs dist/Roborock-HC3-v<version>.fqa with the classic renderer switched on (needed for the SVG cards).
set -e
cd "${0:h}"; tests/run.sh
v=$(sed -n 's/^RR.VERSION = "\(.*\)"/\1/p' main.lua); out=dist/Roborock-HC3-v$v.fqa
mkdir -p dist; flua --tool pack main.lua -o $out -f --verify | tail -2
python3 -I - $out <<'P'
import json,sys
p=sys.argv[1]; d=json.load(open(p)); d["initialProperties"]["useUiView"]=False
json.dump(d,open(p,"w"),ensure_ascii=False,separators=(",",":")); print("useUiView=false ->",p)
P
