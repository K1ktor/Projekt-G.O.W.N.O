# Staszek concept pipeline — brief for variant agents

Game: Roblox tycoon "Influencer Crates" — players roll FICTIONAL parody influencers from crates, they stand in the
player's base and "record reels" for money; players drive cars and steal each other's influencers. Tone: loud,
funny, colourful, TikTok/YouTube parody, readable from far away, kid-friendly. Everything in-game is built from
plain Roblox Parts in code (no meshes, no image/asset IDs). Your concept IS the production model: you write a
pure-Luau generator that outputs a PartSpec, the gallery renders it 1:1, and the game builds it 1:1 with ModelSpec.

## PartSpec (what your generator returns)
spec = { id = "snake_case_unique", title = "Short display name", parts = { part, part, ... } }
part = {
  n = "Name",                 -- descriptive, unique-ish
  s = "Block"|"Ball"|"Cylinder"|"Wedge"|"CornerWedge"|"Ellipsoid",   -- default Block
  size = {x,y,z},             -- studs
  p = {x,y,z},                -- centre position, model space
  r = {rxDeg, ryDeg, rzDeg},  -- optional, Roblox CFrame.Angles order (same as three.js Euler XYZ)
  c = "#rrggbb",
  m = "SmoothPlastic"|"Plastic"|"Neon"|"Metal"|"Glass"|"Fabric"|"Wood"|"Foil"|"Marble"|"Concrete"|"ForceField"|..., -- Enum.Material name, default SmoothPlastic
  t = 0..1,                   -- transparency, optional
  g = "group",                -- optional animation group tag (see asset brief)
}
Shape rules (Roblox semantics!):
- Ball: always a sphere with diameter = min(size). For egg/oval shapes use Ellipsoid (stretched sphere, any size).
- Cylinder: axis is the part's LOCAL X axis. size.x = length, diameter = min(size.y,size.z). Upright pole => r={0,0,90}.
- Wedge: full bottom face; tall vertical face at +Z (back); slope faces -Z (front) and up. Rotate for other directions.
- CornerWedge: avoid unless you check it renders as you want.
- Neon glows (unlit, bright). Glass default is semi-transparent.
Model space: ground is y = 0, FRONT FACES -Z, +X is the model's left-hand side as seen from the front camera... (just
check the render: the left image is the front 3/4 view, middle is side, right is back 3/4).

## Generator file contract (pure Luau, NO Roblox APIs: no Color3/Vector3/CFrame/Instance/game)
-- gen.luau
local G = {}
function G.build(params) ... return spec end
G.samples = { {params...}, {params...} }   -- each produces one spec; spec.id must be unique per sample
return G
Helper functions, loops, math are fine. Keep it one file. Use string colours "#rrggbb" (write your own hex/darken helpers).

## Tools
- Dump specs:   ~/staszek/tools/dump.sh <your gen.luau> <your outdir>      (runs your gen with the Luau CLI)
- Render PNG:   node ~/staszek/tools/render.js <spec.json> <out.png>      (3 views: front 3/4 | side | back 3/4)
- Look at the PNG with the Read tool. Iterate until it looks GOOD — at least 2 render/fix rounds. Check for
  floating/misaligned parts, z-fighting (coplanar overlapping faces -> offset by 0.02+), wrong cylinder axis.

## Deliverables (in your variant folder)
- gen.luau  (final generator)
- <id>.json + <id>.png for every sample
- notes.md: line 1 = variant name (2-4 words, Polish or English, catchy); then 2-3 sentences in casual Polish
  pitching the style to the game owner; then part counts per sample.
Do not edit anything outside your variant folder. Do not create other variants. No real people's likeness, no
real brands/logos. Final message: variant name, folder path, part counts, one-line self-critique.
