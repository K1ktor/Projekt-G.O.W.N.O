-- ColorCrunch: what players see and hear of the Color Crunch game on Candy Land (server: ColorCrunchService).
-- * card with the called colour (swatch AND name, for colour-blind players), the time left and "you are safe"
-- * HUD chip: step on the floor to play, or the real countdown; tap = beam to the stage
-- * wrong tiles drop away as falling copies; the real ones are switched off by the server
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("ColorCrunchPlan"))
local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)
local MiniGameHud = require(script.Parent.MiniGameHud)

local ColorCrunch = {}

local C = Config.ColorCrunch
local player = Players.LocalPlayer
local PINK = Color3.fromRGB(255, 130, 200)
local GREEN = Color3.fromRGB(90, 230, 110)
local ORANGE = Color3.fromRGB(255, 170, 50)
local WHITE = Color3.new(1, 1, 1)
local NEAR = 260 -- studs from the stage: closer you hear it and see the tiles fall

local ctx: any
local state: Configuration
local chip: any
local card: any
local waypoint: any
local beamChoice: boolean? = nil -- set by tapping the chip; nil = on during the countdown if you may play
local lastPhase = "Idle"
local lastTick = 0

local function center(): Vector3
	return state:GetAttribute("Center") or Vector3.zero
end

local function near(): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - center()).Magnitude < NEAR
end

local function locked(): boolean
	return not Config.PlayerFameUnlocked(player, tonumber(state:GetAttribute("MinLevel")) or 0)
end

-- s until stepping on the floor starts a game
local function rest(): number
	return (tonumber(state:GetAttribute("ReadyAt")) or 0) - Theme.Now()
end

local function colorOf(i: number): number
	return tonumber(string.sub(tostring(state:GetAttribute("Grid") or ""), i, i)) or 1
end

-- my feet from the middle of the floor; nil = not up there
local function myPlace(): Vector3?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil
	end
	local d = root.Position - center()
	if math.abs(d.X) > Plan.Half or math.abs(d.Z) > Plan.Half or d.Y < -1 or d.Y > 25 then
		return nil
	end
	return d
end

local function standingSafe(safe: number): boolean
	local at = myPlace()
	for _, i in if at then Plan.TilesAt(at, 0) else {} do
		if colorOf(i) == safe then
			return true
		end
	end
	return false
end

local function dropTiles(safe: number)
	if not near() then
		return
	end
	Theme.PlaySound("CrunchDrop", 0.7)
	if ctx.Juice and ctx.Juice.GetQuality() == 0 then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "CrunchFalling"
	for i = 1, Plan.Count do
		local color = colorOf(i)
		if color ~= safe then
			local p = Instance.new("Part")
			p.Size = Vector3.new(Plan.Tile - 0.4, 1.4, Plan.Tile - 0.4)
			p.Color = C.Palette[color].Color
			p.Material = Enum.Material.SmoothPlastic
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			p.CFrame = CFrame.new(center() + Plan.TilePos(i) - Vector3.new(0, 0.8, 0))
			p.Parent = folder
			local spin = CFrame.Angles(math.rad(math.random(-50, 50)), 0, math.rad(math.random(-50, 50)))
			Theme.Tween(p, 0.7, { CFrame = p.CFrame * CFrame.new(0, -Plan.Deck - 1, 0) * spin, Transparency = 0.6 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		end
	end
	folder.Parent = workspace
	Debris:AddItem(folder, 0.75)
end

local function onPhase(phase: string)
	if phase == "Warn" then
		beamChoice = nil
	elseif phase == "Fall" then
		dropTiles(tonumber(state:GetAttribute("Safe")) or 0)
	elseif near() and phase == "Mix" then
		Theme.PlaySound("WheelTick", 0.6)
	elseif near() and phase == "Show" then
		Theme.PlaySound("Notify", 0.6, 1.2)
	end
end

local function showCard(phase: string, left: number)
	local playing = player:GetAttribute("InColorCrunch") == true
	local round = tonumber(state:GetAttribute("Round")) or 0
	if phase == "Warn" and myPlace() and not locked() then
		card.Show({ Title = "🍬 COLOR CRUNCH", Text = "Stay here! Starts in " .. Theme.Time(math.ceil(left)), Color = PINK, Left = left / math.max(1, tonumber(state:GetAttribute("Length")) or 1) })
	elseif phase == "Idle" and myPlace() and rest() > 0 then
		card.Show({ Title = "🍬 NEXT GAME " .. Theme.Time(math.ceil(rest())), Text = "The floor is resting, stay here to play", Color = WHITE })
	elseif not playing or phase == "Idle" or phase == "Warn" then
		card.Hide()
	elseif phase == "Mix" then
		card.Show({ Title = ("ROUND %d/%d"):format(round, #C.Rounds), Text = "Get ready...", Color = WHITE })
	else
		local safe = tonumber(state:GetAttribute("Safe")) or 0
		local color = C.Palette[safe]
		if not color then
			return
		end
		local ok = standingSafe(safe)
		if phase == "Fall" then
			card.Show({ Title = color.Name, Text = "Stay on it!", Color = GREEN, Swatch = color.Color })
		else
			card.Show({
				Title = color.Name,
				Text = if ok then "✅ You are safe, stay here!" else "🏃 Run to this colour!",
				Color = if ok then GREEN else ORANGE,
				Left = left / C.Rounds[math.max(1, round)].Show,
				Swatch = color.Color,
			})
			-- the last seconds tick
			local beat = math.ceil(left * 2)
			if left < 2 and beat ~= lastTick then
				lastTick = beat
				Theme.PlaySound("Tick", 0.5, if ok then 1 else 1.4)
			end
		end
	end
end

local function refresh()
	local phase = state:GetAttribute("Phase") or "Idle"
	if phase ~= lastPhase then
		lastPhase = phase
		onPhase(phase)
	end
	local left = math.max(0, (tonumber(state:GetAttribute("EndsAt")) or 0) - Theme.Now())
	local here = player:GetAttribute("Zone") == C.ZoneId
	showCard(phase, left)

	local text: string? = nil
	if phase == "Warn" then
		text = "🍬 Color Crunch in " .. Theme.Time(math.ceil(left))
		if locked() then
			text = (text :: string) .. (" 🔒 LVL %d"):format(tonumber(state:GetAttribute("MinLevel")) or 0)
		end
	elseif here and phase == "Idle" then
		text = if rest() > 0 then "🍬 Next Color Crunch in " .. Theme.Time(math.ceil(rest())) else "🍬 Color Crunch: step on the colour floor to play!"
	elseif here then
		text = ("🍬 Color Crunch: round %d, %d left"):format(tonumber(state:GetAttribute("Round")) or 0, tonumber(state:GetAttribute("Alive")) or 0)
	end
	chip.Set(text)

	local beam = beamChoice
	if beam == nil then
		beam = phase == "Warn" and here and not locked()
	end
	waypoint:SetTarget(if beam and text and not myPlace() then center() else nil, "🍬 COLOR CRUNCH")
end

function ColorCrunch.Init(c: any)
	ctx = c
	if not C.Enabled then
		return
	end
	waypoint = Waypoint.new(PINK)
	card = MiniGameHud.Card(ctx, "ColorCrunchCard")
	chip = MiniGameHud.Chip(ctx, "ColorCrunchChip", PINK, 8, function()
		if beamChoice == nil then
			beamChoice = not (lastPhase == "Warn" and player:GetAttribute("Zone") == C.ZoneId and not locked())
		else
			beamChoice = not beamChoice
		end
	end)
	task.spawn(function()
		state = ReplicatedStorage:WaitForChild("ColorCrunchState") :: Configuration
		state:GetAttributeChangedSignal("Phase"):Connect(refresh)
		while true do
			refresh()
			task.wait(0.1)
		end
	end)
end

return ColorCrunch
