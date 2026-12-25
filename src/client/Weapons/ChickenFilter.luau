-- Chicken Filter (client): shutter, flash and the photo frame start on the press.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SpecialArea = require(Shared:WaitForChild("SpecialArea"))
local T = require(Shared:WaitForChild("Weapons"):WaitForChild("ChickenFilter"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Feel = require(UI:WaitForChild("WeaponFeel"))
local Theme = require(UI:WaitForChild("Theme"))

local ChickenFilter = {}
local ctx: any
local kit: any
local me = Players.LocalPlayer
local snapReady, coneReady = 0, 0
local WHITE = Color3.new(1, 1, 1)

function ChickenFilter.Init(c: any, k: any)
	ctx, kit = c, k
	Feel.Styles.TakePhoto = {
		{ 0.06, { RightShoulder = CFrame.Angles(math.rad(14), 0, 0), LeftShoulder = CFrame.Angles(math.rad(95), 0, math.rad(25)), Neck = CFrame.Angles(0, 0, math.rad(12)) } },
		{ 0.3, { RightShoulder = CFrame.Angles(math.rad(14), 0, 0), LeftShoulder = CFrame.Angles(math.rad(95), 0, math.rad(25)), Neck = CFrame.Angles(0, 0, math.rad(12)) } },
		{ 0.5, {} },
	}
end

local function snapFx(owner: Player, from: Vector3, dir: Vector3)
	if Feel.Far(from) then
		return
	end
	local char = owner.Character
	Feel.Play(char, "TakePhoto")
	local at = kit.Muzzle(char and char:FindFirstChildOfClass("Tool")) or from
	Sounds.PlayAt("Camera", at, { Volume = 1, MaxDistance = 120 })
	-- the flash: a burst at the lens and a growing photo frame that flies to where you aimed
	local burst = Feel.Part(Enum.PartType.Ball, Vector3.one, CFrame.new(at), WHITE, 0)
	Feel.Tween(burst, 0.18, { Size = Vector3.one * 5, Transparency = 1 })
	Debris:AddItem(burst, 0.2)
	local goal = CFrame.lookAt(at + dir * 26, at + dir * 40)
	for _, side in { { 0, 1, 1, 0.08 }, { 0, -1, 1, 0.08 }, { 1, 0, 0.08, 1 }, { -1, 0, 0.08, 1 } } do
		local x, y, w, h = side[1], side[2], side[3], side[4]
		local bar = Feel.Part(Enum.PartType.Block, Vector3.new(w * 1.4, h, 0.1), CFrame.lookAt(at, at + dir) * CFrame.new(x * 0.7, y * 0.5, 0), T.Color, 0.1)
		Feel.Tween(bar, 0.28, { CFrame = goal * CFrame.new(x * 4.2, y * 3, 0), Size = Vector3.new(w * 8.4, h * 6, 0.25), Transparency = 1 })
		Debris:AddItem(bar, 0.3)
	end
end

function ChickenFilter.Begin(button: string, aim: any)
	local char = me.Character
	local now = os.clock()
	if not char or SpecialArea(char) then
		return
	end
	if button == "Alt" then
		local hum = char:FindFirstChildOfClass("Humanoid")
		if now < coneReady or not hum or hum.SeatPart then
			return
		end
		coneReady = now + T.ConeCooldown
		kit.SetCooldown("Alt", T.ConeCooldown)
		kit.Send("Cone")
		return
	end
	if now < snapReady then
		return
	end
	local cooldown = kit.Def().Cooldown
	snapReady = now + cooldown
	kit.SetCooldown("Primary", cooldown)
	kit.Send("Snap", aim.Position)
	snapFx(me, aim.Origin, aim.Direction)
	Feel.Punch(-5, 0.2)
	local flash = Theme.new("Frame", { BackgroundColor3 = WHITE, BackgroundTransparency = 0.6, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 85, Parent = ctx.Gui })
	Feel.Tween(flash, 0.2, { BackgroundTransparency = 1 })
	Debris:AddItem(flash, 0.22)
end

function ChickenFilter.OnFx(kind: string, attacker: Player?, data: any)
	if kind == "Snap" and attacker then
		snapFx(attacker, data.From, data.Dir)
	elseif kind == "Got" then
		Feel.Word(data + Vector3.new(0, 3, 0), "NEW FILTER!", T.Color)
	elseif kind == "Missed" then
		-- nobody in the picture: half the wait
		local rest = ctx.Config.Weapons.chicken_filter.Cooldown / 2
		snapReady = os.clock() + rest
		local def = kit.Def()
		if def and def.Id == "chicken_filter" then
			kit.SetCooldown("Primary", rest)
		end
	elseif kind == "NoCone" then
		coneReady = 0
		kit.SetCooldown("Alt", 0)
	end
end

return ChickenFilter
