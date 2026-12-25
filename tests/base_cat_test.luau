-- Base cat: builds a fully upgraded base and checks that the cat's ways and resting places stay clear of every
-- model, buy circle, slot and unboxing pad, that its day is a closed loop, and that the model and poses match.
-- Run from the repo root: lune run tests/base_cat_test
-- Optional: lune run tests/base_cat_test dump.json = parts of every coat and pose, for a preview render.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local failed = false
local function check(ok: any, msg: string)
	print((if ok then "ok   " else "FAIL ") .. msg)
	failed = failed or not ok
end

local env: any = {}
for k, v in roblox :: any do
	env[k] = v
end
local BasePlan: any
env.game = { GetService = function()
	return { Shared = { BasePlan = "BasePlan" } }
end }
env.require = function()
	return BasePlan
end
local function run(path: string): any
	return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = env })()
end
BasePlan = run("src/shared/BasePlan.luau")
local BaseBuilder = run("src/server/BaseBuilder.luau")
local BaseCat = run("src/shared/BaseCat.luau")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

-- everything that stands on the floor: { name, x0, x1, z0, z1 } in world studs, plot-local
local S = BasePlan.Scale
local solid: { any }, circles: { any } = {}, {}
local function box(list: { any }, name: string, x: number, z: number, w: number, d: number)
	table.insert(list, { name, x - w / 2, x + w / 2, z - d / 2, z + d / 2 })
end
local function addModel(model: any)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			local cf, s = p.CFrame, p.Size
			local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
			local function half(axis: string): number
				return (math.abs(r[axis]) * s.X + math.abs(u[axis]) * s.Y + math.abs(l[axis]) * s.Z) / 2
			end
			local c = cf.Position
			-- floor glow below the paws and things above its ears don't matter
			if c.Y + half("Y") > 0.45 and c.Y - half("Y") < 2.6 then
				box(solid, model.Name .. "/" .. p.Name, c.X, c.Z, half("X") * 2, half("Z") * 2)
			end
		end
	end
end
local levels = {}
for _, u in BasePlan.Upgrades do
	levels[u.Id] = u.Max
end
for _, u in BasePlan.Upgrades do
	if not BaseBuilder.IsComposite(u.Id) then
		for lvl = 1, u.Max do
			addModel(BaseBuilder.BuildLevel(u.Id, lvl, CFrame.new(), levels, "Tester").Model)
		end
	end
end
for expand = 0, BasePlan.ById.expand.Max do -- walls and towers move with the land
	local base = table.clone(levels)
	base.expand = expand
	for _, key in BaseBuilder.Composites do
		addModel(BaseBuilder.BuildComposite(key, CFrame.new(), base, "Tester").Model)
	end
end
check(#solid > 500, "the test sees the base (" .. #solid .. " parts at cat height)")
-- fixed things built by PlotService / MapService
box(solid, "VipStage", -33 * S, 8 * S - 0.5, 23, 9)
box(solid, "BaseStage", 0, 6 * S, 21, 7)
box(solid, "CrewStage", 38, -21.7, 14, 9.4)
box(solid, "Collector", 0, 24, 7.2, 7.2)
box(solid, "Spawn", 0, 36.75, 6, 4)
for _, p in { { -9, 22.5 }, { -15, 22.5 }, { 9, 22.5 }, { 15, 22.5 }, { -9, 15.5 }, { 9, 15.5 } } do
	box(solid, "UnboxPad", p[1] * S, p[2] * S, 5, 5)
end
for id, s in BasePlan.Stations do
	box(circles, "circle " .. id, s.X * S, s.Z * S, 5, 5)
end

local function hits(list: { any }, p: any, radius: number): string?
	for _, b in list do
		if p.X > b[2] - radius and p.X < b[3] + radius and p.Z > b[4] - radius and p.Z < b[5] + radius then
			return b[1]
		end
	end
	return nil
end

local bad = {}
for id, n in BaseCat.Nodes do
	local a = Vector3.new(n.X, 0, n.Z)
	if n.Rest then
		local h = hits(solid, a, 1.6) or hits(circles, a, 1)
		if h then
			table.insert(bad, `resting place {id} touches {h}`)
		end
	end
	for _, to in n.To do
		local m = BaseCat.Nodes[to]
		local b = Vector3.new(m.X, 0, m.Z)
		local steps = math.ceil((b - a).Magnitude / 0.25)
		for i = 0, steps do
			local h = hits(solid, a:Lerp(b, i / steps), BaseCat.Radius) or hits(circles, a:Lerp(b, i / steps), 0)
			if h then
				table.insert(bad, `way {id} -> {to} touches {h} at {a:Lerp(b, i / steps)}`)
				break
			end
		end
	end
end
for _, msg in bad do
	print("     " .. msg)
end
check(#bad == 0, "ways and resting places are clear in every base")

local slow, jump, outside, naps, coats, long = 0, 0, 0, 0, {}, 0
for userId = 1, 60 do
	local id = userId * 7919123 + 1
	local route = BaseCat.Route(id)
	long = math.max(long, route.Time)
	coats[BaseCat.Look(id).Coat.Id] = true
	local _, last = BaseCat.At(route, 0)
	local sawNap = false
	for t = 0, route.Time + 1, 0.1 do -- over the end of the loop too
		local mood, p, dir = BaseCat.At(route, t)
		sawNap = sawNap or mood == "Nap"
		jump = math.max(jump, Vector3.new(p.X - last.X, 0, p.Z - last.Z).Magnitude)
		outside += if math.abs(p.X) > 72 or p.Z < -63 or p.Z > 44 then 1 else 0
		slow += if mood == "Walk" and not dir then 1 else 0
		last = p
	end
	naps += if sawNap then 1 else 0
end
check(jump < BaseCat.Speed * 0.1 + 0.01, "no jumps, also where the day starts again")
check(outside == 0 and slow == 0, "it stays inside the walls and always knows where it walks")
check(naps >= 55, `it naps ({naps} of 60 cats, the longest day is {math.floor(long)} s)`)
local a1, a2 = BaseCat.At(BaseCat.Route(123456), 1.7e9 + 5), BaseCat.At(BaseCat.Route(123456), 1.7e9 + 5)
check(a1 == a2, "the same place on every client")
local count = 0
for _ in coats do
	count += 1
end
check(count == #BaseCat.Coats, `{count} different coats`)

local wrong = 0
for i, coat in BaseCat.Coats do
	local parts = BaseCat.Parts({ Coat = coat, Collar = BaseCat.Collars[1], Name = "x" })
	wrong += if #parts > 40 then 1 else 0
	for _, mood in { "Walk", "Sit", "Nap", "Happy" } do
		local pose = BaseCat.Pose(mood, i * 1.3)
		for _, joint in BaseCat.Joints do
			wrong += if pose[joint] then 0 else 1
		end
		for _, p in parts do
			local cf = if pose[p.Joint] then pose[p.Joint] * p.CF else nil
			if not cf or cf.Position.Y < 0 then
				wrong += 1
			end
		end
	end
end
check(wrong == 0, "every part has its joint in every pose and stays above the floor")

-- the petting key is used by nothing else
local key = string.match(fs.readFile("src/client/BaseCats.client.luau"), "KeyboardKeyCode = Enum%.KeyCode%.(%w+)")
local taken = {}
local function scan(dir: string)
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			scan(path)
		elseif name ~= "BaseCats.client.luau" and string.match(name, "%.luau$") and string.find(fs.readFile(path), "KeyCode%." .. key .. "%f[%W]") then
			table.insert(taken, path)
		end
	end
end
scan("src")
check(#taken == 0, `key {key} belongs to the cat only {table.concat(taken, ", ")}`)

if process.args[1] then
	local out = {}
	for i, coat in BaseCat.Coats do
		for _, mood in { "Walk", "Sit", "Nap", "Happy" } do
			local pose, parts = BaseCat.Pose(mood, 1.13), {}
			for _, p in BaseCat.Parts({ Coat = coat, Collar = BaseCat.Collars[(i - 1) % #BaseCat.Collars + 1], Name = "x" }) do
				local s = p.Size
				table.insert(parts, { cf = { (pose[p.Joint] * p.CF):GetComponents() }, size = { s.X, s.Y, s.Z }, c = "#" .. p.Color:ToHex(), m = if p.Neon then "Neon" else "SmoothPlastic", s = p.Shape or "Block" })
			end
			table.insert(out, { coat = coat.Id, mood = mood, parts = parts })
		end
	end
	fs.writeFile(process.args[1], serde.encode("json", out))
end
process.exit(if failed then 1 else 0)
