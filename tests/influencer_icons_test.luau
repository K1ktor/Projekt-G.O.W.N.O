-- Every influencer has a portrait. Run from the repo root: `lune run tests/influencer_icons_test`
-- A failure after adding an influencer means: run tools/influencer-icons (README there) and upload the sheet.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local cache, env = {}, nil :: any
local function node(path: string): any
	return setmetatable({ Path = path }, { __index = function(_, k)
		return node(if k == "Parent" then (path:gsub("/[^/]+$", "")) else path .. "/" .. k)
	end })
end
env = {
	Color3 = roblox.Color3, Vector2 = roblox.Vector2, Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Enum = roblox.Enum,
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
local Cells = env.require(shared.InfluencerIconCells)
local Sheets = env.require(shared.InfluencerIconSheets)
local Icons = env.require(shared.InfluencerIcons)

local seen = {}
for _, id in Cells do
	check(not seen[id], `{id} is twice in InfluencerIconCells`)
	seen[id] = true
end
local perSheet = Icons.Columns * Icons.Rows
local count = math.ceil(#Cells / perSheet)
for i = 1, count do
	check(Sheets["Sheet" .. i], `Sheet{i} is missing in InfluencerIconSheets`)
	check(fs.isFile(`assets/influencer-icons/Sheet{i}.png`), `Sheet{i}.png is missing`)
	Sheets["Sheet" .. i] = i
end
local used = {}
for id in Config.Influencers do
	check(seen[id], `{id} has no portrait`)
	local image, offset, size = Icons.Get(id)
	if image then
		local key = `{image} {offset.X} {offset.Y}`
		check(not used[key], `{id} shares a cell with {used[key]}`)
		used[key] = id
		check(offset.X + size.X <= 1024 and offset.Y + size.Y <= 1024, `{id} is outside the sheet`)
	end
	local f = Icons.Frame(Library.InfluencerSpec(id), Looks.List[id].meme ~= nil)
	check(f.height > 1.5 and f.height < 10 and f.center[2] == f.center[2], `{id}: framing {f.height}`)
end
Sheets.Sheet1 = 0
check(Icons.Get(Cells[1]) == nil, "a sheet without an id must not give a picture")
check(Icons.Get("nobody") == nil, "an unknown id must not give a picture")
print(if failed == 0 then `OK, {#Cells} portraits on {count} sheets` else `{failed} failed`)
process.exit(if failed == 0 then 0 else 1)
