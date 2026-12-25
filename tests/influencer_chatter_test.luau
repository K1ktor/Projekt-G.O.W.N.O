-- Talking influencers. Run from the repo root: `lune run tests/influencer_chatter_test`
-- Checks every line (length, plain ASCII, no duplicates), who may say what, and runs the real
-- InfluencerChatter.client on small stand-ins: distance, limits, dialogs, Low/Off, scenes, stolen models.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

----------------------------------------------------------------------
-- Stand-in instances
----------------------------------------------------------------------
local M = {}
local function new(class: string, name: string?, parent: any?): any
	local self = { _kids = {}, _attrs = {}, _p = { ClassName = class, Name = name or class } }
	local obj = setmetatable(self, {
		__index = function(_, k)
			if self._p[k] ~= nil then return self._p[k] end
			if M[k] then return M[k] end
			for _, c in self._kids do if c.Name == k then return c end end
			return nil
		end,
		__newindex = function(me, k, v)
			if k == "Parent" then
				local old = self._p.Parent
				if old then table.remove(old._kids, table.find(old._kids, me)) end
				if v then table.insert(v._kids, me) end
			end
			self._p[k] = v
		end,
	})
	if parent then obj.Parent = parent end
	return obj
end
function M:IsA(c) return self.ClassName == c or (c == "BasePart" and self.ClassName == "Part") end
function M:GetChildren() return table.clone(self._kids) end
function M:FindFirstChild(n) for _, c in self._kids do if c.Name == n then return c end end return nil end
function M:WaitForChild(n) return self:FindFirstChild(n) or error("no child " .. n) end
function M:GetAttribute(k) return self._attrs[k] end
function M:SetAttribute(k, v) self._attrs[k] = v end
function M:Clone() return new(self.ClassName, self.Name) end
function M:IsDescendantOf(a) local p = self.Parent while p do if p == a then return true end p = p.Parent end return false end
function M:GetPivot() return self.Pivot end

local clock = 100
local rng = { state = 7 }
function rng:NextInteger(a, b) return a + math.floor(self:NextNumber() * (b - a + 1)) end
function rng:NextNumber(a, b)
	self.state = (self.state * 1103515245 + 12345) % 2147483648
	local u = self.state / 2147483648
	return if a then a + u * (b - a) else u
end

local workspace = new("Workspace", "Workspace")
local camera = new("Camera", "Camera")
camera.CameraType = roblox.Enum.CameraType.Custom
workspace.CurrentCamera = camera
local plots = new("Folder", "Plots", workspace)
local me = new("Player", "Me")
me.UserId = 1
local char = new("Model", "Char", workspace)
me.Character = char
local root = new("Part", "HumanoidRootPart", char)
root.Position = Vector3.new(500, 0, 0)

local replicated = new("ReplicatedStorage", "ReplicatedStorage")
local shared = new("Folder", "Shared", replicated)
for _, f in fs.readDir("src/shared") do
	if f:match("%.luau$") then
		new("ModuleScript", (f:gsub("%.luau$", "")), shared).Path = "src/shared/" .. f
	end
end

local cache, env = {}, nil :: any
local function run(path: string, scriptObj: any): any
	local e = table.clone(env)
	e.script = scriptObj
	return luau.load(fs.readFile(path), { debugName = path, environment = e, injectGlobals = true })()
end
local services = {
	Players = { LocalPlayer = me }, ReplicatedStorage = replicated, Workspace = workspace,
	TextService = { GetTextSize = function(_, text, size) return { X = math.min(#text * size * 0.5, 186), Y = size * math.ceil(#text * size * 0.5 / 186) } end },
	TweenService = { Create = function(_, o, _, goal) return { Play = function() for k, v in goal do o[k] = v end end } end },
}
env = {
	Vector3 = Vector3, Vector2 = roblox.Vector2, CFrame = CFrame, Color3 = roblox.Color3, Enum = roblox.Enum, UDim = roblox.UDim, UDim2 = roblox.UDim2,
	workspace = workspace, TweenInfo = { new = function() return {} end }, Random = { new = function() return rng end },
	Instance = { new = function(c) return new(c) end },
	os = { clock = function() return clock end, time = os.time },
	game = { GetService = function(_, n) return services[n] or error("service " .. n) end },
	require = function(m)
		if cache[m] == nil then cache[m] = run(m.Path, m) end
		return cache[m]
	end,
}
local Config = env.require(shared.Config)
local Chatter = env.require(shared.InfluencerChatter)

----------------------------------------------------------------------
-- Lines
----------------------------------------------------------------------
local seen, count = {}, 0
local function line(where: string, text: any)
	count += 1
	check(type(text) == "string" and #text > 0 and #text <= Chatter.MAX_LENGTH, `{where}: length of "{text}"`)
	check(not text:find("[^\32-\126]"), `{where}: plain characters only: "{text}"`)
end
local groups = { hybrid = Chatter.Hybrid, owner = Chatter.Owner, visitor = Chatter.Visitor }
for k, v in Chatter.Theme do groups[k] = v end
for i, v in Chatter.Tier do groups["tier" .. i] = v end
for name, list in groups do
	check(#list >= 3, name .. ": too few lines")
	for _, text in list do
		line(name, text)
		check(not seen[text], "said twice: " .. text)
		seen[text] = true
	end
end
for _, c in Config.CrateList do
	check(not Config.CratePool or c.Order >= 15 or Chatter.Theme[c.Id], "no lines for crate " .. c.Id)
end
local first = {}
for _, d in Chatter.Dialogs do
	check(#d >= 2 and not first[d[1]], "dialog: " .. d[1])
	first[d[1]] = true
	for _, side in { "a", "b" } do
		check(d[side] == nil or Chatter.Theme[d[side]], "dialog theme " .. tostring(d[side]))
	end
	for _, text in ipairs(d) do line("dialog", text) end
end
for id in Chatter.Silent do check(Config.Influencers[id], "silent: no influencer " .. id) end
print(`{count} lines, {#Chatter.Dialogs} dialogs`)

local hybrid = Config.FusionId({ Id = "leo_messy", Mutation = "Normal", Copies = 1 }, { Id = "mrfeast", Mutation = "Gold", Copies = 1 })
check(hybrid and Config.Influencers[hybrid], "hybrid id")
local everyone = { "captain_clout", hybrid }
for _, inf in Config.InfluencerList do table.insert(everyone, inf.Id) end
for i, id in everyone do
	local other = everyone[i % #everyone + 1]
	for _ = 1, 60 do
		local lines, key = Chatter.Next(rng, { { Id = id, Mood = "Owner" }, { Id = other, Mood = "Visitor" } }, function(w) return 3 - w end, {})
		check(lines and key and #lines >= 1, id .. ": says nothing")
		for _, l in lines or {} do
			check(not l.Text:find("[{}]") and #l.Text <= Chatter.MAX_LENGTH + 18, `{id}: "{l.Text}"`)
			local who = if l.Who == 1 then id else other
			if Chatter.Silent[who] then check(l.Text == Config.Influencers[who].Quote, who .. " should stay silent, said " .. l.Text) end
		end
	end
end
check(Chatter.Next(rng, {}, function() return nil end, {}) == nil, "nobody around")
check(Chatter.Next(rng, { { Id = "nope" } }, function() return nil end, {}) == nil, "unknown influencer")

----------------------------------------------------------------------
-- Client
----------------------------------------------------------------------
local function plot(owner: number, x: number): any
	local p = new("Model", "Plot" .. owner, plots)
	p:SetAttribute("OwnerUserId", owner)
	new("Part", "Base", p).Position = Vector3.new(x, 0, 0)
	new("Folder", "Influencers", p)
	return p
end
local function stand(p: any, id: string, x: number, z: number): any
	local m = new("Model", "Influencer", p.Influencers)
	m:SetAttribute("InfluencerId", id)
	m:SetAttribute("OwnerUserId", p:GetAttribute("OwnerUserId"))
	m.Pivot = CFrame.new(x, 0, z)
	local head = new("Part", "Head", m)
	head.Position = Vector3.new(x, 5, z)
	local plate = new("BillboardGui", "InfluencerBillboard", m)
	plate.Adornee, plate.Size, plate.StudsOffsetWorldSpace = head, roblox.UDim2.fromOffset(210, 114), Vector3.new(0, 3.7, 0)
	return m
end
local mine, other = plot(1, 0), plot(2, 300)
for i, id in { "noob_vlogger", "gym_bro_brody", "mrfeast", "tung_tung_tung_sahur", hybrid, "marshmelloh" } do
	stand(mine, id, i * 8 - 28, 0)
end
stand(other, "admin_abuser", 300, 0)

-- the script ends with an endless loop around step(); the test calls step() itself
local source, loops = fs.readFile("src/client/InfluencerChatter.client.luau"):gsub("\nwhile true do.*$", "\nreturn step\n")
assert(loops == 1, "the client's main loop has moved")
local clientEnv = table.clone(env)
local clientFolder = new("Folder", "Client")
new("ModuleScript", "SpeechBubble", new("Folder", "UI", clientFolder)).Path = "src/client/UI/SpeechBubble.luau"
clientEnv.script = new("LocalScript", "InfluencerChatter", clientFolder)
local step = luau.load(source, { debugName = "InfluencerChatter.client", environment = clientEnv, injectGlobals = true })()
local spoken: { [string]: boolean }, talks, most = {}, 0, 0
local shown: { [any]: string } = {}
local function open(): number
	local n = 0
	for _, g in workspace.ChatterFX:GetChildren() do if g.Enabled then n += 1 end end
	return n
end
local function go(seconds: number)
	spoken, talks, most = {}, 0, 0
	for _ = 1, seconds * 2 do
		clock += 0.5
		step()
		for _, g in workspace.ChatterFX:GetChildren() do
			local text = if g.Enabled then g.Body.Box.Text.Text else nil
			if text and shown[g] ~= text then
				spoken[text] = true
				talks += 1
			end
			shown[g] = text
		end
		most = math.max(most, open())
	end
end
local function said(list: { string }): boolean
	for _, t in list do if spoken[t] then return true end end
	return false
end

go(10)
check(talks == 0, "far away: silence")
root.Position = Vector3.new(0, 3, 10)
go(600)
print(`10 min in the base: {talks} bubbles, at most {most} at once`)
check(talks > 60 and talks < 200, `pace: {talks} bubbles in 10 min`)
check(most <= 3 and most >= 2, `at most three bubbles, got {most}`)
check(said(Chatter.Owner) and not said(Chatter.Visitor), "own influencers greet the boss")
local gui
for _ = 1, 100 do
	go(1)
	for _, g in workspace.ChatterFX:GetChildren() do if g.Enabled then gui = g end end
	if gui then break end
end
local bottom = (gui.SizeOffset.Y - 0.5) * gui.Size.Y.Offset
check(math.abs(bottom - 57) < 0.01, `the bubble stands on the name plate, bottom at {bottom}`)

root.Position = Vector3.new(300, 3, 10)
go(200)
check(said(Chatter.Visitor) and not said(Chatter.Owner), "in a foreign base they talk to a visitor")
me:SetAttribute("CrewId", 2)
go(200)
check(not said(Chatter.Visitor), "a crew mate is no visitor")
me:SetAttribute("CrewId", nil)

root.Position = Vector3.new(0, 3, 10)
me:SetAttribute("FxQuality", "Low")
go(20)
go(300)
print(`Low, 5 min: {talks} bubbles, at most {most} at once`)
check(most == 1 and talks > 10, "Low: one bubble at a time")
for name, set in {
	["Effects Off"] = function(on) me:SetAttribute("FxQuality", if on then "Off" else "Full") end,
	["scene"] = function(on) camera.CameraType = if on then roblox.Enum.CameraType.Scriptable else roblox.Enum.CameraType.Custom end,
	["no character"] = function(on) me.Character = if on then nil else char end,
} do
	set(true)
	go(1)
	go(30)
	check(talks == 0 and open() == 0, name .. ": silence")
	set(false)
	go(30)
	check(talks > 0, name .. ": they talk again afterwards")
end
for _ = 1, 100 do
	if open() > 0 then break end
	go(1)
end
for _, m in mine.Influencers:GetChildren() do m.Parent = nil end
go(1)
go(10)
check(open() == 0 and talks == 0, "stolen or sold: the bubble goes with them")

if failed > 0 then
	print(failed .. " checks failed")
	process.exit(1)
end
print("influencer chatter: all checks passed")
