-- Keys: no two actions share a key at the same time, nothing takes a Roblox key, nobody listens to keys on their own,
-- and the dispatcher's rules (typing, hidden HUD, release).
-- Run from the repo root with Lune: `lune run tests/keys_test`
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Enum = roblox.Enum

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local typing, clash, bound = false, false, {}
local services = {
	ContextActionService = {
		BindActionAtPriority = function(_, name, fn, _, priority, ...)
			bound[name] = { fn = fn, priority = priority, codes = { ... } }
		end,
		UnbindAction = function(_, name)
			bound[name] = nil
		end,
	},
	UserInputService = { GetFocusedTextBox = function()
		return typing or nil
	end },
	Players = { LocalPlayer = { GetAttribute = function()
		return clash
	end } },
}
local Keys = luau.load(fs.readFile("src/client/UI/Keys.luau"), { debugName = "Keys", injectGlobals = true, environment = {
	Enum = Enum,
	game = { GetService = function(_, n)
		return services[n]
	end },
	task = { spawn = function(fn, ...)
		fn(...)
	end },
} })()

-- 1. clashes: everything can be active together, except Garage (wins on purpose) and Foot with Drive
local taken, ids = {}, {}
local WHEN = { World = true, Foot = true, Drive = true, Garage = true, Prompt = true, Always = true }
for _, e in Keys.List do
	check(not ids[e.Id], "id used twice: " .. e.Id)
	ids[e.Id] = true
	check(WHEN[e.When], e.Id .. ": unknown When " .. tostring(e.When))
	if e.When ~= "Garage" then
		for _, code in { e.Key or false, e.Alt or false, e.Pad or false } do
			if code then
				taken[code.Name] = taken[code.Name] or {}
				for _, other in taken[code.Name] do
					local apart = e.When == "Foot" and other.When == "Drive" or e.When == "Drive" and other.When == "Foot"
					check(apart, ("%s and %s both use %s"):format(e.Id, other.Id, code.Name))
				end
				table.insert(taken[code.Name], e)
				check(not table.find(Keys.Reserved, code), e.Id .. " takes a Roblox key: " .. code.Name)
			end
		end
	end
end

-- 2. only these files may name a KeyCode: scenes that own the whole keyboard, and the weapon trigger
local OWN = {
	["src/client/UI/Keys.luau"] = true,
	["src/client/UI/PhotoMode.luau"] = true,
	["src/client/UI/GachaScene.luau"] = true,
	["src/client/UI/RaceFinish.luau"] = true, -- skip the scene
	["src/client/UI/CrateOpening.luau"] = true,
	["src/client/UI/WeaponStatus.luau"] = true, -- mashing out of a bubble
	["src/client/UI/Weapons.luau"] = true, -- L2 = second attack
	["src/client/Weapons/DanceChallenge.luau"] = true,
	["src/client/Weapons/ClickbaitTrap.luau"] = true, -- A closes an ad
	["src/client/DomainClash.client.luau"] = true, -- tapping in a clash
}
local function scan(dir: string, server: boolean)
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			scan(path, server)
		elseif name:sub(-5) == ".luau" then
			local src = fs.readFile(path)
			if server then
				for code in src:gmatch("KeyboardKeyCode = Enum%.KeyCode%.(%w+)") do
					check(code == "E", path .. ": a prompt key other than E has to be in Keys.List: " .. code)
				end
			elseif not OWN[path] then
				check(not src:find("Enum%.KeyCode"), path .. " uses Enum.KeyCode: add the key to UI/Keys and use Keys.Bind")
			end
		end
	end
end
scan("src/client", false)
scan("src/server", true)
scan("src/shared", true)

-- 3. every World / Drive / Garage key is bound by somebody
local all = {}
local function read(dir: string)
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			read(path)
		elseif path ~= "src/client/UI/Keys.luau" and name:sub(-5) == ".luau" then
			table.insert(all, fs.readFile(path))
		end
	end
end
read("src/client")
local code = table.concat(all, "\n")
for _, e in Keys.List do
	check(code:find('"' .. e.Id .. '"', 1, true), e.Id .. " is in the list but nobody binds it")
end

-- 4. dispatcher
local Begin, End = Enum.UserInputState.Begin, Enum.UserInputState.End
local Sink, Pass = Enum.ContextActionResult.Sink, Enum.ContextActionResult.Pass
local log = {}
Keys.Bind("Inventory", function(down)
	table.insert(log, down)
end)
local inv = bound.Key_Inventory
check(inv.priority > Enum.ContextActionPriority.Medium.Value, "the Roblox camera (I = zoom) would eat the key first")
check(inv.fn("", Begin) == Sink and log[1] == true, "press")
check(inv.fn("", End) == Pass and log[2] == false, "release")
typing = true
check(inv.fn("", Begin) == Pass and #log == 2, "typing in a text box opens nothing")
typing, clash = false, true
check(inv.fn("", Begin) == Pass and #log == 2, "asleep in a Domain Clash")
clash = false
Keys.HudHidden = function()
	return true
end
check(inv.fn("", Begin) == Pass and #log == 2, "asleep while the HUD is hidden")
check(inv.fn("", End) == Pass and log[3] == false, "a release always arrives")
local pressed = 0
Keys.OnPress("DevConsole", function()
	pressed += 1
end)
bound.Key_DevConsole.fn("", Begin)
bound.Key_DevConsole.fn("", End)
check(pressed == 1, "Always works with a hidden HUD, once per press")
Keys.Unbind("Inventory")
check(not bound.Key_Inventory, "unbind")
check(Keys.Label("Ability") == "SHIFT" and Keys.Label("Inventory") == "I", "labels")

print(if failed == 0 then "keys_test: OK" else ("keys_test: %d failed"):format(failed))
process.exit(if failed == 0 then 0 else 1)
