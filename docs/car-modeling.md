# Car modeling for Roblox — knowledge doc

How we build good-looking cars for Projekt G.O.W.N.O. Written after a research pass (Dec 2026). Every
car model in `src/shared/Models/Cars/` follows this doc. Read it all before building a car.

## 1. What makes a car model look good (theory)

These rules come from car-design and game-art sources (see Sources). They matter more than detail count.

1. **Side view first.** The side profile carries the car: wheelbase, overhangs, cabin position, beltline.
   Lock length/width/height, wheel size and stance in a blockout before adding any detail.
2. **Proportions are measured in wheels.** Compacts have a wheelbase of about 3–3.25 wheel diameters, big sedans
   about 3.75, big SUVs about 3 (with bigger wheels). Overhangs follow the drivetrain: FWD = longer front overhang,
   RWD = short front, longer rear. Long overhangs make a car look heavy and old; short ones ("wheel at each corner") look modern.
3. **Stance = wheel size + arch gap + track.** Big wheels that fill the arches, small tyre-to-arch gap, and tyres
   flush with the body side give a planted look. Wheels sunk deep inside the body or tiny wheels make it look like a toy.
   In stylized games, slightly oversized wheels (+10–15%) look better than realistic ones.
4. **Dash-to-axle and cabin position.** The distance from the windshield base to the front axle: long = powerful RWD
   (sports, luxury, trucks with long hoods), short = economy/FWD/vans. Match it to the car type, don't exaggerate.
5. **Volumes.** One-box (van, bus), two-box (hatch, SUV, wagon), three-box (sedan: hood + cabin + trunk). Hood,
   cabin and trunk must balance. A tail-heavy or nose-heavy car looks wrong.
6. **Tumblehome.** The glasshouse (windows + roof) is narrower than the body. A cabin as wide as the body reads as a box.
7. **Lights are the eyes.** Headlights and taillights are the focal point of the face; give them housings, a lens,
   a DRL strip. A good face makes a simple body look designed.
8. **Readable, separate systems.** Body, wheels, glass, lights, interior are separate parts with separate materials
   (Neon lights, Glass windows, Metal chrome, SmoothPlastic paint). Wheels are their own group so they can spin.
9. **Believable first, stylized second.** Understand how the real vehicle is built (where the fifth wheel sits on a
   semi, where the fuel tank sits, what a tanker's catwalk is), then exaggerate what helps readability.
10. **Small details sell it, but only after the silhouette works:** mirrors, door lines, handles, wipers, exhaust tips,
    license plates, mud flaps, steps, grab handles. Never detail the interior before the exterior silhouette is right.

Roblox-specific feedback from DevForum "rate my car" threads: blocky cars look bland when they have no curves at
the arches and edges, wheels that are too small, flat single colours, no mirrors, no lights, concrete/sand materials
in the interior (use Fabric/SmoothPlastic), seats sitting on the floor, upright seat backs. Use brighter paint,
make wheels stand out, recline seats, add mirrors.

## 2. Roblox engine facts (verified)

- Unit = stud. A character is ~5 studs tall (R15). Typical games use ~3–3.5 studs per metre.
- `Cylinder` axis = local **X**. Axis along Z: `r = {0, 90, 0}`. Vertical: `r = {0, 0, 90}`. Size = `{length, d, d}`
  (Y and Z must be equal: a Cylinder can't be elliptical).
- `WedgePart`: full bottom face, tall face at **+Z**, slope runs down toward **−Z**. `r={0,180,0}` → slope faces +Z,
  `r={0,90,0}` → slope faces −X, `r={0,-90,0}` → slope faces +X. (Some online skills claim the opposite — they are wrong;
  our renderer and ModelSpec use this convention.)
- Rotations are `CFrame.Angles(rx, ry, rz)` in degrees, matrix Rx·Ry·Rz (same as three.js Euler 'XYZ').
  Rotation about X by +a tilts a part's top toward +Z (backwards): a windshield is `r = {+a, 0, 0}`.
- **Don't use CornerWedge** (orientation not verified in our renderer). Use Wedge, Block, Cylinder, Ball, Ellipsoid.
- `Ellipsoid` = Part + SpecialMesh Sphere: can be stretched non-uniformly (good for domes, rounded noses, tank heads).
- `Neon` glows but doesn't light anything (ModelSpec can add a PointLight with `light = {range, brightness}`).
- Glass material with transparency ~0.35 + dark blue-grey tint reads best; interior must exist behind it.
- Performance: part count matters about as much as triangles. A static showroom car of 150–400 parts is fine,
  a big rig with trailer up to ~900. Parts are anchored in the showroom; for driving, VehicleService welds them
  Massless to the chassis and builds its own physics wheels (skip `g = "wheel"` parts).
- Studs grid: snap to 0.05 or 0.1 to avoid gaps. Overlap parts slightly (0.02–0.05) instead of leaving seams.
  Coplanar overlapping faces z-fight: offset details 0.01–0.05 out of the surface.
- Unions/CSG (`SubtractAsync`) only work at runtime in Roblox and our renderer can't show them — we fake arch
  cut-outs with stepped slices + a dark wheel well + a radial arch lip (CarKit.lowerBody / archLip).

## 3. Tools and skills found online (and what we took from them)

- **Blender procedural car generators** (Vehicle Forge, Cargen, Vehicle Generator, Car Generator Stylized on
  Superhive): all compose a vehicle from categories — *type → body volumes → wheels/axles → equipment at fixed mount
  points (front, rear, roof, sides) → colour scheme → detail level* — with wheels and doors as separate pivot objects.
  We copy that architecture: `CarKit` = shared parts library, one generator per vehicle type, mount points from a manifest.
- **Claude skills**: `blender-skills/vehicle-artist` (blockout checklist: L/W/H, wheel size and stance, readable
  cabin silhouette, ground clearance, symmetry; separate body/wheels/glass/lights/interior; LODs; simple collision),
  `blender-3d-modeling` (bpy procedural scripts), `ohzw/roblox-dev-skills/building-3d-objects` (Roblox: geometric
  manifest header with named dimensions, relative positioning from an anchor, snap to a grid, anchored parts,
  validation pass), FP1's DevForum curvature guide (radial segments for arches, 0.25 increments, pivot spheres at joins).
- **Roblox Procedural Models (Studio beta)**: `ProceduralModel` + generator ModuleScript with Attributes. Beta,
  edit-time only, can't pass a wheel model into a car yet. Not used; our generators are plain ModuleScripts that
  return PartSpecs, which also works at runtime and in the offline renderer.
- No ready-made "Roblox car generator" skill exists; Blender MCP pipelines need MeshParts with uploaded asset IDs,
  which this project avoids (pure Parts, no asset IDs).

## 4. Our pipeline

```
src/shared/Models/Cars/CarKit.luau        shared building blocks (wheels, arches, rounded boxes, lamps, seats...)
src/shared/Models/Cars/<Name>.luau        one generator per car: returns { info, build(params) -> spec, samples }
src/shared/Models/ModelSpec.luau          spec -> Roblox Model (Parts only)
src/server/Showroom.server.luau           builds every car on the showroom platform
tools/cars/dump.sh  <gen.luau> <outdir>   runs a generator offline (luau CLI) -> <id>.json
tools/cars/render.js <outdir> <spec.json> renders 3 views (front 3/4, side, rear 3/4) with three.js -> <id>.png
```

Generator contract:

```lua
--!nonstrict
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Fuel Tanker", category = "tanker" } -- name shown on the showroom label
function G.build(p)
	local b = K.new()
	-- 1. manifest: named dimensions (no magic numbers below)
	-- 2. wheels  3. lower body + arches  4. upper body  5. glasshouse  6. face/rear  7. details  8. interior
	return b:spec(p.id, G.info.name, { dims = K.dims({ ... }) })
end
G.samples = { { id = "tanker_fuel", color = "#d8d8d8" } } -- first sample is shown in the showroom
return G
```

Offline loop (do it after every significant change):

```
export LUAU=/tmp/luau/luau
tools/cars/dump.sh src/shared/Models/Cars/<Name>.luau /tmp/cars/<you>/specs
node tools/cars/render.js /tmp/cars/<you>/png /tmp/cars/<you>/specs/<id>.json
# then look at the PNG (Read tool) and critique it against section 6
```

## 5. Scale and proportions (studs, our stylized scale ≈ 3.2 st/m, wheels +10–15%)

| type | length | body width | height | wheel r / width | wheelbase / axles |
|---|---|---|---|---|---|
| Family sedan (reference) | 15.6 | 6.6 | 5.75 | 1.3 / 1.0 | 9.2 |
| Executive sedan | 17.5–18 | 6.9 | 5.6 | 1.4 / 1.1 | 11 |
| Sport sedan / coupe | 15–16 | 6.9–7.2 | 4.3–4.8 | 1.35–1.45 / 1.2 | 9.5 |
| SUV | 16–16.5 | 7.0 | 6.6–7 | 1.6 / 1.2 | 9.6 |
| Pickup (crew cab) | 18–19 | 7.0 | 6.4 | 1.6 / 1.2 | 11.5 |
| Delivery van | 17–18 | 7.0 | 8.5 | 1.45 / 1.1 | 11 |
| City bus | 36–38 | 8.4 | 10.5 | 1.75 / 1.2 | 2 axles, 6.5 from each end |
| Semi tractor (sleeper) | 22–24 | 8.2 | 12.5 (+stacks) | 1.75 / 1.1, rear duals | steer + tandem drive |
| Cab-over box truck | 25–27 | 8.2 | 11.5 | 1.7 / 1.1, rear duals | 2–3 axles |
| Dump truck | 24–26 | 8.4 | 10.5 | 1.8 / 1.2 | 3 axles (steer + tandem) |
| Tanker semi-trailer | 38–42 | 8.0 | 10 (tank top) | 1.6 / 1.0 duals | 3 axles at the rear |
| Rigid tank truck | 26–30 | 8.2 | 10.5 | 1.75 / 1.1 | 3 axles |

Ground clearance: cars 0.6–0.9, SUV/pickup 1.1–1.4, trucks 1.2–1.6. Tyre outer face flush with the body side (±0.1).
A seated character needs ~4 studs of head room above the seat cushion; cabin floor ~ wheel-centre height.

Vehicle anatomy notes:
- **Semi tractor**: long hood (conventional) or flat face (cab-over), sleeper box behind the cab, chrome vertical
  exhaust stacks and air intakes behind the cab, saddle fuel tanks (chrome cylinders) between the axles, steps, grab
  handles, big bumper, sun visor, roof marker lights (amber), fifth wheel (dark horseshoe plate) over the drive axles,
  mud flaps behind the drive wheels.
- **Fuel tanker trailer (MC-306/DOT-406)**: aluminium/stainless tank with a flat-oval (elliptical) cross-section,
  rounded heads, 4–5 compartments each with a manhole dome on top, a full-length overturn rail along both top
  edges, catwalk on top, ladder at the rear, valves/piping and a cabinet on the right side underneath, hose tubes
  along the frame, landing gear legs at the front of the trailer, rear bumper (underride guard), red/white reflective
  tape, hazard placard (diamond, generic "3" flammable — no real company logos). Trailer kingpin sits on the tractor's fifth wheel.
- **LPG tanker**: round cross-section pressure vessel, white, hemispherical heads, single top platform.
- **City bus**: low floor, huge windows, doors on the right side (+X when front is −Z... our right = +X), destination
  display (orange Neon) at the front top, roof AC pods.

## 6. Quality checklist (self-review every render)

1. Silhouette from the side is recognisable as the vehicle type without any detail.
2. Wheels: correct size for the body, sit on the ground (y = r), tyre flush with the body side, arches round with a
   small gap, dark wheel well behind (no see-through), rims readable (spokes/disc visible).
3. Glasshouse narrower than the body; pillars present; windshield raked; interior (dash, seats, steering wheel)
   visible through glass; seats reclined.
4. Face: headlights with housing + lens + DRL; grille; bumper; plate. Rear: taillights, reverse lights, plate, exhaust.
5. At least 3 materials (paint SmoothPlastic, chrome Metal, glass Glass, lights Neon, trim black) and 2–3 paint
   tones (body colour + darker shade for creases/lips + accent).
6. No floating parts, no gaps, no z-fighting, nothing poking through glass or below y = 0.
7. Symmetric (use `K.sym`). Front = −Z.
8. No real brand names/logos/badges (generic round badge only). Names are our own.
9. Part count in budget (section 2).

## 7. Sources

- Hagerty, *Car Design Fundamentals* (wheelbase & overhangs; volumes & proportions; dash-to-axle).
- Car Design News, *What is stance and how do we achieve a good one?*
- 80.lv, *Vehicle Production for Games* (proportions first, believability then stylization, lights as eyes).
- BeamNG modding docs, *Vehicle art — modeling* (wheels at ride height, wheel segment counts, detail where visible).
- claudepluginhub `blender-skills/vehicle-artist`; snyk.io *Top Claude skills for 3D modeling*; `ohzw/roblox-dev-skills`
  `building-3d-objects` (+ platform-rules, spatial-patterns, validate.luau).
- Roblox DevForum: *Building curvature in Studio* (FP1), *Lowpoly cars looking bland*, *Opinions on these cars*,
  *140–150 mesh parts for one car*, *How can I get the direction a wedge is facing*, *Introducing Procedural Models*.
- Superhive: Vehicle Generator (procedural cartoon vehicles), Vehicle Forge, Cargen.
- Fire Engineering, *Gasoline tanker emergencies* (MC-306 anatomy); engineerfix.com tanker/tractor-trailer anatomy.
