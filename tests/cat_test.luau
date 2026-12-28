-- Naming and dressing the base cat: the filter always has the last word, broken input changes nothing.
-- Run from the repo root: `lune run tests/cat_test`
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Game = require("./lib/island_game")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local w = Game.new({ Id = "hub", MinLevel = 0 })
local seconds = 0
w.env.os = { clock = function() return seconds end, time = os.time }
w.env.utf8 = utf8
local filter = "ok" -- ok, down
local real = w.env.game.GetService
w.env.game = { GetService = function(self, n)
	if n ~= "TextService" then return real(self, n) end
	return { FilterStringAsync = function(_, text)
		if filter == "down" then error("filter down") end
		return { GetNonChatStringForBroadcastAsync = function() return (text:gsub("[Bb]ad", "###")) end }
	end }
end }
local data = {}
w.registry.DataService.Get = function(_, p) return data[p] end
w.registry.DataService.QueuePush = function() end
local Cat = w.load("BaseCat")
local service = w.load("CatService")
local kid = w.player("Kid", roblox.Vector3.zero)
kid.UserId, kid.Parent = 77, w.players
data[kid] = {}
local function act(...)
	seconds += 5
	service._action(kid, ...)
end

act("Name", "  Mr   Whiskers\n ")
check(data[kid].Cat.Name == "Mr Whiskers" and kid:GetAttribute("CatName") == "Mr Whiskers", "a good name is trimmed and shown")
act("Name", "bad cat")
check(data[kid].Cat.Name == "Mr Whiskers" and w.told(kid, "does not like that name"), "a filtered name is refused")
act("Name", "   ")
act("Name", 5)
act("Name", "\255\254")
filter = "down"
act("Name", "Other")
check(data[kid].Cat.Name == "Mr Whiskers" and w.told(kid, "stuck"), "no answer from the filter = no new name")
filter = "ok"
act("Name", "One")
service._action(kid, "Name", "Two")
check(data[kid].Cat.Name == "One", "not more often than every 2 s")
act("Name", string.rep("ż", 40))
check(utf8.len(data[kid].Cat.Name) == Cat.MaxName, "long names are cut between letters")

act("Coat", "siamese")
act("Coat", "tiger")
act("Coat", nil)
act("Collar", 3)
act("Collar", 99)
act("Collar", 0 / 0)
act("Nope", 1)
check(data[kid].Cat.Coat == "siamese" and kid:GetAttribute("CatCoat") == "siamese", "fur")
check(data[kid].Cat.Collar == 3 and kid:GetAttribute("CatCollar") == 3, "collar")

local born = Cat.Look(77)
local mine = Cat.Look(77, { Name = "Zed", Coat = "siamese", Collar = 3 })
check(mine.Name == "Zed" and mine.Coat.Id == "siamese" and mine.Collar == Cat.Collars[3], "the look follows the choice")
local same = Cat.Look(77, {})
check(same.Name == born.Name and same.Coat == born.Coat, "nothing picked = the cat they always had")

-- a save comes back: filtered again
local back = w.player("Back", roblox.Vector3.zero)
back.UserId, back.Parent = 78, w.players
data[back] = { Cat = { Name = "Bad one", Coat = "snow", Collar = "x" } }
service._loaded(back)
check(back:GetAttribute("CatName") == nil and back:GetAttribute("CatCoat") == "snow" and back:GetAttribute("CatCollar") == nil, "a saved name that no longer passes stays hidden")
data[back] = { Cat = 7 }
service._loaded(back)
data[back] = { Cat = { Name = "Fine" } }
service._loaded(back)
check(back:GetAttribute("CatName") == "Fine", "a good saved name is back")
check(w.warnings == 0, "no warnings")

print(if failed == 0 then "cat_test: OK" else `{failed} failed`)
process.exit(if failed == 0 then 0 else 1)
