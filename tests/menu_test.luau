-- Menu: every panel of the game is findable, the list is sane, and the rules for new players, NEW tags, search and saves.
-- Run from the repo root with Lune: `lune run tests/menu_test`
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

local L = luau.load(fs.readFile("src/shared/MenuList.luau"), { debugName = "MenuList", injectGlobals = true, environment = { Color3 = roblox.Color3 } })()

-- 1. the list
local groups, ids = {}, {}
for _, g in L.Groups do
	groups[g.Id] = true
end
local icons = fs.readFile("src/client/UI/Icons.luau")
for _, e in L.List do
	check(not ids[e.Id], "listed twice: " .. e.Id)
	ids[e.Id] = true
	check(e.Group == nil or groups[e.Group], e.Id .. ": unknown group " .. tostring(e.Group))
	check(e.Group or e.Id == "Settings", e.Id .. " has no group, so it has no tile")
	check(#e.Label <= 10, e.Id .. ": the label is too long for a tile")
	check(e.Words ~= "" and e.Words == e.Words:lower(), e.Id .. ": Words in lower case")
	check(not e.Icon:match("^%w+$") or icons:find("\n\t" .. e.Icon .. " = ", 1, true) or icons:find("builders." .. e.Icon .. "(", 1, true), e.Id .. ": no icon called " .. e.Icon)
	check(L.Search(e.Label)[1].Id == e.Id, e.Id .. ": its own name does not find it first")
end

-- 2. every panel is in the list or opens somewhere else on purpose
local panels = {}
local function scan(dir: string)
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			scan(path)
		elseif name:sub(-5) == ".luau" then
			for id in fs.readFile(path):gmatch('RegisterPanel%("(%w+)"') do
				panels[id] = true
			end
		end
	end
end
scan("src/client")
for id in panels do
	check(ids[id] or L.Elsewhere[id], id .. " is a panel nobody can find: add a line to Shared/MenuList (List or Elsewhere)")
	check(not (ids[id] and L.Elsewhere[id]), id .. " is in List and in Elsewhere")
end
for id in ids do
	check(panels[id], id .. " is in the list but no such panel exists")
end

-- 3. who sees what
local function who(level: number, extra: any?)
	local w = { Learning = false, Level = level, Rebirths = 0, Memory = {} }
	for k, v in extra or {} do
		w[k] = v
	end
	return w
end
local function shown(w): number
	local n = 0
	for _, e in L.List do
		n += if e.Group and L.Shows(e, w) then 1 else 0
	end
	return n
end
local learning = who(1, { Learning = true })
check(shown(learning) >= 1 and shown(learning) <= 3, "the tutorial shows 1-3 tiles, not " .. shown(learning))
check(next(L.Fresh(learning)) == nil, "no NEW tags in the tutorial")
check(shown(who(1)) < shown(who(4)) and shown(who(4)) < shown(who(100)), "tiles arrive with the levels")
check(shown(who(1, { Rebirths = 1 })) == shown(who(100)), "nothing disappears after a rebirth")
check(L.Shows(L.ById.Disguise, who(1, { Memory = { Disguise = 2 } })), "a used one stays")
check(L.NextLevel(who(1)) and L.NextLevel(who(100)) == nil, "next level hint")

-- 4. NEW tags
local function count(t): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end
check(count(L.Fresh(who(100))) == L.MAX_NEW, "never more than MAX_NEW tags")
local memory = {}
for _, e in L.List do
	memory[e.Id] = L.OPENED
end
check(count(L.Fresh(who(100, { Memory = memory }))) == 0, "all opened, no tags")
memory.Stats = L.SEEN
check(L.Fresh(who(100, { Memory = memory })).Stats, "seen in the window but never opened keeps the tag")
for _, e in L.List do
	e.New = nil -- the real ones would fill all the places
end
L.ById.Stats.New = true
check(L.Fresh(who(100)).Stats, "New goes first")
L.ById.Stats.New = nil

-- 5. search
local function first(text: string): string?
	local e = L.Search(text)[1]
	return e and e.Id
end
check(first("hats") == "Closet" and first(" CAR") == "Garage" and first("codes") == "Settings" and first("dance") == "Emotes", "everyday words")
check(first("") == nil and first("   ") == nil and first("zebra") == nil and first("%") == nil and first("[") == nil, "nothing, nonsense and pattern characters")

-- 6. saves and remotes
check(L.Clean(nil) == nil and L.Clean("x") == nil and L.Clean({ Nope = 2, Stats = 7, Feed = "2" }) == nil, "rubbish is dropped")
local clean = L.Clean({ Stats = 1, Feed = 2, Nope = 1 })
check(clean and clean.Stats == 1 and clean.Feed == 2 and clean.Nope == nil, "known ids stay")

print(if failed == 0 then "menu_test: OK" else ("menu_test: %d failed"):format(failed))
process.exit(if failed == 0 then 0 else 1)
