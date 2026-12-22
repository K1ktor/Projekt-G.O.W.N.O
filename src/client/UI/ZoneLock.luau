-- "Zone locked" message when a level gate blocks the player.
-- Triggers (whichever the map uses):
--   * player attribute ZoneLocked: string zone name, number MinLevel, or true
--     (optional ZoneLockedName / ZoneLockedLevel attributes add detail). The sound is played by
--     Sounds.client.luau.
--   * touching any part with attribute MinLevel (optional ZoneName) while below that level.
local Players = game:GetService("Players")

local Theme = require(script.Parent.Theme)

local ZoneLock = {}

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"))
local player = Players.LocalPlayer
local ctx: any
local banner: Frame
local label: TextLabel
local token = 0
local lastShown = 0

function ZoneLock.Show(zoneName: string?, minLevel: number?)
	if os.clock() - lastShown < 2 then
		return
	end
	lastShown = os.clock()
	token += 1
	local my = token
	local lv = ctx.Snapshot and ctx.Snapshot.Level or player:GetAttribute("Level")
	local text = "🔒 " .. (if zoneName and zoneName ~= "" then string.upper(zoneName) .. " IS LOCKED" else "ZONE LOCKED")
	if minLevel then
		text ..= string.format("\nReach Level %d to enter%s", minLevel, if type(lv) == "number" then string.format(" (you are Lv %d)", lv) else "")
	end
	label.Text = text
	banner.Visible = true
	local sc = banner:FindFirstChild("Pop") :: UIScale
	sc.Scale = 0.6
	Theme.Tween(sc, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	task.delay(2.6, function()
		if my == token then
			banner.Visible = false
		end
	end)
end

local function fromAttribute()
	local v = player:GetAttribute("ZoneLocked")
	if not v then
		return
	end
	local name = player:GetAttribute("ZoneLockedName")
	local level = player:GetAttribute("ZoneLockedLevel")
	if type(v) == "string" then
		name = name or v
	elseif type(v) == "number" then
		level = level or v
	end
	ZoneLock.Show(if type(name) == "string" then name else nil, if type(level) == "number" then level else nil)
end

local function watchCharacter(char: Model)
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	if not hum then
		return
	end
	hum.Touched:Connect(function(part: BasePart)
		local need = part:GetAttribute("MinLevel")
		if type(need) ~= "number" then
			return
		end
		if not Config.PlayerFameUnlocked(player, need) then
			local name = part:GetAttribute("ZoneName")
			ZoneLock.Show(if type(name) == "string" then name else nil, need)
		end
	end)
end

function ZoneLock.Init(c: any)
	ctx = c
	local holder = Theme.new("Frame", {
		Name = "ZoneLocked",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.62),
		Size = UDim2.fromOffset(620, 96),
		ZIndex = 72,
		Parent = ctx.Gui,
	})
	Theme.AutoScale(holder, 620, nil)
	banner = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Dark,
		BackgroundTransparency = 0.1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 72,
		Parent = holder,
	})
	Theme.Corner(banner, 18)
	Theme.Stroke(banner, Theme.Colors.Red, 4)
	Theme.new("UIScale", { Name = "Pop", Parent = banner })
	label = Theme.Label({
		Text = "",
		TextSize = 26,
		TextStrokeTransparency = 0,
		TextWrapped = true,
		Size = UDim2.new(1, -20, 1, 0),
		Position = UDim2.fromOffset(10, 0),
		ZIndex = 73,
		Parent = banner,
	})
	player:GetAttributeChangedSignal("ZoneLocked"):Connect(fromAttribute)
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end
	player.CharacterAdded:Connect(watchCharacter)
end

return ZoneLock
