--!strict
-- MenuList: the ONE list of what a player can open, shown by the Menu window (client UI/Menu).
-- A new feature = one line in MenuList.List (Id = the name given to ctx.RegisterPanel). Nothing else to touch: the
-- tile, its place, the NEW tag, the search and ctx.MenuButtons[Id] (for a red badge) come from here.
-- `lune run tests/menu_test` fails when a panel is neither in the list nor in Elsewhere.
local MenuList = {}

export type Entry = {
	Id: string, -- the panel
	Label: string, -- one short word, max 10 letters
	Icon: string, -- a name from UI/Icons or simply an emoji
	Group: string?, -- id from Groups; nil = the button in the window's header
	Words: string, -- what a kid would type to find it (lower case)
	Level: number?, -- the tile shows up at this Fame level. It is NOT a lock: keys, buttons and the search still open it
	Early: boolean?, -- shown during the tutorial too
	Hud: boolean?, -- has its own button on the screen, so no tile: only the search finds it
	New: boolean?, -- fresh in an update: gets a NEW tag before the older ones
}

MenuList.Groups = {
	{ Id = "Friends", Name = "FRIENDS", Color = Color3.fromRGB(255, 96, 170) },
	{ Id = "Fun", Name = "FUN", Color = Color3.fromRGB(255, 150, 40) },
	{ Id = "Stuff", Name = "MY STUFF", Color = Color3.fromRGB(60, 190, 90) },
	{ Id = "Progress", Name = "PROGRESS", Color = Color3.fromRGB(70, 150, 255) },
}

-- Tiles keep this order inside their group.
MenuList.List = {
	{ Id = "Invite", Label = "Invite", Icon = "Invite", Group = "Friends", Early = true, Words = "friends invite squad free crate" },
	{ Id = "Crew", Label = "Crew", Icon = "Crew", Group = "Friends", Level = 2, Words = "crew co-op team share base together" },
	{ Id = "Feed", Label = "Phone", Icon = "Feed", Group = "Friends", Words = "phone honkle posts news social media likes" },
	{ Id = "Trade", Label = "Trade", Icon = "Trade", Group = "Friends", Hud = true, Words = "trade swap give" },

	{ Id = "Photo", Label = "Photo", Icon = "Photo", Group = "Fun", Words = "photo camera picture selfie screenshot" },
	{ Id = "Concert", Label = "Concert", Icon = "Concert", Group = "Fun", Level = 3, Words = "concert band music show stage sing guitar" },
	{ Id = "Roast", Label = "Roast", Icon = "🔥", Group = "Fun", Level = 3, Words = "roast battle jokes duel toaster burn funny" },
	{ Id = "Fishing", Label = "Fishing", Icon = "Fishing", Group = "Fun", Level = 4, Words = "fishing fish rod clouds book" },
	{ Id = "Fireworks", Label = "Fireworks", Icon = "Fireworks", Group = "Fun", Level = 5, Words = "fireworks rocket new year boom" },
	{ Id = "Emotes", Label = "Dance", Icon = "💃", Group = "Fun", Hud = true, Words = "dance emotes moves wave" },
	{ Id = "Pranks", Label = "Pranks", Icon = "🤡", Group = "Fun", Hud = true, Words = "pranks pie whoopee kick me toilet paper" },

	{ Id = "Closet", Label = "Closet", Icon = "Closet", Group = "Stuff", Level = 3, Words = "closet hats clothes glasses outfit skin dress" },
	{ Id = "Titles", Label = "Titles", Icon = "Titles", Group = "Stuff", Level = 4, New = true, Words = "titles name tag nickname silly funny over head" },
	{ Id = "Mounts", Label = "Mounts", Icon = "Mounts", Group = "Stuff", Level = 4, Words = "mounts ride horse chicken snail frog bed animal pet" },
	{ Id = "Vacations", Label = "Travel", Icon = "Travel", Group = "Stuff", Level = 3, New = true, Words = "travel vacation holiday trip postcard souvenir plane suitcase" },
	{ Id = "Disguise", Label = "Disguise", Icon = "Disguise", Group = "Stuff", Level = 6, Words = "disguise hide prop box toilet plant" },
	{ Id = "Aquarium", Label = "Aquarium", Icon = "Aquarium", Group = "Stuff", Level = 4, New = true, Words = "aquarium fish tank pets swim catch water" },
	{ Id = "Crates", Label = "Crates", Icon = "Crates", Group = "Stuff", Hud = true, Words = "crates shop buy box open" },
	{ Id = "Inventory", Label = "Inventory", Icon = "Inventory", Group = "Stuff", Hud = true, Words = "inventory influencers bag sell backpack" },
	{ Id = "TradeUp", Label = "Trade-Up", Icon = "Rebirth", Group = "Stuff", Hud = true, Words = "trade-up tradeup wheel merge ten upgrade" },
	{ Id = "Garage", Label = "Garage", Icon = "Garage", Group = "Stuff", Hud = true, Words = "garage cars vehicles paint horn drive" },
	{ Id = "Weapons", Label = "Weapons", Icon = "Weapons", Group = "Stuff", Hud = true, Words = "weapons fight sword gun" },
	{ Id = "Store", Label = "Store", Icon = "Store", Group = "Stuff", Hud = true, Words = "store robux passes cash luck" },

	{ Id = "Index", Label = "Index", Icon = "Index", Group = "Progress", Early = true, Words = "index book collection all influencers" },
	{ Id = "Achievements", Label = "Trophies", Icon = "Achievements", Group = "Progress", Words = "trophies achievements badges hidden secret" },
	{ Id = "Stats", Label = "Stats", Icon = "Stats", Group = "Progress", Words = "stats numbers records time" },
	{ Id = "Missions", Label = "Missions", Icon = "Missions", Group = "Progress", Hud = true, Words = "missions quests tasks daily" },
	{ Id = "Rewards", Label = "Rewards", Icon = "Rewards", Group = "Progress", Hud = true, Words = "rewards daily gift free playtime" },
	{ Id = "BattlePass", Label = "Pass", Icon = "🎟️", Group = "Progress", Hud = true, Words = "battle pass season premium clout trail" },
	{ Id = "Rebirth", Label = "Rebirth", Icon = "Rebirth", Group = "Progress", Hud = true, Words = "rebirth reset prestige" },

	{ Id = "Settings", Label = "Settings", Icon = "Settings", Early = true, Words = "settings sound music volume codes code controls keys" },
} :: { Entry }

-- Panels that open somewhere else on purpose.
MenuList.Elsewhere = {
	Menu = "the window itself",
	BlackMarket = "next to the Mysterious Dealer",
	Fusion = "at the Fusion Machine",
	FoodMenu = "at the food trucks on the hub",
	Tower = "at the Fame Tower",
	DevConsole = "creator only",
} :: { [string]: string }

MenuList.MAX_NEW = 3 -- NEW tags at a time: a hint what to try next, not a wall of stickers
MenuList.SEEN, MenuList.OPENED = 1, 2 -- values of Settings.Menu[id] in the save

MenuList.ById = {} :: { [string]: Entry }
for _, e in MenuList.List do
	MenuList.ById[e.Id] = e
end

export type Who = { Learning: boolean, Level: number, Rebirths: number, Memory: { [string]: number } }

-- Is the tile there? A rebirth resets the level, so nothing disappears after the first one or once it was used.
function MenuList.Shows(e: Entry, who: Who): boolean
	if e.Hud then
		return false
	elseif who.Learning then
		return e.Early == true
	end
	return who.Level >= (e.Level or 0) or who.Rebirths > 0 or who.Memory[e.Id] ~= nil
end

-- The tiles that carry a NEW tag: never opened, fresh ones first, MAX_NEW at most.
function MenuList.Fresh(who: Who): { [string]: boolean }
	local out: { [string]: boolean } = {}
	local left = if who.Learning then 0 else MenuList.MAX_NEW
	for _, updated in { true, false } do
		for _, e in MenuList.List do
			if left > 0 and e.Group and (e.New == true) == updated and MenuList.Shows(e, who) and who.Memory[e.Id] ~= MenuList.OPENED then
				out[e.Id] = true
				left -= 1
			end
		end
	end
	return out
end

-- The lowest level that brings another tile (nil = everything is there)
function MenuList.NextLevel(who: Who): number?
	local best: number? = nil
	for _, e in MenuList.List do
		if e.Level and not e.Hud and not MenuList.Shows(e, who) and (not best or e.Level < best) then
			best = e.Level
		end
	end
	return best
end

-- Best match first: the name starts with it, then any of the words does, then it is somewhere inside.
function MenuList.Search(text: string): { Entry }
	local want = text:lower():match("^%s*(.-)%s*$") or ""
	local out: { Entry } = {}
	if want == "" then
		return out
	end
	local ranks: { [string]: number } = {}
	for i, e in MenuList.List do
		local label, words = e.Label:lower(), " " .. e.Words
		local rank = if label:sub(1, #want) == want
			then 0
			elseif words:find(" " .. want, 1, true) then 1
			elseif #want >= 3 and (words:find(want, 1, true) or label:find(want, 1, true)) then 2
			else nil
		if rank then
			ranks[e.Id] = rank * 1000 + i
			table.insert(out, e)
		end
	end
	table.sort(out, function(a, b)
		return ranks[a.Id] < ranks[b.Id]
	end)
	return out
end

-- Only known ids with SEEN / OPENED survive (saves and remotes); nil when nothing is left.
function MenuList.Clean(raw: any): { [string]: number }?
	local out: { [string]: number } = {}
	if type(raw) == "table" then
		for _, e in MenuList.List do
			local v = raw[e.Id]
			if v == MenuList.SEEN or v == MenuList.OPENED then
				out[e.Id] = v
			end
		end
	end
	return if next(out) then out else nil
end

return MenuList
