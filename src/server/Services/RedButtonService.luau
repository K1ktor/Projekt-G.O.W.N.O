-- RedButtonService: the DO NOT PRESS button on the hub (Shared/RedButtonPlan, model IslandDecor/RedButton).
-- Decides who may press, which gag comes, who stands close enough to be thrown around, and what the sign says.
-- The gags themselves are drawn by every client that is near (client/RedButton.client), which also moves its own character.
--   * No rewards, nothing is taken. data.Stats.RedButton = own presses, only for the Stats page.
--   * Not moved: people who are busy (PrankService.IsFree), hide as a prop, turned pranks off or were moved a moment ago.
--     The last two don't count for the one who pressed.
-- API: Force(player) -> gag id (dev console: next gag of the list, at once)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Registry = require(script.Parent.Parent.Registry)
local Plan = require(ReplicatedStorage.Shared.RedButtonPlan)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local RedButtonService = {}

local NAG_SECONDS = 3
local rng = Random.new()
local screen: TextLabel
local counter: TextLabel
local prompt: ProximityPrompt
local button: BasePart

local bag: { Plan.Gag } = {}
local count, run, devIndex = 0, 0, 0
local lastGag: string? = nil
local lastPresser, streak = nil :: Player?, 0
local quietAt = math.huge
local busy = false
local movedAt: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any
local naggedAt: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any

local function roll(n: number): number
	return rng:NextInteger(1, n)
end

local function rootOf(player: Player): BasePart?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- user ids of everybody this gag may throw around
local function crowd(presser: Player): { number }
	local ids = {}
	local pranks = Registry.PrankService
	local now = os.clock()
	for _, p in if pranks then Players:GetPlayers() else {} do
		local root = rootOf(p)
		if not root or not Plan.Near(root.Position) or not pranks.IsFree(p) or (p.Character :: Model):GetAttribute("Disguise") then
			continue
		end
		if p ~= presser then
			if pranks.OptedOut(p) or now - (movedAt[p] or -math.huge) < Plan.BystanderRest then
				continue
			end
			movedAt[p] = now
		end
		local mounts = Registry.MountService
		if mounts then
			mounts.Dismount(p) -- nobody flies off together with a chicken
		end
		table.insert(ids, p.UserId)
	end
	return ids
end

local function start(player: Player, gag: Plan.Gag)
	run += 1
	local mine = run
	busy = true
	prompt.Enabled = false
	count += 1
	lastGag = gag.Id
	streak = if lastPresser == player then streak + 1 else 1
	lastPresser = player
	quietAt = math.huge
	counter.Text = "TIMES PRESSED: " .. count
	local data = Registry.DataService.Get(player)
	if data and type(data.Stats) == "table" then
		data.Stats.RedButton = (tonumber(data.Stats.RedButton) or 0) + 1
	end
	Sounds.PlayAt("ButtonPress", button)
	Remotes.Event("RedButtonFx"):FireAllClients(gag.Id, rng:NextInteger(1, 2 ^ 30), if gag.Moves then crowd(player) else {}, player.UserId)

	local name = player.DisplayName
	task.spawn(function()
		local t = 0
		for _, line in gag.Lines do
			if line[1] > t then
				task.wait(line[1] - t)
				t = line[1]
			end
			if run ~= mine then
				return
			end
			screen.Text = line[2]
		end
		task.wait(gag.Time - t)
		if run ~= mine then
			return
		end
		screen.Text = Plan.Verdict(count, streak, name, screen.Text, roll)
		task.wait(Plan.Rest)
		if run == mine then
			busy = false
			prompt.Enabled = true
			quietAt = os.clock() + Plan.QuietAfter
		end
	end)
end

local function press(player: Player)
	local root = rootOf(player)
	if busy or not root or (root.Position - button.Position).Magnitude > Plan.PressReach + 5 then
		return
	end
	local pranks = Registry.PrankService
	if not pranks or not pranks.IsFree(player) then
		local now = os.clock()
		if now - (naggedAt[player] or -math.huge) >= NAG_SECONDS then
			naggedAt[player] = now
			Remotes.Event("Notify"):FireClient(player, "🔴 Finish what you're doing first!", Color3.fromRGB(255, 170, 60), 3)
		end
		return
	end
	start(player, Plan.Next(bag, count + 1, lastGag, roll))
end

function RedButtonService.Force(player: Player): string?
	local root = rootOf(player)
	if not prompt or not root then
		return nil
	end
	if not Plan.Near(root.Position) and Registry.PrankService.IsFree(player) then
		local at = Plan.CFrame() * CFrame.new(Plan.Spot + Vector3.new(0, 4, 0)) * CFrame.Angles(0, math.pi, 0)
		task.spawn(pcall, player.RequestStreamAroundAsync, player, at.Position, 5);
		(player.Character :: Model):PivotTo(at)
	end
	devIndex = devIndex % (#Plan.Gags + 1) + 1
	local gag = Plan.Gags[devIndex] or Plan.Finale
	start(player, gag)
	return gag.Id
end

function RedButtonService:Init() end

function RedButtonService:Start()
	local map = workspace:WaitForChild("Map", 30)
	local decor = map and map:WaitForChild("Decor", 10)
	local model = decor and decor:FindFirstChild("RedButtonMachine")
	if not model then
		warn("[RedButtonService] no machine on the hub")
		return
	end
	button = model:FindFirstChild("Button") :: BasePart
	screen = (model:FindFirstChild("Screen") :: Instance):FindFirstChildWhichIsA("TextLabel", true) :: TextLabel
	counter = (model:FindFirstChild("Counter") :: Instance):FindFirstChildWhichIsA("TextLabel", true) :: TextLabel

	prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RedButtonPrompt"
	prompt.ObjectText = "Do not press"
	prompt.ActionText = "Press it"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Plan.PressReach
	prompt.RequiresLineOfSight = false
	prompt.Parent = button
	prompt.Triggered:Connect(press)
	CollectionService:AddTag(model, Plan.Tag)
	Players.PlayerRemoving:Connect(function(player)
		if lastPresser == player then
			lastPresser = nil
		end
	end)

	while true do
		task.wait(1)
		if not busy and os.clock() >= quietAt then
			quietAt = os.clock() + Plan.QuietEvery
			screen.Text = Plan.Pick(Plan.Quiet, screen.Text, roll)
		end
	end
end

return RedButtonService
