#!/bin/bash
# usage: tools/cars/dump.sh src/shared/Models/Cars/<Gen>.luau <outdir>
#   -> <outdir>/<spec.id>.json for every sample. Needs the luau CLI ($LUAU or `luau` on PATH).
set -e
R=$(cd "$(dirname "$0")/../.." && pwd); GEN="$1"; OUT="$2"; mkdir -p "$OUT"
TMP=$(mktemp --suffix=.luau)
{ echo 'local json = (function()'; cat "$R/concept-art/tools/json.luau"; echo 'end)()';
  echo 'local CarKit = (function()'; cat "$R/src/shared/Models/Cars/CarKit.luau"; echo 'end)()';
  echo 'local script = { Parent = { CarKit = CarKit } } local function require(m) return m end';
  echo 'local gen = (function()'; cat "$GEN"; echo 'end)()';
  echo 'assert(type(gen.build)=="function" and type(gen.samples)=="table","gen must return {build=fn, samples={...}}")'
  echo 'local all={} for i,p in ipairs(gen.samples) do local s=gen.build(p) s.id=s.id or ("sample"..i) table.insert(all,s) end print(json(all))'; } > "$TMP"
"${LUAU:-luau}" "$TMP" > "$TMP.out"
python3 -I -c '
import json,sys
arr=json.load(open(sys.argv[1]))
for s in arr:
  p=sys.argv[2]+"/"+s["id"]+".json"; json.dump(s,open(p,"w"))
  xs=[q["p"][0] for q in s["parts"]]; print(p,len(s["parts"]),"parts")
' "$TMP.out" "$OUT"
rm -f "$TMP" "$TMP.out"
