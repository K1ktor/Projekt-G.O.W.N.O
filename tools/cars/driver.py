# usage: python3 -I tools/cars/driver.py spec.json out.json
# Adds a seated R15 mannequin (orange, scale 1.0) at the driver seat from spec.meta (seatX/seatY/seatZ)
# so the render shows whether the head clears the roof. Head top = seat top + 3.7 studs.
import json, sys
s = json.load(open(sys.argv[1]))
m = s.get("meta", {})
x, y, z = m.get("seatX", 0), m["seatY"], m["seatZ"]
top = y + 0.3  # VehicleSeat is 0.6 tall, centred on seatY
C = "#ff8a00"
def P(n, size, p, c=C):
    s["parts"].append({"n": "Dummy" + n, "s": "Block", "size": size, "p": p, "c": c, "m": "SmoothPlastic", "g": "dummy"})
P("Seat", [2, 0.6, 2], [x, y, z], "#ff00ff")
P("LowerTorso", [2, 0.4, 1], [x, top + 0.6, z + 0.2])
P("UpperTorso", [2, 1.6, 1], [x, top + 1.6, z + 0.2])
P("Head", [1.2, 1.2, 1.2], [x, top + 3.1, z + 0.2], "#ffcc66")
for sx in (-0.5, 0.5):
    P("Thigh", [0.95, 0.7, 1.6], [x + sx, top + 0.35, z - 0.6])
    P("Shin", [0.9, 1.6, 0.8], [x + sx, top - 0.3, z - 1.45])
    P("Arm", [0.9, 1.7, 0.9], [x + sx * 3.0, top + 1.45, z + 0.1])
s["id"] = s["id"] + "_driver"
json.dump(s, open(sys.argv[2], "w"))
print("head top y =", round(top + 3.7, 2))
