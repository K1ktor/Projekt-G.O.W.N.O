-- KING CRABARAZZI for the client: the crab (Shared/BossModel), red circles with falling phones, the cone of the flash, the
-- shock wave. Used by UI/Boss, server side: server/Bosses/Crab.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Plan = require(Shared:WaitForChild("BossPlan"))
local BossModel = require(Shared:WaitForChild("BossModel"))

local B = Config.Boss
local rgb = Color3.fromRGB
local CORAL, RED, GOLD, ORANGE, WHITE = rgb(255, 92, 104), rgb(255, 40, 40), rgb(255, 205, 60), rgb(255, 170, 50), rgb(255, 255, 255)
local WARN = { Phones = B.Phones.Warn, Flash = B.Flash.Warn, Flop = B.Flop.Warn, Low = 0.6 }

return function(kit: any): any
	local rig: any = nil
	local yaw = math.pi
	local current: any = nil -- the newest attack, for his moves

	local function showPhones(a: any)
		local hit = a.At + B.Phones.Warn
		for _, spot in a.Spots do
			local ring, fill = kit.Disc(spot, B.Phones.Radius, 0.2, 0.6), kit.Disc(spot, 0.5, 0.35, 0.25)
			local case = kit.Ghost(Vector3.new(7, 13, 1.4), rgb(30, 32, 50), 0)
			case.Material = Enum.Material.SmoothPlastic
			local screen = kit.Ghost(Vector3.new(6, 11.4, 1.6), rgb(90, 210, 255), 0)
			local spin = math.random() * 6
			kit.Effect(hit, { ring, fill, case, screen }, function(now)
				local t = math.clamp((now - a.At) / B.Phones.Warn, 0, 1)
				local width = math.max(1, B.Phones.Radius * 2 * t)
				fill.Size = Vector3.new(0.2, width, width)
				local cf = CFrame.new(spot + Vector3.new(0, 6 + 190 * (1 - t), 0)) * CFrame.Angles(0, spin, 0) * CFrame.Angles((1 - t) * 9, 0, 0)
				case.CFrame, screen.CFrame = cf, cf
			end, function()
				if kit.Phase() == "Fight" then
					kit.Sparks(spot, rgb(90, 210, 255), 18)
					Sounds.PlayAt("Smash", spot, { Volume = 0.5 })
				end
			end)
		end
	end

	-- flat right-angled triangle: M = the right angle, along = leg to the outside (length h), side = the other leg (length s)
	local function flatTriangle(m: Vector3, along: Vector3, h: number, side: Vector3, s: number): WedgePart
		local w = Instance.new("WedgePart")
		w.Size = Vector3.new(0.2, s, h)
		w.CFrame = CFrame.fromMatrix(m - along * (h / 2) + side * (s / 2), side:Cross(along), side, along)
		w.Color = RED
		w.Material = Enum.Material.Neon
		w.Anchored = true
		w.CanCollide, w.CanQuery, w.CanTouch, w.CastShadow = false, false, false, false
		w.Parent = kit.Folder
		return w
	end

	local function showFlash(a: any)
		local hit = a.At + B.Flash.Warn
		local parts: { any } = {}
		local n = 8
		local half = math.rad(B.Flash.HalfAngle) / n
		local h, s = B.Flash.Range * math.cos(half), B.Flash.Range * math.sin(half)
		for i = 1, n do
			local along = Plan.Dir(a.Dir + (2 * i - n - 1) * half)
			local side = Vector3.new(-along.Z, 0, along.X)
			local m = Plan.FloorCenter + Vector3.new(0, 0.25, 0) + along * h
			table.insert(parts, flatTriangle(m, along, h, side, s))
			table.insert(parts, flatTriangle(m, along, h, -side, s))
		end
		Sounds.PlayAt("BeamCharge", Plan.FloorCenter + Vector3.new(0, 26, 0))
		kit.Effect(hit, parts, function(now)
			local t = math.clamp((now - a.At) / B.Flash.Warn, 0, 1)
			-- blinks faster and faster, like a self-timer
			local on = math.sin(t * t * 60) > 0
			for _, p in parts do
				p.Transparency = (if on then 0.45 else 0.68) - 0.15 * t
				p.Color = if t > 0.8 then WHITE else RED
			end
		end, function()
			if kit.Phase() == "Fight" then
				Sounds.PlayAt("Camera", Plan.FloorCenter + Vector3.new(0, 26, 0), { Pitch = 0.6 })
				if kit.Feel() then
					kit.Ctx.Effects.Flash(WHITE, 0.35, 0.35)
				end
			end
		end)
	end

	local function showFlop(a: any)
		local land = a.At + B.Flop.Warn
		local shadow = kit.Disc(Plan.FloorCenter, Plan.Body + 4, 0.2, 0.55)
		kit.Effect(land, { shadow }, function() end, function()
			if kit.Phase() ~= "Fight" then
				return
			end
			Sounds.PlayAt("Explosion", Plan.FloorCenter, { Pitch = 0.7 })
			if kit.Feel() then
				kit.Ctx.Effects.Shake(0.5, 1.4)
			end
			-- the ring to jump over
			local anchor = kit.Ghost(Vector3.new(1, 1, 1), ORANGE, 1)
			anchor.CFrame = CFrame.new(Plan.FloorCenter + Vector3.new(0, 1, 0)) * CFrame.Angles(math.pi / 2, 0, 0)
			local wave = Instance.new("CylinderHandleAdornment")
			wave.Adornee = anchor
			wave.Height = 2
			wave.Color3 = ORANGE
			wave.Transparency = 0.15
			wave.ZIndex = 1
			wave.Parent = anchor
			kit.Effect(land + Plan.WaveSeconds(), { anchor }, function(now)
				local r = Plan.Wave(now - land)
				wave.Radius, wave.InnerRadius = r + 0.6, math.max(0, r - 1.4)
			end)
		end)
	end

	return {
		Icon = "🦀", Name = B.Name, Color = CORAL,
		Build = function()
			rig = BossModel.Build()
			rig.Model.Parent = kit.Folder
			yaw = kit.Get("Yaw", math.pi)
		end,
		Remove = function()
			rig.Model:Destroy()
			rig = nil
		end,
		Clear = function()
			current = nil
		end,
		Land = function()
			Sounds.PlayAt("RexRoar", Plan.FloorCenter + Vector3.new(0, 20, 0))
		end,
		Draw = function(now: number, dt: number, shake: CFrame): (Vector3, Color3?, string?)
			local turn = (kit.Get("Yaw", math.pi) - yaw + math.pi) % (2 * math.pi) - math.pi
			yaw += turn * math.min(1, dt * 6)
			local offset, joints, glow = BossModel.Animate(now, { Phase = kit.Phase(), StartAt = kit.Get("StartAt", 0), Attack = current, Rage = kit.Get("Rage", false), Warn = WARN, Drop = B.DropSeconds })
			local root = CFrame.new(Plan.FloorCenter) * CFrame.Angles(0, yaw, 0) * offset * shake
			workspace:BulkMoveTo(rig.Parts, BossModel.Pose(rig, root, joints), Enum.BulkMoveMode.FireCFrameChanged)
			for _, p in rig.Glow do
				p.Transparency = 1 - glow
			end
			local low = current ~= nil and current.Kind == "Low" and now < current.Ends
			for _, p in rig.Screen do
				p.Color = if low then (if now % 0.6 < 0.3 then RED else rgb(70, 20, 30)) else rgb(130, 255, 90)
			end
			return Plan.FloorCenter + Vector3.new(0, 55 + math.max(0, offset.Position.Y), 0), if low then GOLD else nil, if low then "🪫 LOW BATTERY! HITS x" .. B.LowMult else nil
		end,
		OnAttack = function(a: any)
			current = a
			if a.Kind == "Phones" and type(a.Spots) == "table" then
				showPhones(a)
			elseif a.Kind == "Flash" and type(a.Dir) == "number" then
				showFlash(a)
			elseif a.Kind == "Flop" then
				showFlop(a)
			elseif a.Kind == "Low" then
				Sounds.PlayAt("BattleLose", Plan.FloorCenter + Vector3.new(0, 20, 0))
			end
		end,
		Hint = function(now: number): (string?, Color3?)
			local a = current
			if a then
				if a.Kind == "Low" and now < a.Ends then
					return ("🪫 LOW BATTERY! Hit him now, x%d!"):format(B.LowMult), GOLD
				elseif a.Kind == "Phones" and now < a.At + B.Phones.Warn then
					return "📵 Get out of the red circles!", ORANGE
				elseif a.Kind == "Flash" and now < a.At + B.Flash.Warn then
					return "📸 Say cheese? NO! Leave the red cone!", ORANGE
				elseif a.Kind == "Flop" and now < a.At + B.Flop.Warn + Plan.WaveSeconds() then
					return "🌊 JUMP over the orange wave!", ORANGE
				end
			end
			return nil
		end,
	}
end
