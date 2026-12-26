-- WallOfShame.client: what the Wall of Shame (Shared/ShamePlan, ShameService) does when somebody stands in front of the
-- own picture, draws on one or makes an excuse. Decoration only: nobody is moved, no part collides.
-- Every client that is near draws it. A gag = a function in GAGS, everything it makes goes into run.Folder.
-- Also writes the prompts: the own picture and the complaint box say something else to every player.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Plan = require(Shared:WaitForChild("ShamePlan"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local UI = script.Parent:WaitForChild("UI")
local Feel = require(UI:WaitForChild("WeaponFeel"))
local SpeechBubble = require(UI:WaitForChild("SpeechBubble"))

local me = Players.LocalPlayer
local CF = Plan.CFrame()
local VIEW = 140 -- studs
local BUBBLE_SECONDS = 3.5
local BALL, BLOCK, TUBE = Enum.PartType.Ball, Enum.PartType.Block, Enum.PartType.Cylinder
local RED, WHITE, YELLOW, GREEN = Color3.fromRGB(225, 40, 45), Color3.new(1, 1, 1), Color3.fromRGB(255, 220, 90), Color3.fromRGB(70, 160, 60)

type Run = { Folder: Folder, Rng: Random, Slot: number, Root: BasePart, Feet: Vector3, Picture: BasePart, Low: boolean }

local folder = Instance.new("Folder")
folder.Name = "WallOfShameFx"
folder.Parent = Workspace

----------------------------------------------------------------------
-- Tools
----------------------------------------------------------------------
local function during(seconds: number, fn: (number) -> ())
	local t = 0
	while t < seconds do
		t = math.min(t + RunService.Heartbeat:Wait(), seconds)
		fn(t)
	end
end

local function part(run: Run, shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, neon: boolean?): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
	p.CastShadow = false
	p.Parent = run.Folder
	return p
end

local function at(rel: Vector3): Vector3
	return (CF * CFrame.new(rel)).Position
end

-- one bubble per speaker, "wall" = the pictures
local bubbles: { [any]: { View: SpeechBubble.Bubble, Turn: number } } = {}
local function say(who: any, text: string, anchor: BasePart, up: number)
	local b = bubbles[who]
	if not b then
		b = { View = SpeechBubble.new(folder), Turn = 0 }
		bubbles[who] = b
	end
	b.Turn += 1
	local turn = b.Turn
	SpeechBubble.Show(b.View, text, anchor, Vector3.new(0, up, 0), 0)
	task.delay(BUBBLE_SECONDS, function()
		if b.Turn == turn then
			SpeechBubble.Hide(b.View)
		end
	end)
end
Players.PlayerRemoving:Connect(function(player)
	local b = bubbles[player]
	if b then
		bubbles[player] = nil
		b.View.Gui:Destroy()
	end
end)

----------------------------------------------------------------------
-- Gags
----------------------------------------------------------------------
local GAGS: { [string]: (Run) -> () } = {}

-- the whole wall laughs
function GAGS.laugh(run: Run)
	local words = { "HA!", "HAHA!", "HEE HEE!", "BWAHAHA!", "PFFFT!" }
	for i = 1, if run.Low then 5 else 10 do
		local from = Plan.Slot(run.Rng:NextInteger(1, Plan.Slots))
		local pos = at(from + Vector3.new(run.Rng:NextNumber(-1.5, 1.5), run.Rng:NextNumber(0, 4), -1))
		Feel.Word(pos, words[run.Rng:NextInteger(1, #words)], if i % 2 == 0 then YELLOW else WHITE, 1.5)
		if i % 4 == 1 then
			Sounds.PlayAt("GhostLaugh", pos, { Volume = 0.6 })
		end
		task.wait(0.28)
	end
end

-- a cone of light on the star, a fanfare, and then the other sound
function GAGS.spotlight(run: Run)
	local lamp = at(Vector3.new(Plan.Slot(run.Slot).X, 15.5, -1))
	local beam = part(run, TUBE, Vector3.new(1, 3, 3), CFrame.new(lamp), YELLOW, true)
	beam.Transparency = 0.72
	local spot = part(run, TUBE, Vector3.new(0.12, 7, 7), CFrame.new(run.Feet), YELLOW, true)
	spot.Transparency = 0.45
	Sounds.PlayAt("HornFanfare", run.Picture)
	local said = false
	during(4.2, function(t)
		local sweep = math.max(0, 1 - t / 0.9) * 9 -- it has to find them first
		local target = run.Root.Position + Vector3.new(math.sin(t * 7) * sweep, -2.8, math.cos(t * 5) * sweep)
		local d = target - lamp
		beam.Size = Vector3.new(d.Magnitude, 3.2, 3.2)
		beam.CFrame = CFrame.lookAt(lamp + d / 2, target) * CFrame.Angles(0, math.pi / 2, 0)
		spot.CFrame = CFrame.new(target) * CFrame.Angles(0, 0, math.pi / 2)
		if t > 2.4 and not said then
			said = true
			Sounds.PlayAt("HornOof", run.Picture)
			Feel.Word(run.Root.Position + Vector3.new(0, 4, 0), "...", WHITE, 1.6)
		end
	end)
end

function GAGS.paparazzi(run: Run)
	for i = 1, if run.Low then 3 else 6 do
		local pos = run.Root.Position + CF:VectorToWorldSpace(Vector3.new(run.Rng:NextNumber(-7, 7), run.Rng:NextNumber(0, 5), run.Rng:NextNumber(1, 4)))
		local flash = part(run, BALL, Vector3.one, CFrame.new(pos), WHITE, true)
		local light = Instance.new("PointLight")
		light.Range = 14
		light.Brightness = 2
		light.Parent = flash
		Sounds.PlayAt("Camera", pos, { Volume = 0.5 })
		if i % 3 == 1 then
			Feel.Word(pos, "CLICK!", WHITE, 1.4)
		end
		during(0.3, function(t)
			flash.Size = Vector3.one * (0.6 + math.sin(t / 0.3 * math.pi) * 1.6)
			flash.Transparency = t / 0.3
			light.Brightness = 2 * (1 - t / 0.3)
		end)
		flash:Destroy()
		task.wait(0.2)
	end
end

-- reviews from behind the wall. They land around the feet, never on the player
function GAGS.tomato(run: Run)
	local flying: { { From: Vector3, To: Vector3, At: number, Ball: Part, Stem: Part, Down: boolean } } = {}
	for i = 1, if run.Low then 3 else 7 do
		local turn = i * 2.4
		local r = 2 + i % 3
		local from = at(Vector3.new(run.Rng:NextNumber(-10, 10), 16, 3))
		table.insert(flying, {
			From = from, To = run.Feet + Vector3.new(math.cos(turn) * r, 0.1, math.sin(turn) * r), At = i * 0.25, Down = false,
			Ball = part(run, BALL, Vector3.one * 1.1, CFrame.new(from), RED), Stem = part(run, BLOCK, Vector3.new(0.6, 0.15, 0.6), CFrame.new(from), GREEN),
		})
	end
	during(4.6, function(t)
		for _, f in flying do
			local k = math.clamp((t - f.At) / 0.7, 0, 1)
			if k < 1 then
				local p = f.From:Lerp(f.To, k) + Vector3.new(0, math.sin(k * math.pi) * 5, 0)
				f.Ball.CFrame = CFrame.new(p) * CFrame.Angles(t * 9, t * 5, 0)
				f.Stem.CFrame = f.Ball.CFrame * CFrame.new(0, 0.55, 0)
			elseif not f.Down then
				f.Down = true
				f.Stem.Transparency = 1
				f.Ball.Shape = TUBE
				f.Ball.Size = Vector3.new(0.14, 2.2, 2.2)
				f.Ball.CFrame = CFrame.new(f.To) * CFrame.Angles(0, 0, math.pi / 2)
				Sounds.PlayAt("PieSplat", f.To, { Volume = 0.6 })
			elseif t > 3.8 then
				f.Ball.Transparency = (t - 3.8) / 0.8
			end
		end
	end)
end

-- the picture slips off one nail, swings, and somebody pulls it up again
function GAGS.crooked(run: Run)
	local model = run.Picture.Parent :: Model
	local home = CF * CFrame.new(Plan.Slot(run.Slot))
	local nail = CFrame.new(Plan.Picture.X / 2 - 0.3, Plan.Picture.Y / 2 - 0.3, 0)
	local function tilt(angle: number)
		if model.Parent then
			model:PivotTo(home * nail * CFrame.Angles(0, 0, angle) * nail:Inverse())
		end
	end
	Sounds.PlayAt("NpcBonk", run.Picture)
	during(3.4, function(t)
		tilt(math.rad(24) * (1 - math.exp(-t * 2.2) * math.cos(t * 7)))
	end)
	Sounds.PlayAt("MountSqueak", run.Picture)
	during(0.5, function(t)
		tilt(math.rad(24) * (1 - t / 0.5))
	end)
	tilt(0)
end

----------------------------------------------------------------------
local swinging: { [number]: boolean } = {}

local function onFx(kind: string, i: number, userId: number, text: string)
	local cam = Workspace.CurrentCamera
	if not cam or (cam.CFrame.Position - CF.Position).Magnitude > VIEW then
		return
	end
	local model = CollectionService:GetTagged(Plan.Tag)[1]
	local slot = model and model:FindFirstChild("Slot" .. i)
	local picture = slot and slot:FindFirstChild("Picture") :: BasePart?
	local player = Players:GetPlayerByUserId(userId)
	local char = player and player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not model or not picture then
		return
	end
	if kind == "doodle" then
		Sounds.PlayAt("ButtonSqueak", picture, { Volume = 0.5 })
		Feel.Word(picture.Position + CF.LookVector + Vector3.new(0, 2, 0), "SCRIBBLE!", WHITE, 1.3)
		return
	end
	if not player or not root then
		return
	end
	if kind == "excuse" then
		say(player, text, (char :: Model):FindFirstChild("Head") :: BasePart? or root, 2)
		return
	end
	local gag = GAGS[kind]
	if not gag or kind == "crooked" and swinging[i] then
		return
	end
	say("wall", text, picture, Plan.Picture.Y / 2)
	local quality = me:GetAttribute("FxQuality") or "Full"
	if quality == "Off" then
		Sounds.PlayAt("GhostLaugh", picture, { Volume = 0.6 })
		return
	end
	local box = Instance.new("Folder")
	box.Name = kind
	box.Parent = folder
	swinging[i] = kind == "crooked" or swinging[i]
	local ok, err = pcall(gag, {
		Folder = box, Rng = Random.new(), Slot = i, Root = root, Picture = picture, Low = quality == "Low",
		Feet = Vector3.new(root.Position.X, Plan.Y + 0.15, root.Position.Z),
	} :: any)
	if kind == "crooked" then
		swinging[i] = nil :: any
	end
	box:Destroy()
	if not ok then
		warn("[WallOfShame] " .. kind .. ": " .. tostring(err))
	end
end
Remotes.Event("ShameFx").OnClientEvent:Connect(onFx)

----------------------------------------------------------------------
-- Prompts
----------------------------------------------------------------------
-- fn now and after every change; the prompt comes from the server and may be later than the model
local function label(parent: Instance?, name: string, source: Instance, attribute: string, fn: (ProximityPrompt) -> ())
	local prompt = parent and parent:WaitForChild(name, 60)
	if prompt and prompt:IsA("ProximityPrompt") then
		source:GetAttributeChangedSignal(attribute):Connect(function()
			fn(prompt)
		end)
		fn(prompt)
	end
end

local function onWall(model: Instance)
	for i = 1, Plan.Slots do
		local slot = model:WaitForChild("Slot" .. i, 60)
		if slot then
			task.spawn(label, slot:WaitForChild("Picture", 60), "ShamePrompt", slot, "UserId", function(prompt)
				local mine = slot:GetAttribute("UserId") == me.UserId
				prompt.ActionText = if mine then "Make an excuse" else "Draw on it"
				prompt.ObjectText = if mine then "That's you!" else "Wall of Shame"
			end)
		end
	end
	task.spawn(label, model:WaitForChild("Box", 60), "ShameBox", me, "ShameHidden", function(prompt)
		prompt.ActionText = if me:GetAttribute("ShameHidden") then "Put me back" else "Hide me"
	end)
end
CollectionService:GetInstanceAddedSignal(Plan.Tag):Connect(onWall)
for _, model in CollectionService:GetTagged(Plan.Tag) do
	task.spawn(onWall, model)
end
