-- Small fake Roblox for testing one island mini-game service in Lune (dino_nest_test, color_crunch_test, swamp_soup_test, bomb_run_test, hidden_rooms_test, boo_bash_test, star_hop_test, race_test, boss_test, boss_washer_test, flex_test).
-- Clock, players with a movable root part, instances with attributes / children / Triggered, and a registry of fake services.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local V3, CF = roblox.Vector3, roblox.CFrame
local BASE_PARTS = { Part = true, WedgePart = true }

local M = {}

function M.new(zone: any)
	local w: any = { clock = 1000, messages = {}, sounds = {}, fired = {}, crates = {}, cash = {}, fame = {}, knocks = {}, registry = {}, warnings = 0 }

	local function signal(): any
		local fns = {}
		return { Connect = function(_, fn) table.insert(fns, fn) end, Fire = function(_, ...) for _, fn in fns do fn(...) end end }
	end
	local meta: any = {}
	meta.__index = function(o, k)
		local v = meta[k]
		if v ~= nil then return v end
		local p = rawget(o, "_props")
		if k == "Position" and p.CFrame then return p.CFrame.Position end
		return p[k]
	end
	meta.__newindex = function(o, k, v)
		if k == "Parent" then
			local old = o._props.Parent
			if old and old._kids then
				local i = table.find(old._kids, o)
				if i then table.remove(old._kids, i) end
			end
			if v and v._kids then table.insert(v._kids, o) end
		elseif k == "Position" and BASE_PARTS[o._props.ClassName] then
			o._props.CFrame = CF.new(v)
			return
		end
		o._props[k] = v
	end
	function meta:GetAttribute(k) return self._attrs[k] end
	function meta:SetAttribute(k, v) self._attrs[k] = v end
	function meta:GetChildren() return table.clone(self._kids) end
	function meta:GetDescendants()
		local out = {}
		for _, c in self._kids do
			table.insert(out, c)
			table.move(c:GetDescendants(), 1, #c:GetDescendants(), #out + 1, out)
		end
		return out
	end
	function meta:IsDescendantOf(other)
		local up = self.Parent
		while up and up ~= other do up = up.Parent end
		return up ~= nil
	end
	function meta:FindFirstChild(name, deep)
		for _, c in self._kids do
			if c.Name == name then return c end
			local hit = deep and c:FindFirstChild(name, true)
			if hit then return hit end
		end
		return nil
	end
	function meta:FindFirstChildOfClass(c)
		for _, k in self._kids do if k.ClassName == c then return k end end
		return nil
	end
	function meta:FindFirstChildWhichIsA(c)
		for _, k in self._kids do if k:IsA(c) then return k end end
		return nil
	end
	function meta:IsA(c) return self.ClassName == c or (c == "BasePart" and BASE_PARTS[self.ClassName] == true) end
	function meta:Destroy()
		self.Parent = nil
		self._props.Destroyed = true
	end
	function meta:GetPivot()
		local root = self.PrimaryPart or self:FindFirstChild("HumanoidRootPart")
		return if root then root.CFrame else CF.new()
	end
	function meta:PivotTo(cf) -- the root part follows; enough for these services
		local root = self.PrimaryPart or self:FindFirstChild("HumanoidRootPart")
		if root then root.CFrame = cf end
	end
	function w.inst(class: string, name: string?, parent: any?): any
		local o = setmetatable({ _props = { ClassName = class, Name = name or class, Triggered = signal() }, _attrs = {}, _kids = {} }, meta)
		if parent then o.Parent = parent end
		return o
	end

	function meta:Clone()
		local copy = w.inst(self.ClassName, self.Name)
		for k, v in self._props do
			if k ~= "Parent" and k ~= "Triggered" then copy._props[k] = v end
		end
		copy._attrs = table.clone(self._attrs)
		for _, c in self._kids do c:Clone().Parent = copy end
		return copy
	end

	local workspaceMock = w.inst("Workspace")
	meta.GetServerTimeNow = function() return w.clock end
	w.workspace = workspaceMock
	w.replicated = w.inst("ReplicatedStorage")
	local names = setmetatable({}, { __index = function(_, k) return k end })
	names.IslandDecor = names
	names.Bosses = names
	local players = { list = {}, PlayerRemoving = signal() }
	function players:GetPlayers() return table.clone(self.list) end
	function players:GetPlayerFromCharacter(char)
		for _, p in self.list do if p.Character == char then return p end end
		return nil
	end
	w.players = players

	function w.player(name: string, at: any, level: number?): any
		local p = w.inst("Player", name)
		p.DisplayName, p.level = name, level or 100
		local char = w.inst("Model", name)
		local hum = w.inst("Humanoid", "Humanoid", char)
		hum.Health = 100
		local root = w.inst("Part", "HumanoidRootPart", char)
		root.CFrame = CF.new(at)
		p.Character = char
		table.insert(players.list, p)
		return p
	end
	function w.move(p: any, to: any) p.Character:FindFirstChild("HumanoidRootPart").CFrame = CF.new(to) end
	function w.at(p: any): any return p.Character:FindFirstChild("HumanoidRootPart").Position end
	function w.told(p: any, text: string): boolean
		for _, m in w.messages do if m[1] == p and string.find(m[2], text, 1, true) then return true end end
		return false
	end
	function w.kick(p: any)
		table.remove(players.list, table.find(players.list, p) :: number)
		players.PlayerRemoving:Fire(p)
	end

	w.registry.MapService = {
		GetZones = function() return { zone } end,
		CanEnter = function(_, p) return p.level >= zone.MinLevel end,
	}
	w.registry.DataService = {
		Get = function(a, b) return if (b or a).noData then nil else {} end,
		AddCash = function(_, p, n) w.cash[p] = (w.cash[p] or 0) + n end,
	}
	w.registry.InfluencerService = { GetIncomePerSecond = function() return 100 end }
	w.registry.LevelService = { AddXP = function(_, p, n) w.fame[p] = (w.fame[p] or 0) + n end }
	w.registry.CombatService = {
		IsKnocked = function(_, p) return p.knocked == true end,
		Knock = function(_, p, _, damage) table.insert(w.knocks, { p, damage }) return true end,
	}
	w.registry.CrateService = {
		IsCarryingOnFoot = function(_, p) return p.carrying == true end,
		SpawnMapCrate = function(_, id, at, opts)
			if w.noRoom then return nil end
			local m = w.inst("Model", "Crate")
			table.insert(w.crates, { Id = id, At = at, Opts = opts, Model = m })
			return m
		end,
	}

	local remotes: any = {} -- w.remote("Name").OnServerEvent:Fire(player) = what a client sends
	function w.remote(name: string): any return w.load("Remotes").Event(name) end
	local cache: any, env: any = {}, nil
	function w.load(name: any): any
		if name == "Registry" then return w.registry end
		if name == "Remotes" then
			return { Event = function(event)
				remotes[event] = remotes[event] or { OnServerEvent = signal(), FireClient = function(_, p, ...)
					if event == "Notify" then table.insert(w.messages, { p, (...) }) else table.insert(w.fired, { event, p, ... }) end
				end, FireAllClients = function(_, ...)
					table.insert(w.fired, { event, "all", ... })
				end }
				return remotes[event]
			end }
		end
		if name == "Sounds" then return { PlayAt = function(key) table.insert(w.sounds, key) end } end
		if cache[name] == nil then
			local path = if string.find(name, "Service$") then "src/server/Services/" elseif name == "IslandGame" or name == "AvatarModel" then "src/server/" elseif name == "RaceStart" or name == "FlexLawn" or name == "DecorKit" or name == "BiomeKit" or string.find(name, "^HiddenRoom[DS]") and name ~= "HiddenRoomService" then "src/server/IslandDecor/" elseif name == "Crab" or name == "Washer" then "src/server/Bosses/" else "src/shared/"
			cache[name] = luau.load(fs.readFile(path .. name .. ".luau"), { debugName = name, environment = env, injectGlobals = true })()
		end
		return cache[name]
	end
	env = {
		Random = { new = function() return { NextNumber = function(_, a, b) return (a or 0) + math.random() * ((b or 1) - (a or 0)) end, NextInteger = function(_, a, b) return math.random(a, b) end } end },
		Color3 = roblox.Color3, Vector3 = V3, CFrame = CF, Enum = roblox.Enum, UDim2 = roblox.UDim2, Vector2 = roblox.Vector2,
		script = { Parent = setmetatable({ Parent = names }, { __index = function(_, k) return k end }) },
		require = w.load, workspace = workspaceMock,
		game = { GetService = function(_, n)
			if n == "Players" then return players end
			return setmetatable({ Shared = names }, { __index = w.replicated, __newindex = w.replicated })
		end },
		Instance = { new = function(c, parent) return w.inst(c, nil, parent) end },
		task = { wait = function() error("stop") end, spawn = function(fn, ...) fn(...) end },
		warn = function(...) w.warnings += 1 print("WARN", ...) end,
	}
	w.env = env -- a test may add what its service needs on top
	-- the service parents its state here; keep one object so FindFirstChild works
	local shared = w.replicated
	shared.Shared = names
	env.game = { GetService = function(_, n) return if n == "Players" then players else shared end }

	-- HiddenRoomService with its real doors and rooms
	function w.hiddenRooms(): (any, any)
		env.Font = roblox.Font
		env.ColorSequence, env.NumberSequence, env.NumberSequenceKeypoint, env.NumberRange = roblox.ColorSequence, roblox.NumberSequence, roblox.NumberSequenceKeypoint, roblox.NumberRange
		meta.AddTag = function() end
		return w.load("HiddenRoomService"), w.load("HiddenRoomDoors")
	end

	-- run the service step for `seconds`, calling each(clock) before every step
	function w.run(service: any, seconds: number, each: (() -> ())?)
		for _ = 1, math.round(seconds / 0.1) do
			w.clock += 0.1
			if each then each() end
			service._step()
		end
	end
	function w.averageIncome(crateId: string): number
		local Config = w.load("Config")
		local sum, weight = 0, 0
		for rarity, share in Config.Crates[crateId].Odds do
			local pool = Config.CratePool(crateId, rarity)
			for _, inf in pool do sum += share * inf.Income / #pool end
			weight += share
		end
		return sum / weight
	end
	function w.averageOf(crates: { [string]: number }): number
		local sum, weight = 0, 0
		for id, share in crates do
			sum += share * w.averageIncome(id)
			weight += share
		end
		return sum / weight
	end
	return w
end

return M
