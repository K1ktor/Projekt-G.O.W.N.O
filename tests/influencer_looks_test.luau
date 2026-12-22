-- Every influencer has a valid look. Run from the repo root: `lune run tests/influencer_looks_test`
-- `lune run tests/influencer_looks_test dump out.json` writes all specs (offline renders).
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

-- tiny module loader: script.Parent.X and ReplicatedStorage.Shared.X are paths
local cache, env = {}, nil :: any
local function node(path: string): any
	return setmetatable({ Path = path }, { __index = function(_, k)
		return node(if k == "Parent" then (path:gsub("/[^/]+$", "")) else path .. "/" .. k)
	end })
end
env = {
	Color3 = roblox.Color3, Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Enum = roblox.Enum,
	game = { GetService = function() return { Shared = node("src/shared") } end },
	require = function(m)
		local p = m.Path .. ".luau"
		if cache[p] == nil then
			local e = table.clone(env)
			e.script = m
			cache[p] = luau.load(fs.readFile(p), { debugName = p, environment = e, injectGlobals = true })()
		end
		return cache[p]
	end,
}
local shared = node("src/shared")
local Config = env.require(shared.Config)
local Looks = env.require(shared.Models.InfluencerLooks)
local Library = env.require(shared.Models.ModelLibrary)

local HATS = { Cap = 1, Crown = 1, Horns = 1, Beanie = 1, Headset = 1, TopHat = 1, Cowboy = 1, Chef = 1, Band = 1, Hood = 1, Halo = 1, Bubble = 1 }
local HAIR = { short = 1, buzz = 1, bald = 1, slick = 1, mop = 1, emo = 1, long = 1, bob = 1, bun = 1, pony = 1, afro = 1, curly = 1, dreads = 1, twists = 1, spiky = 1, half = 1 }
local BEARD = { full = 1, long = 1, stubble = 1, goatee = 1, mustache = 1 }
local TOPS = { plain = 1, suit = 1, jacket = 1, jersey = 1, band = 1, play = 1, bolt = 1, apron = 1, chain = 1, stars = 1 }
local kit = fs.readFile("src/shared/Models/InfluencerStyles/StyleKit.luau")
local function checkLook(id: string, look: any)
	check(look[1] == "block" or Looks.Styles[look[1]], `{id}: style {look[1]}`)
	check(look.hat == nil or HATS[look.hat], `{id}: hat {look.hat}`)
	check(look.hairStyle == nil or HAIR[look.hairStyle], `{id}: hair {look.hairStyle}`)
	check(look.beard == nil or BEARD[look.beard], `{id}: beard {look.beard}`)
	check(look.top == nil or TOPS[look.top], `{id}: top {look.top}`)
	check(look.prop == nil or kit:find(`PROPS.{look.prop}(`, 1, true), `{id}: prop {look.prop}`)
	if look.duo then
		checkLook(id .. " (duo)", look.duo)
	end
end

local perStyle, most, mostId, total, figure = {}, 0, "", 0, 0
local dump = {}
for _, inf in Config.InfluencerList do
	local look = Looks.List[inf.Id]
	check(look, `{inf.Id} has no look`)
	if not look then
		continue
	end
	checkLook(inf.Id, look)
	perStyle[look[1]] = (perStyle[look[1]] or 0) + 1
	local spec = Library.InfluencerSpec(inf.Id)
	local groups = {}
	for _, p in spec.parts do
		groups[p.g] = (groups[p.g] or 0) + 1
		check(p.c:match("^#%x%x%x%x%x%x$"), `{inf.Id}: {p.n} colour {p.c}`)
		for i = 1, 3 do
			check(p.size[i] > 0 and p.size[i] < 12 and p.p[i] == p.p[i], `{inf.Id}: {p.n} size/position`)
		end
	end
	check(groups.head and groups.set and (groups.armR or look.meme), `{inf.Id}: needs head, armR and set groups`)
	local n = #spec.parts - groups.set
	figure += n
	total += #spec.parts
	if n > most then
		most, mostId = n, inf.Id
	end
	table.insert(dump, { id = inf.Id, name = inf.Name, style = look[1], rarity = inf.Rarity, spec = spec })
end
for id in Looks.List do
	check(Config.Influencers[id], `look for unknown influencer {id}`)
end
for old, new in Config.ReplacedInfluencers do -- saves swap old ids for new ones
	check(not Config.Influencers[old] and Config.Influencers[new], `replaced influencer {old} -> {new}`)
end
check(Config.Influencers.ishowspeedo and Config.Influencers.ishowspeedo.Name == "iShow Slowness", "the renamed parody keeps its old id, saves use it")
print(`parts: figure average {figure // #dump}, most {most} ({mostId}); with podium average {total // #dump}`)
for s, n in perStyle do
	print(s, n)
end
if process.args[1] == "dump" then
	fs.writeFile(process.args[2], serde.encode("json", dump))
end
print(if failed == 0 then "OK" else `{failed} failed`)
process.exit(if failed == 0 then 0 else 1)
