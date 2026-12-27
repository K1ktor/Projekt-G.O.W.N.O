-- Wall of Shame. Run from the repo root: `lune run tests/wall_of_shame_test`
-- Checks the texts, who gets a picture, that the wall stands on free ground, and runs the real model, ShameService and
-- WallOfShame.client on small stand-ins. With a file name it also writes the pictures as HTML.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local V3, CF = roblox.Vector3, roblox.CFrame

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

----------------------------------------------------------------------
-- Clock and threads
----------------------------------------------------------------------
local DT = 1 / 30
local clock = 100
local sleeping: { { At: number, Co: thread, From: number } } = {}
local function resume(co: thread, ...: any)
	local ok, err = coroutine.resume(co, ...)
	check(ok, "error: " .. tostring(err))
end
local function wait(t: number?): number
	table.insert(sleeping, { At = clock + math.max(t or 0, DT), Co = coroutine.running(), From = clock })
	return coroutine.yield()
end
local function spawn(fn: any, ...: any)
	resume(coroutine.create(fn), ...)
end
local onFrame: (() -> ())? = nil
local function advance(seconds: number)
	local stop = clock + seconds
	while clock < stop do
		clock += DT
		local due = {}
		for i = #sleeping, 1, -1 do
			if sleeping[i].At <= clock + 1e-6 then
				table.insert(due, 1, table.remove(sleeping, i))
			end
		end
		for _, s in due do
			resume(s.Co, clock - s.From)
		end
		if onFrame then
			onFrame()
		end
	end
end

----------------------------------------------------------------------
-- Stand-ins
----------------------------------------------------------------------
local function signal(): any
	local fns = {}
	return {
		Connect = function(_, fn) table.insert(fns, fn) end,
		Fire = function(_, ...) for _, fn in fns do spawn(fn, ...) end end,
		Wait = function() return wait(DT) end,
	}
end
local made = 0
local M: any = {}
local function inst(class: string, props: any?): any
	local raw: any = { ClassName = class, Name = class, Kids = {}, Attrs = {}, Triggered = signal() }
	made += 1
	local o
	o = setmetatable({}, {
		__index = function(_, k)
			if k == "Position" and raw.CFrame then return raw.CFrame.Position end
			if raw[k] ~= nil then return raw[k] end
			if M[k] then return M[k] end
			for _, kid in raw.Kids do if kid.Name == k then return kid end end
			return nil
		end,
		__newindex = function(_, k, v)
			if k == "Parent" then
				if raw.Parent then
					local at = table.find(raw.Parent.Kids, o)
					if at then table.remove(raw.Parent.Kids, at) end
				end
				if v then table.insert(v.Kids, o) end
			elseif k == "CFrame" then
				local p = v.Position
				check(p.X == p.X and p.Y == p.Y and p.Z == p.Z, "a part at NaN")
			end
			raw[k] = v
		end,
	})
	for k, v in props or {} do o[k] = v end
	return o
end
function M:FindFirstChild(n) for _, k in self.Kids do if k.Name == n then return k end end return nil end
M.WaitForChild = M.FindFirstChild
function M:FindFirstChildOfClass(c) for _, k in self.Kids do if k.ClassName == c then return k end end return nil end
function M:FindFirstChildWhichIsA(c) for _, k in self.Kids do
	local hit = if k.ClassName == c then k else k:FindFirstChildWhichIsA(c)
	if hit then return hit end
end return nil end
function M:IsA(c) return self.ClassName == c or c == "BasePart" and self.ClassName == "Part" end
function M:GetAttribute(k) return self.Attrs[k] end
function M:SetAttribute(k, v)
	if self.Attrs[k] ~= v then
		self.Attrs[k] = v
		self:GetAttributeChangedSignal(k):Fire()
	end
end
function M:GetAttributeChangedSignal(k)
	self.Attrs["$" .. k] = self.Attrs["$" .. k] or signal()
	return self.Attrs["$" .. k]
end
function M:GetChildren() return table.clone(self.Kids) end
function M:Destroy() self.Parent = nil; self.Gone = true end
function M:PivotTo(cf) (self.PrimaryPart or self:FindFirstChild("HumanoidRootPart")).CFrame = cf end
function M:ChangeState() end
function M:Emit(n) check(n > 0, "emits nothing") end
function M:RequestStreamAroundAsync() end

local random = Random
if not random then
	random = { new = function(seed)
		local s = (seed or 7) % 2147483647 + 1
		local function nxt() s = s * 48271 % 2147483647; return s / 2147483647 end
		return {
			NextNumber = function(_, a, b) a, b = a or 0, b or 1; return a + (b - a) * nxt() end,
			NextInteger = function(_, a, b) return a + math.floor(nxt() * (b - a + 1)) end,
			NextUnitVector = function() return V3.new(nxt() - 0.5, nxt() - 0.5, nxt() + 0.01).Unit end,
		}
	end } :: any
end

local workspaceStub = inst("Workspace")
local people: { any } = {}
local function newPlayer(name: string, id: number, pos: any): any
	local char = inst("Model", { Name = name })
	inst("Part", { Name = "HumanoidRootPart", Parent = char, CFrame = CF.new(pos), AssemblyLinearVelocity = V3.zero, Anchored = false })
	inst("Part", { Name = "Head", Parent = char, CFrame = CF.new(pos + V3.new(0, 1.5, 0)) })
	inst("Humanoid", { Parent = char, Health = 100, PlatformStand = false })
	return inst("Player", { Name = name, DisplayName = name, UserId = id, Character = char })
end
local function rootOf(p: any): any
	return p.Character:FindFirstChild("HumanoidRootPart")
end

local tagged: { any } = {}
local sounds: { [string]: number } = {}
local remotes: any = {}
local function event(name: string): any
	remotes[name] = remotes[name] or { OnClientEvent = signal(), Sent = {} }
	local r = remotes[name]
	r.FireAllClients = function(_, ...) table.insert(r.Sent, { ... }) end
	r.FireClient = function(_, ...) table.insert(r.Sent, { ... }) end
	return r
end
local services: any = {
	Players = { GetPlayers = function() return people end, PlayerRemoving = signal(), GetPlayerByUserId = function(_, id) for _, p in people do if p.UserId == id then return p end end return nil end },
	CollectionService = { AddTag = function(_, m) table.insert(tagged, m) end, GetTagged = function() return tagged end, GetInstanceAddedSignal = function() return signal() end },
	RunService = { Heartbeat = signal() },
	TweenService = { Create = function(_, i, _, goal) return { Play = function() for k, v in goal do i[k] = v end end } end },
}
local modules: any = {}
local function node(path: string): any
	return setmetatable({}, { __index = function(_, k)
		if k == "Parent" then return node((path:gsub("/[^/]+$", ""))) end
		if k == "WaitForChild" then return function(_, n) return node(path .. "/" .. n) end end
		if k == "Path" then return path end
		return node(path .. "/" .. k)
	end })
end
services.ReplicatedStorage = node("RS")

local env: any = {}
for k, v in roblox :: any do env[k] = v end
env.CFrame = setmetatable({ lookAt = function(p, q, up) -- Lune's own one is transposed
	local l = (q - p).Unit
	up = up or V3.yAxis
	if math.abs(l:Dot(up)) > 0.9999 then up = V3.xAxis end
	local r = l:Cross(up).Unit
	return CF.fromMatrix(p, r, r:Cross(l), -l)
end }, { __index = CF }) :: any
env.Random = random
env.TweenInfo = { new = function() return {} end }
env.Instance = { new = inst }
env.typeof = function(v) return if type(v) == "table" then "Instance" else typeof(v) end
env.game = { GetService = function(_, n) return services[n] end }
env.workspace = workspaceStub
env.warn = function(...) check(false, "warning: " .. table.concat({ ... }, " ")) end
env.os = { clock = function() return clock end }
env.task = { wait = wait, spawn = function(fn, ...) if type(fn) == "thread" then resume(fn, ...) else spawn(fn, ...) end end, delay = function(t, fn) spawn(function() wait(t); fn() end) end }
env.require = function(n) return assert(modules[n.Path], "no module " .. n.Path) end
local function run(path: string, where: string): any
	local e = table.clone(env)
	e.script = node(where)
	return luau.load(fs.readFile(path), { debugName = path, environment = e, injectGlobals = true })()
end

local Plan = run("src/shared/ShamePlan.luau", "RS/Shared/ShamePlan")
local soundList = fs.readFile("src/shared/Sounds.luau")
modules["RS/Shared/ShamePlan"] = Plan
modules["RS/Shared/Remotes"] = { Event = event }
modules["RS/Shared/Sounds"] = { PlayAt = function(key, where)
	check(soundList:find("\n\t" .. key .. " = {"), "no sound " .. key)
	check(where ~= nil, "sound nowhere: " .. key)
	sounds[key] = (sounds[key] or 0) + 1
end }
check(fs.readFile("src/shared/Remotes.luau"):find('"ShameFx"', 1, true), "remote missing")
check(fs.readFile("src/server/Services/DataService.luau"):find("NoShame = ", 1, true), "the save forgets NoShame")

----------------------------------------------------------------------
-- Texts and place
----------------------------------------------------------------------
local function text(t: string, max: number)
	check(#t <= max, `{#t} characters: {t}`)
	check(not t:find("[^\32-\126]"), "plain characters only: " .. t)
end
local noted = ""
for _, f in { "PrankService", "VehicleService", "RaceService" } do noted ..= fs.readFile("src/server/Services/" .. f .. ".luau") end
for _, k in Plan.Kinds do
	text(k.Title, Plan.MaxTitle + 2)
	check((k.Stat == nil) ~= (k.Note == nil), k.Id .. ": Stat or Note")
	check(not k.Note or noted:find(`"{k.Note}"`, 1, true), `nobody reports {k.Note}`)
	for _, j in k.Jokes do text(j, Plan.MaxText) end
end
for _, v in Plan.Vacant do text(v[1], Plan.MaxTitle) text(v[2], Plan.MaxText) end
for _, t in Plan.Excuses do text(t, Plan.MaxText) end
for _, t in Plan.Stamps do text(t, 14) end
for _, g in Plan.Gags do for _, t in g.Lines do text(t, Plan.MaxText) end end

local home = Plan.CFrame()
local half = Plan.Slots * Plan.Pitch / 2 + 1
for _, c in { V3.new(-half, 0, 1), V3.new(half, 0, 1), V3.new(half, 0, -9), V3.new(-half, 0, -9), Plan.Box } do
	local p = home:PointToWorldSpace(c)
	check(p.X > -84, `in a base at {p}`)
	check(p.Z > 35, `in the signposts at {p}`)
	check((p - V3.new(-42, p.Y, 50)).Magnitude > 9, `in the Viral Run portal at {p}`)
end
for i = 1, Plan.Slots do
	local s = Plan.Slot(i)
	check(Plan.SlotAt((home * CF.new(s.X, 3, -5)).Position) == i, "SlotAt " .. i)
end
check(not Plan.SlotAt((home * CF.new(0, 3, 5)).Position), "a visit from behind")
check(not Plan.SlotAt((home * CF.new(0, 3, -20)).Position), "a visit from far away")

----------------------------------------------------------------------
-- Who hangs where
----------------------------------------------------------------------
local function count(t: any): number local n = 0 for _ in t do n += 1 end return n end
do
	local all = {}
	for _, k in Plan.Kinds do all[k.Id] = k.Min * 50 end
	check(count(Plan.Choose({}, {}, 2)) == 0, "pictures of nobody")
	check(count(Plan.Choose({ { UserId = 1, Values = { falls = 1 } } }, {}, 2)) == 0, "one fall is not a record")
	check(count(Plan.Choose({ { UserId = 1, Values = all } }, {}, 2)) == 2, "alone: two pictures")
	local both = Plan.Choose({ { UserId = 1, Values = all }, { UserId = 2, Values = { pie = 1, falls = 2 } } }, {}, 2)
	check(count(both) == 2, "no record for the second one")
	local dice = random.new(3)
	local old = {}
	for _ = 1, 500 do
		local people = {}
		for id = 1, dice:NextInteger(1, 8) do
			local v = {}
			for _, k in Plan.Kinds do v[k.Id] = dice:NextInteger(0, k.Min * 6) end
			people[id] = { UserId = id, Values = v }
		end
		local now = Plan.Choose(people, old, 2)
		local per, kinds = {}, {}
		for i, pick in now do
			check(i >= 1 and i <= Plan.Slots and not kinds[pick.Kind], "bad place or the same record twice")
			kinds[pick.Kind] = true
			per[pick.UserId] = (per[pick.UserId] or 0) + 1
			for _, p in people do check(p.Values[pick.Kind] <= pick.Value, "not the record") end
			for j, was in old do
				check(was.Kind ~= pick.Kind or was.UserId ~= pick.UserId or i == j, "a picture moved")
			end
		end
		for _, n in per do check(n <= 2, "too many pictures of one player") end
		now = Plan.Choose(people, now, 2) -- after a draw it may need one more round
		local again = Plan.Choose(people, now, 2)
		for i, pick in now do check(again[i] and again[i].Kind == pick.Kind, "not stable") end
		old = now
	end
end

----------------------------------------------------------------------
-- ShameService with the real model
----------------------------------------------------------------------
modules["RS/Shared/WorldText"] = run("src/shared/WorldText.luau", "RS/Shared/WorldText")
modules["Srv/IslandDecor/DecorKit"] = run("src/server/IslandDecor/DecorKit.luau", "Srv/IslandDecor/DecorKit")
local map = inst("Folder", { Name = "Map", Parent = workspaceStub })
local decor = inst("Folder", { Name = "Decor", Parent = map })
local model = run("src/server/IslandDecor/WallOfShame.luau", "Srv/IslandDecor/WallOfShame")(home):Done(decor)

local saves: any, tutorial: any = {}, {}
local loaded = signal()
modules["Srv/Registry"] = {
	DataService = { Get = function(p) return saves[p] end, QueuePush = function() end, Loaded = loaded },
	RewardService = { GetTutorialStep = function(p) return tutorial[p] end },
}
local names = { "Ann", "Bob", "Cid" }
for i, n in names do
	local p = newPlayer(n, i, (home * CF.new(40 + i, 3, -40)).Position)
	p.Parent = workspaceStub
	saves[p] = { Stats = { VoidFalls = 100, TimesRobbed = 50 }, Settings = {} }
	table.insert(people, p)
end
local ann, bob, cid = people[1], people[2], people[3]
local service = run("src/server/Services/ShameService.luau", "Srv/Services/ShameService")
service:Init()
for _, p in people do loaded:Fire(p) end
spawn(function() service:Start() end)
local fx, toasts = event("ShameFx"), event("Notify")
local function slotOf(p: any): number?
	for i = 1, Plan.Slots do if model["Slot" .. i]:GetAttribute("UserId") == p.UserId then return i end end
	return nil
end
local function page(i: number): any return model["Slot" .. i].Picture.Face.Page end
local function goTo(p: any, i: number) rootOf(p).CFrame = CF.new((home * CF.new(Plan.Slot(i).X, 3, -5)).Position) end
advance(20)
check(not slotOf(ann) and not slotOf(bob), "old records from the save count")
saves[ann].Stats.VoidFalls += 5
service.Note(bob, "Pie")
service:Note(bob, "SlowRace", 1.7, "3:33.00")
service.Note(bob, "SlowRace", 1.2, "2:22.00")
saves[cid].Stats.TimesRobbed += 2
tutorial[cid] = "deliver"
advance(Plan.Refresh + 1)
local a, b = slotOf(ann), slotOf(bob)
check(a and b and not slotOf(cid), "wrong pictures")
check(page(a).Count.Text == "x5" and page(a).Nick.Text == "Ann" and page(a).Head.Title.Text == "GRAVITY'S BEST FRIEND", "wrong texts")
local slowest = false
for i = 1, Plan.Slots do slowest = slowest or page(i).Count.Text == "3:33.00" end
check(slowest, "the slowest race is not kept")
check(#toasts.Sent == 2, "messages: " .. #toasts.Sent)
tutorial[cid] = nil
advance(Plan.Refresh + 1)
check(slotOf(cid), "Cid after the tutorial")

local function press(p: any, i: number): any
	local before = #fx.Sent
	model["Slot" .. i].Picture.ShamePrompt.Triggered:Fire(p)
	return if #fx.Sent > before then fx.Sent[#fx.Sent] else nil
end
check(not press(bob, a), "draws from far away")
goTo(bob, a)
advance(1)
check(#fx.Sent == 0, "a gag at somebody else's picture")
for n = 1, #Plan.Doodles do
	check((press(bob, a) or {})[1] == "doodle", "doodle " .. n)
	check(not press(bob, a), "doodles are spammed")
	advance(Plan.DoodleGap + 0.1)
end
check(not press(bob, a), "a doodle too many")
local function drawn(i: number): number local n = 0 for _, d in page(i).Photo.Doodles:GetChildren() do if d.Visible then n += 1 end end return n end
check(drawn(a) == #Plan.Doodles, "doodles do not show")
if process.args[1] then -- the pictures as HTML
	local function css(c: any): string return "#" .. c:ToHex() end
	local function html(o: any): string
		if o.ClassName == "UIStroke" or o.ClassName == "UICorner" or o.Visible == false then return "" end
		local out = ""
		local stroke, corner = o:FindFirstChildOfClass("UIStroke"), o:FindFirstChildOfClass("UICorner")
		local kids = o:GetChildren()
		table.sort(kids, function(x, y) return (x.ZIndex or 1) < (y.ZIndex or 1) end)
		for _, k in kids do out ..= html(k) end
		local s = `position:absolute;overflow:{if o.ClipsDescendants then "hidden" else "visible"};left:{o.Position.X.Scale * 100}%;top:{o.Position.Y.Scale * 100}%;width:{o.Size.X.Scale * 100}%;height:{o.Size.Y.Scale * 100}%;transform:translate(-50%,-50%) rotate({o.Rotation or 0}deg);`
		if o.BackgroundTransparency ~= 1 and o.BackgroundColor3 then s ..= `background:{css(o.BackgroundColor3)};opacity:{1 - (o.BackgroundTransparency or 0)};` end
		if stroke then s ..= `outline:{stroke.Thickness}px solid {css(stroke.Color)};` end
		if corner then s ..= "border-radius:50%;" end
		if o.Text and o.Text ~= "" then out ..= `<div class=t style="color:{css(o.TextColor3)}">{o.Text}</div>` end
		return `<div style="{s}">{out}</div>`
	end
	local all = ""
	for i = 1, Plan.Slots do all ..= `<div style="position:relative;width:258px;height:408px;margin:12px;float:left">{html(page(i))}</div>` end
	fs.writeFile(process.args[1], all)
end

goTo(ann, a)
advance(1)
local visit = fx.Sent[#fx.Sent]
check(visit[3] == 1 and visit[2] == a and visit[1] ~= "doodle", "no gag for Ann")
local n = #fx.Sent
advance(Plan.VisitRest * 2)
check(#fx.Sent == n, "the gag repeats while she stands there")
check((press(ann, a) or {})[1] == "excuse", "no excuse")
check(drawn(a) == 0 and page(a).Photo.Excuse.Visible and not page(a).Photo.Stamp.Visible, "the excuse does not clean")
advance(2)
check(page(a).Photo.Stamp.Visible, "no stamp")
advance(Plan.ExcuseSeconds)
check(not page(a).Photo.Excuse.Visible and not page(a).Photo.Stamp.Visible, "the excuse stays forever")
press(bob, a)
advance(Plan.DoodleSeconds + 2)
check(drawn(a) == 0, "nobody cleans")
goTo(ann, if a == 1 then 5 else 1)
advance(1)
ann.Character:SetAttribute("Disguise", "box")
goTo(ann, a)
n = #fx.Sent
advance(2)
check(#fx.Sent == n, "a gag gives a disguised player away")
ann.Character:SetAttribute("Disguise", nil)

local box = model.Box.ShameBox
box.Triggered:Fire(ann)
check(not slotOf(ann) and saves[ann].Settings.NoShame == true and ann:GetAttribute("ShameHidden") == true, "Ann can't hide")
advance(2)
box.Triggered:Fire(ann)
check(slotOf(ann) and saves[ann].Settings.NoShame == false, "Ann can't come back")
saves[bob].Settings.NoPranks = true
advance(Plan.Refresh + 1)
check(not slotOf(bob), "pranks off, still on the wall")
saves[bob].Settings.NoPranks = nil
table.remove(people, 3)
saves[cid] = nil
services.Players.PlayerRemoving:Fire(cid)
check(not slotOf(cid), "a picture of somebody who left")
advance(Plan.Refresh + 1)
service.Note(cid, "Pie") -- a late report must not fail

----------------------------------------------------------------------
-- WallOfShame.client
----------------------------------------------------------------------
local said: any = {}
modules["Cl/UI/WeaponFeel"] = { Word = function(p, t) check(p and t, "word nowhere") end }
modules["Cl/UI/SpeechBubble"] = {
	new = function() return { Gui = inst("BillboardGui") } end, Hide = function() end,
	Show = function(_, t, anchor) check(anchor, "bubble nowhere") table.insert(said, t) end,
}
services.Players.LocalPlayer = ann
services.Workspace = workspaceStub
workspaceStub.CurrentCamera = { CFrame = CF.new((home * CF.new(0, 8, -20)).Position) }
services.RunService.Heartbeat.Wait = function() return wait(DT) end
run("src/client/WallOfShame.client.luau", "Cl/WallOfShame")
advance(0.2)
a, b = slotOf(ann), slotOf(bob) or 1
check(model["Slot" .. a].Picture.ShamePrompt.ActionText == "Make an excuse" and model["Slot" .. b].Picture.ShamePrompt.ActionText == "Draw on it", "prompt texts")
local draw = remotes.ShameFx.OnClientEvent
local folder = workspaceStub.WallOfShameFx
for _, quality in { "Full", "Low", "Off" } do
	ann:SetAttribute("FxQuality", quality)
	for _, g in Plan.Gags do
		local before = #said
		draw:Fire(g.Id, a, 1, g.Lines[1])
		advance(1)
		check(#said == before + 1, g.Id .. ": nothing said")
		check(quality == "Off" or folder:FindFirstChild(g.Id), g.Id .. ": no such gag")
		if g.Id == "crooked" then draw:Fire(g.Id, a, 1, "again") end
		advance(Plan.GagSeconds)
		check(not folder:FindFirstChild(g.Id), g.Id .. " leaves things behind")
	end
end
local off = model["Slot" .. a].Picture.CFrame.Position - (home * CF.new(Plan.Slot(a))).Position
check(off.Magnitude < 0.01, "the picture stays crooked")
draw:Fire("doodle", a, 2, "nose")
draw:Fire("excuse", a, 1, "It was the lag.")
check(said[#said] == "It was the lag.", "excuse")
ann.Character = nil
draw:Fire("laugh", a, 1, "x")
ann.Character = bob.Character
-- dev console
for _, g in Plan.Gags do check(service.Force(ann) == g.Id, "Force " .. g.Id) end
for i = 1, Plan.Slots do check(model["Slot" .. i]:GetAttribute("UserId") == 1, "Force leaves holes") end

print(if failed == 0 then "OK wall_of_shame_test" else failed .. " checks failed")
process.exit(if failed == 0 then 0 else 1)
