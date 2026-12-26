-- ShameService: the Wall of Shame on the hub (Shared/ShamePlan, model IslandDecor/WallOfShame).
-- Portraits of players on this server who hold a silly negative record of this visit.
--   * Records: growth of counters in the save since the player joined (Plan.Kinds.Stat), and what other services report with
--     Note(player, note, value?, text?): "RunOver", "Pie", "Kick", "Fart", "SlowRace". Nothing is saved, no rewards.
--   * Prompt on a picture (key E): somebody else's = one more doodle, the own one = an excuse (it also wipes the doodles).
--   * Standing in front of the own picture = a gag, drawn by everybody who is near (client/WallOfShame.client).
--   * Complaint box = off the wall / back on it, saved as data.Settings.NoShame. Nobody who turned pranks off hangs here
--     unless they ask for it. Players in the tutorial are left out.
-- Player attribute ShameHidden (for the text of the box), slot attribute UserId (0 = empty).
-- API: Note(player, note, value?, text?), Force(player) -> gag id (dev console)
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Plan = require(ReplicatedStorage.Shared.ShamePlan)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local ShameService = {}

local TICK = 0.5
local ORANGE = Color3.fromRGB(255, 170, 60)

type State = {
	Base: { [string]: number }, -- counters when the player joined
	Notes: { [string]: number },
	Texts: { [string]: string },
	Jokes: { [string]: number }, -- the joke stays the same as long as the record is theirs
	Told: { [string]: boolean },
	ToldAt: number,
	VisitAt: number,
	Inside: boolean, -- still in front of the own picture: no second gag
	ActAt: number,
}
type Slot = { Model: Model, Page: any, Photo: any, Prompt: ProximityPrompt, Drawn: { [string]: boolean }, DrawnAt: number, ExcuseAt: number, Vacant: number }

local rng = Random.new()
local states: { [Player]: State } = {}
local slots: { Slot } = {}
local shown: { [number]: Plan.Pick } = {}
local bag: { any } = {}
local lastExcuse = ""
local devPlayer: Player? = nil
local devGag = 0

local function dataOf(player: Player): any
	return Registry.DataService.Get(player)
end

local function read(data: any, path: string): number
	local v = data
	for key in path:gmatch("[^%.]+") do
		v = if type(v) == "table" then v[key] else nil
	end
	return if type(v) == "number" and v == v and math.abs(v) < math.huge then v else 0
end

-- nil until the save is loaded
local function stateOf(player: Player): State?
	local st = states[player]
	if not st then
		local data = dataOf(player)
		if not data or not player.Parent then
			return nil
		end
		local base = {}
		for _, k in Plan.Kinds do
			if k.Stat then
				base[k.Stat] = read(data, k.Stat)
			end
		end
		st = { Base = base, Notes = {}, Texts = {}, Jokes = {}, Told = {}, ToldAt = -math.huge, VisitAt = -math.huge, Inside = false, ActAt = -math.huge }
		states[player] = st
	end
	return st
end

local function hidden(data: any): boolean
	local s = data.Settings
	if type(s) ~= "table" then
		return false
	elseif type(s.NoShame) == "boolean" then
		return s.NoShame
	end
	return s.NoPranks == true
end

local function valuesOf(player: Player): { [string]: number }?
	local data, st = dataOf(player), stateOf(player)
	if not data or not st then
		return nil
	end
	local off = hidden(data)
	player:SetAttribute("ShameHidden", off)
	local rewards = Registry.RewardService
	if player ~= devPlayer and (off or rewards and rewards.GetTutorialStep(player) ~= nil) then
		return nil
	end
	local out = {}
	for _, k in Plan.Kinds do
		if k.Stat then
			local now = read(data, k.Stat)
			if now < st.Base[k.Stat] then -- the counter was reset
				st.Base[k.Stat] = now
			end
			out[k.Id] = now - st.Base[k.Stat]
		else
			out[k.Id] = st.Notes[k.Note :: string] or 0
		end
	end
	return out
end

----------------------------------------------------------------------
-- Pictures
----------------------------------------------------------------------
local function wipe(slot: Slot)
	table.clear(slot.Drawn)
	for _, layer in slot.Photo.Doodles:GetChildren() do
		layer.Visible = false
	end
end

local function dropExcuse(slot: Slot)
	slot.Photo.Excuse.Visible = false
	slot.Photo.Stamp.Visible = false
end

local function setText(label: any, value: string)
	if label.Text ~= value then
		label.Text = value
	end
end

local function hang(i: number, pick: Plan.Pick?)
	local slot = slots[i]
	local was = shown[i]
	shown[i] = pick :: any
	local page, photo = slot.Page, slot.Photo
	local player = if pick then Players:GetPlayerByUserId(pick.UserId) else nil
	if not pick or not player then
		shown[i] = nil :: any
		if was or slot.Vacant == 0 then
			slot.Vacant = rng:NextInteger(1, #Plan.Vacant)
			local v = Plan.Vacant[(slot.Vacant + i) % #Plan.Vacant + 1]
			wipe(slot)
			dropExcuse(slot)
			slot.Model:SetAttribute("UserId", 0)
			slot.Prompt.Enabled = false
			photo.Face.Image = ""
			photo.Vacant.Visible = true
			page.Head.BackgroundColor3 = Color3.fromRGB(110, 110, 125)
			page.Head.Title.Text, page.Joke.Text = v[1], v[2]
			page.Nick.Text, page.Count.Text = "", ""
		end
		return
	end
	local kind = Plan.ById[pick.Kind]
	local st = stateOf(player) :: State
	if not was or was.UserId ~= pick.UserId then
		wipe(slot)
		dropExcuse(slot)
		slot.Model:SetAttribute("UserId", pick.UserId)
		slot.Prompt.Enabled = true
		photo.Face.Image = ("rbxthumb://type=AvatarHeadShot&id=%d&w=420&h=420"):format(pick.UserId)
		photo.Vacant.Visible = false
	end
	if not was or was.Kind ~= pick.Kind or was.UserId ~= pick.UserId then
		page.Head.BackgroundColor3 = kind.Color:Lerp(Color3.new(), 0.25)
		photo.BackgroundColor3 = kind.Color:Lerp(Color3.new(1, 1, 1), 0.35)
		page.Head.Title.Text = kind.Title
		st.Jokes[kind.Id] = st.Jokes[kind.Id] or rng:NextInteger(1, #kind.Jokes)
		page.Joke.Text = kind.Jokes[st.Jokes[kind.Id]]
	end
	setText(page.Nick, player.DisplayName)
	setText(page.Count, Plan.Count(kind, pick.Value, st.Texts[kind.Id]))

	local now = os.clock()
	if not st.Told[kind.Id] and now - st.ToldAt >= Plan.TellRest and player ~= devPlayer then
		st.Told[kind.Id] = true
		st.ToldAt = now
		Remotes.Event("Notify"):FireClient(player, ("🖼️ You made the Wall of Shame: %s! It's next to the hub spawn."):format(kind.Title), ORANGE, 5)
	end
end

local function refresh()
	local people = {}
	for _, p in Players:GetPlayers() do
		local values = valuesOf(p)
		if values then
			table.insert(people, { UserId = p.UserId, Values = values })
		end
	end
	local picks = Plan.Choose(people, shown, if devPlayer then Plan.Slots else Plan.PerPlayer)
	for i = 1, Plan.Slots do
		hang(i, picks[i])
	end
end

----------------------------------------------------------------------
-- What players do here
----------------------------------------------------------------------
local function rootOf(player: Player): BasePart?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function fx(kind: string, i: number, player: Player, text: string)
	Remotes.Event("ShameFx"):FireAllClients(kind, i, player.UserId, text)
end

local function near(player: Player, part: BasePart): boolean
	local root = rootOf(player)
	return root ~= nil and (root.Position - part.Position).Magnitude <= Plan.PromptReach + 5
end

local function use(player: Player, i: number)
	local slot, pick = slots[i], shown[i]
	local st = stateOf(player)
	local now = os.clock()
	if not pick or not st or not near(player, slot.Model.PrimaryPart :: BasePart) then
		return
	end
	if pick.UserId == player.UserId then
		if now - st.ActAt < Plan.ExcuseGap then
			return
		end
		st.ActAt = now
		local text = lastExcuse
		while text == lastExcuse do
			text = Plan.Excuses[rng:NextInteger(1, #Plan.Excuses)]
		end
		lastExcuse = text
		wipe(slot)
		slot.ExcuseAt = now
		slot.Photo.Excuse.Text = '"' .. text .. '"'
		slot.Photo.Excuse.Visible = true
		slot.Photo.Stamp.Visible = false
		fx("excuse", i, player, text)
		task.delay(1.4, function()
			if slot.ExcuseAt == now and shown[i] and slot.Photo.Excuse.Visible then
				slot.Photo.Stamp.Text = Plan.Stamps[rng:NextInteger(1, #Plan.Stamps)]
				slot.Photo.Stamp.Visible = true
				Sounds.PlayAt("Denied", slot.Model.PrimaryPart)
			end
		end)
		return
	end
	if now - st.ActAt < Plan.DoodleGap then
		return
	end
	st.ActAt = now
	local left = {}
	for _, id in Plan.Doodles do
		if not slot.Drawn[id] then
			table.insert(left, id)
		end
	end
	if #left == 0 then
		Remotes.Event("Notify"):FireClient(player, "🖍️ There is no room left. It's a masterpiece.", ORANGE, 3)
		return
	end
	local id = left[rng:NextInteger(1, #left)]
	slot.Drawn[id] = true
	slot.DrawnAt = now
	slot.Photo.Doodles[id].Visible = true
	fx("doodle", i, player, id)
end

local function complain(player: Player)
	local data, st = dataOf(player), stateOf(player)
	local now = os.clock()
	if not data or not st or type(data.Settings) ~= "table" or now - st.ActAt < 1 then
		return
	end
	st.ActAt = now
	local off = not hidden(data)
	data.Settings.NoShame = off
	Registry.DataService.QueuePush(player)
	Remotes.Event("Notify"):FireClient(player, if off
		then "🙈 Your complaint was accepted. You are off the Wall of Shame."
		else "🖼️ Welcome back to the Wall of Shame. We missed you.", ORANGE, 4)
	refresh()
end

local function nextGag(): any
	if #bag == 0 then
		bag = table.clone(Plan.Gags)
	end
	return table.remove(bag, rng:NextInteger(1, #bag))
end

local function startGag(i: number, player: Player, gag: any): string
	fx(gag.Id, i, player, gag.Lines[rng:NextInteger(1, #gag.Lines)])
	return gag.Id
end

local function visits()
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local st, root = states[player], rootOf(player)
		if not st or not root then
			continue
		end
		local i = Plan.SlotAt(root.Position)
		local hum = (player.Character :: Model):FindFirstChildOfClass("Humanoid")
		local mine = i ~= nil and shown[i] ~= nil and shown[i].UserId == player.UserId
		-- a gag would give a disguised player away
		if not i or not mine or not hum or hum.SeatPart or (player.Character :: Model):GetAttribute("Disguise") then
			st.Inside = false
			continue
		end
		if not st.Inside and now - st.VisitAt >= Plan.VisitRest then
			st.VisitAt = now
			startGag(i, player, nextGag())
		end
		st.Inside = true
	end
	for i, slot in slots do
		if next(slot.Drawn) and now - slot.DrawnAt >= Plan.DoodleSeconds then
			wipe(slot)
		end
		if slot.Photo.Excuse.Visible and now - slot.ExcuseAt >= Plan.ExcuseSeconds then
			dropExcuse(slot)
		end
	end
end

----------------------------------------------------------------------
-- API
----------------------------------------------------------------------
-- something embarrassing happened to player. value: Best kinds keep the highest one, the others add it (default 1)
function ShameService.Note(...: any)
	local args = { ... }
	if args[1] == ShameService then
		table.remove(args, 1)
	end
	local player: Player, note: string, value: number, text: string? = args[1], args[2], args[3] or 1, args[4]
	local st = stateOf(player)
	if not st then
		return
	end
	for _, k in Plan.Kinds do
		if k.Note == note then
			local old = st.Notes[note] or 0
			if not k.Best then
				st.Notes[note] = old + value
			elseif value > old then
				st.Notes[note] = value
				st.Texts[k.Id] = text :: string
			end
		end
	end
end

-- dev console: the whole wall is this player (until they leave), next gag at once
function ShameService.Force(player: Player): string?
	local st, root = stateOf(player), rootOf(player)
	if not st or not root or #slots == 0 then
		return nil
	end
	devPlayer = player
	for _, k in Plan.Kinds do
		if k.Stat then
			st.Base[k.Stat] = math.min(st.Base[k.Stat], read(dataOf(player), k.Stat) - k.Min * rng:NextInteger(1, 9))
		elseif not st.Notes[k.Note :: string] then
			st.Notes[k.Note :: string] = k.Min * rng:NextInteger(1, 9)
			st.Texts[k.Id] = "4:20.69"
		end
	end
	refresh()
	if not Plan.SlotAt(root.Position) then
		local at = Plan.CFrame() * CFrame.new(0, 4, -6.5) * CFrame.Angles(0, math.pi, 0)
		task.spawn(pcall, player.RequestStreamAroundAsync, player, at.Position, 5);
		(player.Character :: Model):PivotTo(at)
	end
	st.VisitAt = os.clock()
	devGag = devGag % #Plan.Gags + 1
	return startGag(Plan.SlotAt(root.Position) or 3, player, Plan.Gags[devGag])
end

function ShameService:Init()
	Registry.DataService.Loaded:Connect(function(player: Player)
		stateOf(player) -- the counters start here
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		states[player] = nil
		if devPlayer == player then
			devPlayer = nil
		end
		for i, pick in table.clone(shown) do
			if pick.UserId == player.UserId and slots[i] then
				hang(i, nil)
			end
		end
	end)
end

local function newPrompt(parent: BasePart, name: string, action: string, object: string): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.Name = name
	p.ActionText = action -- WallOfShame.client writes a better one for the own picture and for the box
	p.ObjectText = object
	p.KeyboardKeyCode = Enum.KeyCode.E
	p.HoldDuration = 0
	p.MaxActivationDistance = Plan.PromptReach
	p.RequiresLineOfSight = false
	p.Parent = parent
	return p
end

function ShameService:Start()
	local map = workspace:WaitForChild("Map", 30)
	local decor = map and map:WaitForChild("Decor", 10)
	local model = decor and decor:FindFirstChild("WallOfShame")
	if not model then
		warn("[ShameService] no wall on the hub")
		return
	end
	for i = 1, Plan.Slots do
		local m = model:FindFirstChild("Slot" .. i) :: any
		local picture = m.Picture
		local prompt = newPrompt(picture, "ShamePrompt", "Draw on it", "Wall of Shame")
		local slot = { Model = m, Page = picture.Face.Page, Photo = picture.Face.Page.Photo, Prompt = prompt, Drawn = {}, DrawnAt = 0, ExcuseAt = 0, Vacant = 0 }
		slots[i] = slot
		hang(i, nil)
		prompt.Triggered:Connect(function(player)
			use(player, i)
		end)
	end
	newPrompt(model:FindFirstChild("Box") :: BasePart, "ShameBox", "Hide me", "Complaints").Triggered:Connect(complain)
	CollectionService:AddTag(model, Plan.Tag)

	local nextRefresh = 0
	while true do
		local ok, err = pcall(function()
			if os.clock() >= nextRefresh then
				nextRefresh = os.clock() + Plan.Refresh
				refresh()
			end
			visits()
		end)
		if not ok then
			warn("[ShameService] " .. tostring(err))
		end
		task.wait(TICK)
	end
end

return ShameService
