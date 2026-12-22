-- Test drops in the showroom. Run from the repo root with Lune: `lune run tests/showroom_tests_test`
-- Checks: every guaranteed crate really has its rarity; the gacha scene places every frame without errors and
-- keeps the influencer in the picture on phones and wide screens; the trade-up test works on its fake inventory,
-- never talks to the server and ends when the window closes.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

-- anything you ask of it exists and does nothing
local function dummy(): any
	local d
	d = setmetatable({}, {
		__index = function()
			return d
		end,
		__newindex = function() end,
		__call = function()
			return d
		end,
		__iter = function()
			return next, {}
		end,
	})
	return d
end

local env: any
local cache: { [string]: any } = {}
local function node(path: string): any
	return setmetatable({ __path = path }, {
		__index = function(_, k)
			if k == "Parent" then
				return node((path:gsub("/[^/]+$", "")))
			elseif k == "FindFirstChild" or k == "WaitForChild" then
				return function(_, n)
					return node(path .. "/" .. n)
				end
			end
			return node(path .. "/" .. k)
		end,
	})
end
local function req(n: any): any
	local p = n.__path
	if cache[p] == nil then
		local e = table.clone(env)
		e.script = node(p)
		cache[p] = luau.load(fs.readFile(p .. ".luau"), { debugName = p, environment = e, injectGlobals = true })()
	end
	return cache[p]
end

env = {}
for k, v in roblox :: any do
	env[k] = v
end
env.CFrame = setmetatable({
	identity = roblox.CFrame.new(),
	lookAt = function(p, q)
		local l = (q - p).Unit
		local r = l:Cross(roblox.Vector3.new(0, 1, 0)).Unit
		return roblox.CFrame.fromMatrix(p, r, r:Cross(l), -l)
	end,
}, { __index = roblox.CFrame })
local shared = node("src/shared")
env.game = {
	GetService = function(_, name)
		return if name == "ReplicatedStorage" then { Shared = shared, WaitForChild = function() return shared end } else dummy()
	end,
}
env.require = req
env.warn = print
local spun: { () -> () } = {}
env.task = {
	delay = function(_, fn)
		table.insert(spun, fn)
	end,
	spawn = function(fn, ...)
		fn(...)
	end,
}

local Config = req(node("src/shared/Config"))

-- 1) guaranteed crates
local server = fs.readFile("src/server/Showroom.server.luau")
local seen = {}
for rarity, crate in server:gmatch('{ rarity = "(%w+)", crate = "([%w_]+)" }') do
	seen[rarity] = true
	check(Config.Crates[crate] and (Config.Crates[crate].Odds[rarity] or 0) > 0, crate .. " has no odds for " .. rarity)
	local pool = Config.CratePool(crate, rarity)
	check(#pool > 0, crate .. " has nobody for " .. rarity)
	for _, inf in pool do
		check(inf.Rarity == rarity, inf.Id .. " is not " .. rarity)
	end
end
for _, rarity in Config.RarityList do
	check(seen[rarity], "no test crate for " .. rarity)
end
local who = server:match('GACHA_INFLUENCER = "([%w_]+)"')
check(Config.Influencers[who], "gacha influencer does not exist")

-- hammer + gacha crate: every rarity of its cycle exists in it, and every second one goes to the gacha scene
local mix = server:match('MIX_CRATE = "([%w_]+)"')
local cycle = {}
for rarity in server:match("MIX_ORDER = {(.-)}"):gmatch('"(%w+)"') do
	table.insert(cycle, rarity)
end
check(#cycle > 0, "no cycle for the hammer + gacha crate")
for i, rarity in cycle do
	check(#Config.CratePool(mix, rarity) > 0 and (Config.Crates[mix].Odds[rarity] or 0) > 0, mix .. " has nobody for " .. rarity)
	check((Config.Rarities[rarity].Order >= Config.CrateUpgrade.CutsceneFromOrder) == (i % 2 == 0), "hammer + gacha crate: wrong ending for no. " .. i)
end

-- 2) gacha scene
cache["src/client/UI/Theme"] = { IsTouch = function() return true end }
local Scene = req(node("src/client/UI/GachaScene"))
local frames = 0
local function finite(v: any): boolean
	return v == v and math.abs(v) < 1e6
end
local ids = if process.args[1] == "all" then {} else { who, "case_uh", "prime_twins", "mrfeast" }
if process.args[1] == "all" then
	for _, inf in Config.InfluencerList do
		table.insert(ids, inf.Id)
	end
end
for _, id in ids do
	if not Config.Influencers[id] then
		continue
	end
	local st = Scene.NewStage(id, roblox.Instance.new("ScreenGui"))
	for _, aspect in { 0.5, 1.33, 2.2 } do
		-- the flight is the same for everyone: the others only need the frames where they are shown
		for t = if id == who then 0 else 13.25, 16, if id == who then 0.125 else 0.55 do
			frames += 1
			local cam, fov = st:Update(t, aspect)
			check(finite(cam.X) and finite(cam.LookVector.X) and fov > 20 and fov < 100, string.format("%s: bad camera at %.2f", id, t))
			for _, p in st.Folder:GetDescendants() do
				if p:IsA("BasePart") and p.Transparency < 1 then
					local s = p.Size
					if p.Transparency < 0.5 and p.Material.Name ~= "Neon" then
						-- a camera inside a solid part would show a plain colour
						local v = p.CFrame:PointToObjectSpace(cam.Position)
						check(math.abs(v.X) > s.X / 2 + 0.3 or math.abs(v.Y) > s.Y / 2 + 0.3 or math.abs(v.Z) > s.Z / 2 + 0.3 or p.Name:find("Cloud"), string.format("%s: camera inside %s at %.3f", id, p.Name, t))
					end
					check(finite(p.CFrame.X) and s.X > 0 and s.Y > 0 and s.Z > 0 and math.max(s.X, s.Y, s.Z) <= 2048, string.format("%s: bad part %s at %.2f", id, p.Name, t))
				end
			end
			if t >= Scene.Times.REVEAL + 1 then
				-- head and feet between the top bar and the name plate, sides on the screen
				local tan = math.tan(math.rad(fov / 2))
				local base = st.Figure[1].Part.CFrame * st.Figure[1].Rel:Inverse()
				for _, y in { 0, st.FigSize.Y } do
					for _, x in { -st.FigSize.X / 2, st.FigSize.X / 2 } do
						local v = cam:PointToObjectSpace((base * roblox.CFrame.new(x, y, 0)).Position)
						local sx, sy = v.X / (-v.Z * tan * aspect), v.Y / (-v.Z * tan)
						check(v.Z < 0 and math.abs(sx) < 1 and sy < 0.9 and sy > -0.36, string.format("%s: out of the picture at %.2f, aspect %.2f (%.2f, %.2f)", id, t, aspect, sx, sy))
					end
				end
			end
		end
	end
end

-- the same scene started from the hammer room (UI/CrateOpening): no cut, words on the screen, the room comes back whole
env.Random = {
	new = function(seed: number)
		local n = seed
		return {
			NextNumber = function()
				n = (n * 16807 + 7) % 2147483647
				return n / 2147483647
			end,
			NextInteger = function(_, a: number, b: number)
				n = (n * 16807 + 7) % 2147483647
				return a + n % (b - a + 1)
			end,
		}
	end,
}
env.TweenInfo = dummy()
cache["src/client/UI/Theme"] = setmetatable({ IsTouch = function() return true end }, { __index = function() return dummy() end })
cache["src/shared/Sounds"] = dummy()
local source = fs.readFile("src/client/UI/CrateOpening.luau"):gsub("return CrateOpening%s*$", [[
	return { room = function(f, d) sceneFolder = f; dynFolder = d; buildRoom() end, tier = applySceneTier, blast = blastRoom, restore = restoreRoom, words = HYPE_WORDS, colors = HYPE_COLORS, stage = STAGE_CF }]])
env.script = node("src/client/UI/CrateOpening")
local room = luau.load(source, { debugName = "CrateOpening", environment = env, injectGlobals = true })()
local roomFolder, dyn = roblox.Instance.new("Folder"), roblox.Instance.new("Folder")
room.room(roomFolder, dyn)
for tier = 1, 5 do
	room.tier(tier)
	local before = {}
	for _, p in roomFolder:GetDescendants() do
		if p:IsA("BasePart") then
			table.insert(before, { Part = p, CF = p.CFrame, Size = p.Size, Color = p.Color })
		end
	end
	room.blast(0.4)
	local moved = 0
	for _, b in before do
		moved += if b.Part.CFrame ~= b.CF then 1 else 0
	end
	for _, l in roomFolder:GetDescendants() do
		check(not l:IsA("Light") or not l.Enabled, "tier " .. tier .. ": " .. l.ClassName .. " still shines on the influencer")
	end
	check(moved > 6, "tier " .. tier .. ": the blast moved only " .. moved .. " parts")
	room.blast(9)
	for _, b in before do
		local v = b.Part.CFrame.Position - room.stage.Position
		check(b.Part.Transparency == 1 or v.Magnitude > 5000 or v.Y <= 0.6, "tier " .. tier .. ": " .. b.Part.Name .. " still hangs in the air")
	end
	room.restore()
	for _, b in before do
		check(b.Part.CFrame == b.CF and b.Part.Size == b.Size and b.Part.Color == b.Color, "tier " .. tier .. ": " .. b.Part.Name .. " did not come back")
	end
end
for order = 5, 8 do
	local id
	for _, inf in Config.InfluencerList do
		if Config.Rarities[inf.Rarity].Order == order then
			id = inf.Id
			break
		end
	end
	local words = {}
	for i, w in room.words[order] do
		words[i] = { Text = w, Color = room.colors[i] }
	end
	local from = env.CFrame.lookAt((room.stage * roblox.CFrame.new(-1.2, 6, -16)).Position, (room.stage * roblox.CFrame.new(-1.2, 5, 0)).Position)
	for _, aspect in { 0.5, 1.78 } do
		local st = Scene.NewStage(id, roblox.Instance.new("ScreenGui"), { Origin = room.stage * roblox.CFrame.new(0, 0.6, 0), Cam = from, Fov = 50, Words = words, Odds = "1 IN 5" })
		local seenWords, last, lastStep = {}, from, 0
		for t = Scene.Times.CHARGE, Scene.Times.IMPACT - 0.01, 1 / 30 do
			frames += 1
			local cam = st:Update(t, aspect)
			local step = (cam.Position - last.Position).Magnitude
			-- fast is fine (the dive), a sudden change of speed is a cut
			check(math.abs(step - lastStep) < 4, string.format("%s: camera jumps %.1f studs at %.2f", id, step, t))
			last, lastStep = cam, step
			for _, list in { st.UI.Words, st.UI.Letters } do
				for _, l in list do
					if l.TextTransparency < 0.1 then
						seenWords[l] = true
						local x, w = l.Position.X.Scale, l.Size.X.Scale
						check(list == st.UI.Words or x - w / 3 > 0 and x + w / 3 < 1, string.format("%s: %s off the screen at aspect %.2f", id, l.Text, aspect))
					end
				end
			end
		end
		for _, l in st.UI.Words do
			check(seenWords[l], id .. ": word never shown: " .. l.Text)
		end
		for _, l in st.UI.Letters do
			check(seenWords[l], id .. ": letter never shown: " .. l.Text)
		end
	end
end

-- 3) trade-up test
local panel: any = { IsOpen = false, OnOpen = {}, Content = dummy(), Title = {} }
function panel.Open(self: any)
	self.IsOpen = true
	for _, fn in self.OnOpen do
		fn()
	end
end
function panel.Close(self: any)
	self.IsOpen = false
end
local buttons: { [string]: () -> () } = {}
local theme = setmetatable({
	Mutation = function(name: string?)
		return { Name = name or "Normal" }
	end,
	Panel = function()
		return panel
	end,
	Button = function(p: any)
		if p.Text then
			buttons[p.Text:match("^[%u ]+") or p.Text] = p.Callback
		end
		return dummy()
	end,
}, { __index = function() return dummy() end })
cache["src/client/UI/Theme"] = theme
local wheel: any = nil
local answer: any = nil
cache["src/client/UI/TradeUpWheel"] = {
	Init = function() end,
	IsOpen = function() return false end,
	Open = function(o) wheel = o end,
	Answer = function(r) answer = r end,
}
cache["src/shared/Remotes"] = { Event = dummy }
local fired = 0
local changed: any = nil
local ctx: any = {
	Snapshot = { Influencers = {}, Discovered = {} },
	SnapshotChanged = { Connect = function(_, fn) changed = fn end },
	RegisterPanel = function() end,
	Toast = function() end,
	Fire = function() fired += 1 end,
	OpenPanel = function() panel:Open() end,
}
local UI = req(node("src/client/UI/TradeUp"))
UI.Init(ctx)
UI.OpenTest()
check(panel.IsOpen and panel.Title.Text == "TRADE UP (TEST)", "test window did not open")
for round = 1, 12 do
	wheel, answer = nil, nil
	buttons["AUTO FILL"]()
	buttons["TRADE UP"]()
	if not wheel then
		check(round > 1, "auto fill + trade up did not open the wheel")
		break
	end
	check(#wheel.Pool > 0 and Config.Rarities[wheel.Rarity], "wheel has no fields")
	wheel.OnSpin()
	table.remove(spun)()
	check(answer and table.find(wheel.Pool, answer.Id) and answer.Rarity == wheel.Rarity and answer.Stars >= 1, "bad result on the wheel")
	wheel.OnClose()
	check(panel.IsOpen and panel.Title.Text == "TRADE UP (TEST)", "test mode was lost after the wheel")
	changed()
end
check(fired == 0, "the trade-up test sent something to the server")
check(next(ctx.Snapshot.Influencers) == nil, "the trade-up test changed the real inventory")
panel:Close()
check(panel.Title.Text == "TRADE UP", "test mode did not end with the window")
wheel = nil
panel:Open()
buttons["AUTO FILL"]()
buttons["TRADE UP"]()
check(wheel == nil, "the normal window still uses the fake inventory")

print(string.format("showroom tests: %d scene frames checked, %d failed", frames, failed))
if failed > 0 then
	process.exit(1)
end
