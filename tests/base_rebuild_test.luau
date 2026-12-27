-- Base rebuild (join / MAX BASE): runs PlotService's own building code on a fully upgraded base.
-- Fails if any upgrade stops the rebuild, because everything after it (the expansion floors, walls,
-- slots, buy circles) would then be missing. Run from the repo root: lune run tests/base_rebuild_test
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local failed = false
local function check(ok: any, msg: string)
	print((if ok then "ok   " else "FAIL ") .. msg)
	failed = failed or not ok
end

local env: any = {}
for k, v in roblox :: any do
	env[k] = v
end
local BasePlan: any, WorldText: any
env.game = { GetService = function()
	return { Shared = { BasePlan = "BasePlan", WorldText = "WorldText" } }
end }
env.require = function(name)
	return if name == "WorldText" then WorldText else BasePlan
end
local function run(source: string, name: string): any
	return luau.load(luau.compile(source), { debugName = name, environment = env })()
end
BasePlan = run(fs.readFile("src/shared/BasePlan.luau"), "BasePlan")
WorldText = run(fs.readFile("src/shared/WorldText.luau"), "WorldText")
local BaseBuilder = run(fs.readFile("src/server/BaseBuilder.luau"), "BaseBuilder")

-- the building section + buildAllOwned, cut out of the service
local src = fs.readFile("src/server/Services/PlotService.luau")
local function find(text: string, from: number?): number
	return assert(string.find(src, text, from or 1, true), "PlotService changed, not found: " .. text)
end
local a = find("-- Building the base (layers + composites)")
local b = find("-- Buy circles", a)
local c = find("local function buildAllOwned")
local d = find("\nend\n", c)
local body = "type PlayerState = any\n" .. string.sub(src, a, b - 1) .. "\n" .. string.sub(src, c, d + 4) .. "\nreturn buildAllOwned"

local levels = {}
for _, u in BasePlan.Upgrades do
	levels[u.Id] = u.Max
end
local warnings, slots, circles = 0, false, false
env.BasePlan = BasePlan
env.BaseBuilder = BaseBuilder
env.padTarget = {}
env.call = function() -- no title worn
	return false, nil
end
env.getData = function()
	return { Base = levels }
end
env.Config = { TitleFor = function()
	return "Title", roblox.Color3.new(1, 1, 1)
end }
env.warn = function(...)
	warnings += 1
	print("WARN", ...)
end
env.refreshSlots = function()
	slots = true
end
env.refreshCircles = function()
	circles = true
end

local owned = roblox.Instance.new("Folder")
local state = {
	Info = { Owned = owned, Frame = roblox.CFrame.new() },
	Player = { UserId = 1, DisplayName = "Tester", GetAttribute = function()
		return 1
	end },
	Layers = {},
	LayerPads = {},
	Composites = {},
}
local ok, err = pcall(run(body, "PlotService"), state)
check(ok, "rebuild runs to the end" .. (if ok then "" else ": " .. tostring(err)))
check(warnings == 0, "no upgrade failed to build")
for lvl = 1, BasePlan.ById.expand.Max do
	local model = owned:FindFirstChild("Base_expand_" .. lvl)
	check(model and model:FindFirstChild("DeckTop"), "floor of expansion " .. lvl)
end
for _, key in BaseBuilder.Composites do
	check(state.Composites[key], "composite " .. key)
end
check(slots and circles, "slots and buy circles refreshed")
process.exit(if failed then 1 else 0)
