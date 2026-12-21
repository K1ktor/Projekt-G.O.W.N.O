-- HomeButton: behaviour of the HUD's BASE button (key B). The server (HomeService) decides whether you
-- teleport or, when you carry loot or drive, get a path to follow instead.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)

local HomeButton = {}

local player = Players.LocalPlayer
local GUIDE_COLOR = Color3.fromRGB(56, 232, 255)
local ARRIVE_DIST = 30 -- studs from the plot's spawn

local ctx: any
local waypoint: any = nil
local guideTo: Vector3? = nil

-- the server sends the position: a far away plot may not be streamed in
local function setGuide(to: Vector3?)
	guideTo = to
	if to and not waypoint then
		waypoint = Waypoint.new(GUIDE_COLOR)
	end
	if waypoint then
		waypoint:SetTarget(to, "🏠 YOUR BASE")
	end
end

function HomeButton.Press()
	if guideTo then
		setGuide(nil)
	else
		ctx.Fire("GoHome")
	end
end

local function refresh(caption: TextLabel)
	local now = Theme.Now()
	local castEnds = tonumber(player:GetAttribute("HomeCastEnds"))
	local readyIn = (tonumber(player:GetAttribute("HomeReadyAt")) or 0) - now
	if guideTo then
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and (root.Position - guideTo).Magnitude < ARRIVE_DIST then
			setGuide(nil)
		end
	end
	if castEnds then
		caption.Text = string.format("STAND STILL %d", math.max(0, math.ceil(castEnds - now)))
		caption.TextColor3 = Theme.Colors.Yellow
	elseif guideTo then
		caption.Text = "HIDE PATH"
		caption.TextColor3 = GUIDE_COLOR
	elseif readyIn > 0 then
		caption.Text = "READY " .. Theme.Time(math.ceil(readyIn))
		caption.TextColor3 = Color3.fromRGB(190, 196, 220)
	else
		caption.Text = "GO TO BASE"
		caption.TextColor3 = Color3.new(1, 1, 1)
	end
end

function HomeButton.Init(c: any)
	ctx = c
	ctx.GoHome = HomeButton.Press

	task.spawn(function()
		Remotes.Event("GoHome").OnClientEvent:Connect(function(kind: any, basePos: any)
			if kind == "Guide" and typeof(basePos) == "Vector3" then
				setGuide(basePos)
			end
		end)
	end)

	local caption = ctx.HomeButton:WaitForChild("Caption") :: TextLabel
	task.spawn(function()
		while true do
			refresh(caption)
			task.wait(0.1)
		end
	end)
end

return HomeButton
