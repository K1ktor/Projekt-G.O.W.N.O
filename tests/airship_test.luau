-- Airship (base upgrade): built with the real BasePlan + BaseBuilder next to a fully upgraded base.
-- Fails if it touches any other building or the Fame Tower (whose deck passes every height), or if a new
-- upgrade was put in its way. Run from the repo root: lune run tests/airship_test [out.json]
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
local WorldText: any
local shared = { BasePlan = "BasePlan", WorldText = "WorldText" }
env.game = { GetService = function()
	return { Shared = shared }
end }
env.require = function(name)
	return if name == "WorldText" then WorldText else BasePlan
end
local function load(path: string): any
	return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = env })()
end
BasePlan, WorldText = load("src/shared/BasePlan.luau"), load("src/shared/WorldText.luau")
local BaseBuilder = load("src/server/BaseBuilder.luau")
local S = BasePlan.Scale

-- plan ------------------------------------------------------------------
local u = BasePlan.ById.airship
local step = BasePlan.StepOf.airship[1]
print(string.format("step %d of %d, price $%d, %s", step.Index, BasePlan.StepCount, step.Price, BasePlan.Describe("airship", 1)))
check(BasePlan.Totals({ Base = { airship = 1 } }).Income == u.Income, "income bonus counts")
do
	local base, offered = {}, false
	for _ = 1, BasePlan.StepCount do
		local data = { Base = base }
		local id, level = BasePlan.Cheapest(data)
		if not id then
			break
		end
		offered = offered or id == "airship"
		base[id] = level
	end
	check(offered and BasePlan.Progress({ Base = base }) == BasePlan.StepCount, "airship gets a circle and the whole base can be bought")
end

-- geometry --------------------------------------------------------------
type Box = { Name: string, Lo: any, Hi: any }
local max = {}
for _, up in BasePlan.Upgrades do
	max[up.Id] = up.Max
end
local dump = {}
local function boxes(model: any): { Box }
	local out = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local s, cf = d.Size, d.CFrame
			local r, up, l = cf.RightVector, cf.UpVector, cf.LookVector
			local h = roblox.Vector3.new(
				math.abs(r.X) * s.X + math.abs(up.X) * s.Y + math.abs(l.X) * s.Z,
				math.abs(r.Y) * s.X + math.abs(up.Y) * s.Y + math.abs(l.Y) * s.Z,
				math.abs(r.Z) * s.X + math.abs(up.Z) * s.Y + math.abs(l.Z) * s.Z
			) / 2
			table.insert(out, { Name = model.Name .. "." .. d.Name, Lo = cf.Position - h, Hi = cf.Position + h })
			local texts = {}
			for _, t in d:GetDescendants() do
				if t:IsA("TextLabel") then
					table.insert(texts, { t.Name, t.Text, t.TextColor3:ToHex() })
				end
			end
			table.insert(dump, {
				n = d.Name, s = if d:FindFirstChildOfClass("SpecialMesh") then "Ellipsoid" else d.Shape.Name, size = { s.X, s.Y, s.Z },
				cf = { cf:GetComponents() }, c = "#" .. d.Color:ToHex(), m = d.Material.Name, t = d.Transparency, sh = d.CastShadow, texts = texts,
			})
		end
	end
	return out
end
local frame = roblox.CFrame.new()
local ship = boxes(BaseBuilder.BuildLevel("airship", 1, frame, max, "Player").Model)
local others: { Box } = {}
local tower: any
local function addAll(model: any)
	tower = tower or model:GetAttribute("RoofCF")
	for _, b in boxes(model) do
		table.insert(others, b)
	end
end
for _, up in BasePlan.Upgrades do
	if up.Id ~= "airship" and not BaseBuilder.IsComposite(up.Id) then
		for level = 1, up.Max do
			addAll(BaseBuilder.BuildLevel(up.Id, level, frame, max, "Player").Model)
		end
	end
end
for _, key in BaseBuilder.Composites do
	addAll(BaseBuilder.BuildComposite(key, frame, max, "Player").Model)
end

local PAD = 3 -- bobbing and swaying (Airships.client)
local lo, hi = ship[1].Lo, ship[1].Hi
for _, b in ship do
	lo, hi = lo:Min(b.Lo), hi:Max(b.Hi)
end
print(string.format("ship %d parts, X %.1f..%.1f  Y %.1f..%.1f  Z %.1f..%.1f (studs)", #ship, lo.X, hi.X, lo.Y, hi.Y, lo.Z, hi.Z))
local hit: string?, top = nil, 0
for _, b in others do
	top = math.max(top, b.Hi.Y)
	if b.Lo.X < hi.X + PAD and b.Hi.X > lo.X - PAD and b.Lo.Y < hi.Y + PAD and b.Hi.Y > lo.Y - PAD and b.Lo.Z < hi.Z + PAD and b.Hi.Z > lo.Z - PAD then
		hit = b.Name
	end
end
print(string.format("highest building %.1f", top))
check(#others > 500 and not hit, "no building in its way" .. (if hit then ": " .. hit else ""))
check(math.abs(lo.X) < 48 * S and hi.X < 48 * S and lo.Z > -42 * S and hi.Z < 42 * S, "stays over the owner's plot")

-- Fame Tower: widest part drawn by UI/TowerScene is the deck glow, 27 studs across
local DECK = 27 / 2
local dx = math.max(lo.X - tower.X, tower.X - hi.X, 0)
local dz = math.max(lo.Z - tower.Z, tower.Z - hi.Z, 0)
local gap = math.sqrt(dx * dx + dz * dz) - DECK
print(string.format("gap to the Fame Tower deck %.1f studs", gap))
check(gap > PAD, "clear of the Fame Tower at any height")

if process.args[1] then
	fs.writeFile(process.args[1], serde.encode("json", dump))
end
print(if failed then "FAILED" else "OK")
process.exit(if failed then 1 else 0)
