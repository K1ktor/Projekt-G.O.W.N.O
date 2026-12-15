#!/bin/bash
# usage: dump.sh path/to/gen.luau outdir   -> writes <outdir>/<spec.id>.json for every sample
set -e
D=$(dirname "$0"); GEN="$1"; OUT="$2"; mkdir -p "$OUT"
TMP=$(mktemp --suffix=.luau)
{ echo 'local json = (function()'; cat "$D/json.luau"; echo 'end)()';
  echo 'local gen = (function()'; cat "$GEN"; echo 'end)()';
  echo 'assert(type(gen.build)=="function" and type(gen.samples)=="table","gen must return {build=fn, samples={...}}")'
  echo 'local all={} for i,p in ipairs(gen.samples) do local s=gen.build(p) s.id=s.id or ("sample"..i) table.insert(all,s) end print(json(all))'; } > "$TMP"
"${LUAU:-luau}" "$TMP" > "$TMP.out"
python3 -I -c '
import json,sys
arr=json.load(open(sys.argv[1]))
for s in arr:
  p=sys.argv[2]+"/"+s["id"]+".json"; json.dump(s,open(p,"w")); print(p,len(s["parts"]),"parts")
' "$TMP.out" "$OUT"
rm -f "$TMP" "$TMP.out"
