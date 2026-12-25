-- VipResortService: silly buttons on the attractions of Billionaire Bay (models: IslandDecor/VipSpots). Free fun, no
-- rewards. Parts tagged "ResortToy" carry the kind in the attribute Toy; here they get their button, sound and speech
-- bubble. Pictures (money rain, spinning rotor, flashes) are drawn by client/VipResort.client: every press bumps the
-- attribute Fired of the part and puts the player's UserId in By.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Horns = require(ReplicatedStorage.Shared.Horns)

local VipResortService = {}

local TAN_SECONDS = 60
local rng = Random.new()

type Toy = { Object: string, Action: string, Rest: number, Run: (part: BasePart, player: Player, char: Model) -> () }

local function pick(list: { any }): any
	return list[rng:NextInteger(1, #list)]
end

-- speech bubble over a part or a head
local function say(where: BasePart, text: string, up: number, seconds: number?)
	local old = where:FindFirstChild("ResortBubble")
	if old then
		old:Destroy()
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = "ResortBubble"
	bb.Size = UDim2.fromScale(13, 3)
	bb.StudsOffsetWorldSpace = Vector3.new(0, up, 0)
	bb.MaxDistance = 110
	bb.LightInfluence = 0
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundColor3 = Color3.new(1, 1, 1)
	l.TextColor3 = Color3.fromRGB(40, 36, 60)
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.Text = text
	l.Parent = bb
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.3, 0)
	corner.Parent = l
	bb.Parent = where
	task.delay(seconds or 3.5, function()
		bb:Destroy()
	end)
end

local function headOf(char: Model): BasePart?
	local head = char:FindFirstChild("Head")
	return if head and head:IsA("BasePart") then head else nil
end

local function tan(part: BasePart, _: Player, char: Model)
	say(part, "TOASTING...", 7, 1.4)
	for i = 1, 3 do
		Sounds.PlayAt("Tick", part, { Pitch = 0.9 + i * 0.2 })
		task.wait(0.45)
	end
	Sounds.PlayAt("Announce", part, { Pitch = 1.6 })
	if not char.Parent then
		return
	end
	say(part, pick({ "DING! Perfectly golden.", "DING! Crispy.", "DING! Butter is extra." }), 7)
	local old = char:FindFirstChild("GoldenTan")
	if old then
		old:Destroy()
	end
	local gold = Instance.new("Highlight")
	gold.Name = "GoldenTan"
	gold.FillColor = Color3.fromRGB(255, 196, 55)
	gold.FillTransparency = 0.35
	gold.OutlineColor = Color3.fromRGB(255, 240, 180)
	gold.DepthMode = Enum.HighlightDepthMode.Occluded
	gold.Parent = char
	task.delay(TAN_SECONDS, function()
		gold:Destroy()
	end)
end

local function putt(part: BasePart, _: Player, char: Model)
	local course = part.Parent
	local ball = course and course:FindFirstChild("GolfBall")
	local way = ball and ball:GetAttribute("Hole")
	if not ball or not ball:IsA("BasePart") or typeof(way) ~= "Vector3" then
		return
	end
	local home = ball.CFrame
	Sounds.PlayAt("BattleHit", ball, { Pitch = 1.8 })
	-- in one of four the ball goes in; otherwise it stops short, runs past or bounces off the cat's chin
	local hit = rng:NextNumber() < 0.25
	local reach = if hit then 1 else pick({ 0.38, 0.86, 1.12 })
	local side = if hit or reach < 0.5 then Vector3.zero else way.Unit:Cross(Vector3.yAxis) * pick({ -2.4, 2.4 })
	local roll = TweenService:Create(ball, TweenInfo.new(1.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = home + way * reach + side })
	roll:Play()
	roll.Completed:Wait()
	local head = headOf(char)
	if hit then
		Sounds.PlayAt("WinEpic", ball)
		ball:SetAttribute("Won", (ball:GetAttribute("Won") or 0) + 1)
		if head then
			say(head, "HOLE IN ONE!", 4)
		end
		ball.CFrame -= Vector3.new(0, 1.4, 0)
	else
		Sounds.PlayAt("Robbed", ball)
		if head then
			say(head, pick({ "The wind did it.", "The cat moved!", "I was just warming up.", "That was a practice shot." }), 4)
		end
	end
	task.wait(1.4)
	ball.CFrame = home
end

local TOYS: { [string]: Toy } = {
	Gong = {
		Object = "Golden gong", Action = "BONG", Rest = 4,
		Run = function(part)
			Sounds.PlayAt("ToyGong", part)
		end,
	},
	Cash = {
		Object = "Cash shower", Action = "Turn on", Rest = 6,
		Run = function(part, _, char)
			Sounds.PlayAt("HornRich", part)
			local head = headOf(char)
			if head then
				say(head, pick({ "Fresh and rich!", "I smell like money!", "Don't forget behind the ears!" }), 4)
			end
		end,
	},
	Tan = { Object = "Golden tan toaster", Action = "Toast me", Rest = 3, Run = tan },
	Pet = {
		Object = "Lord Meowsworth's statue", Action = "Pet", Rest = 3,
		Run = function(part)
			Sounds.PlayAt("CatPurr", part, { MaxDistance = 90 })
			say(part, pick({ "Purrr. You may continue.", "A little to the left, human.", "That will be one tuna.", "Purrr. Was that a bill?" }), 17)
		end,
	},
	Sushi = {
		Object = "Sushi for cats", Action = "Eat", Rest = 3,
		Run = function(part, _, char)
			Sounds.PlayAt("Notify", part, { Pitch = 0.8 })
			task.wait(0.8)
			local head = headOf(char)
			if head then
				Sounds.PlayAt("MudrickBurp", head, { Pitch = 1.5, MaxDistance = 70 })
				say(head, pick({ "BUUURP!", "It was looking at me...", "Was that a gold bar?!", "Meow?" }), 4)
			end
		end,
	},
	Honk = {
		Object = "Supercar", Action = "Honk", Rest = 2,
		Run = function(part)
			Sounds.PlayAt(pick(Horns.List).Sound, part)
		end,
	},
	Putt = { Object = "Mini golf", Action = "Putt", Rest = 1, Run = putt },
	Beat = {
		Object = "DJ Purrfect", Action = "Drop the beat", Rest = 9,
		Run = function(part)
			Sounds.PlayAt("BeatDrop", part)
			say(part, pick({ "MEOW MEOW MEOW!", "PAWS IN THE AIR!", "THIS ONE'S CALLED TUNA!" }), 8)
		end,
	},
	Heli = {
		Object = "Private helicopter", Action = "Start engine", Rest = 10,
		Run = function(part)
			Sounds.PlayAt("Engine", part, { Duration = 6, Pitch = 1.3 })
			say(part, pick({ "I have no idea how to fly this.", "What does this button do?", "I only took the job for the hat." }), 8, 5)
		end,
	},
}

local function setup(part: BasePart)
	local toy = TOYS[part:GetAttribute("Toy") or ""]
	if not toy or part:FindFirstChildOfClass("ProximityPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = toy.Object
	prompt.ActionText = toy.Action
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 11
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	prompt.Triggered:Connect(function(player: Player)
		local char = player.Character
		if not prompt.Enabled or not char then
			return
		end
		prompt.Enabled = false
		part:SetAttribute("By", player.UserId)
		part:SetAttribute("Fired", (part:GetAttribute("Fired") or 0) + 1)
		local ok, err = pcall(toy.Run, part, player, char)
		if not ok then
			warn("[VipResortService] " .. tostring(err))
		end
		task.wait(toy.Rest)
		prompt.Enabled = true
	end)
end

function VipResortService:Start()
	for _, part in CollectionService:GetTagged("ResortToy") do
		setup(part)
	end
	CollectionService:GetInstanceAddedSignal("ResortToy"):Connect(setup)
end

return VipResortService
