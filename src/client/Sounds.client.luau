-- Client sound effects (owner: Bindziarz / sound thread). Library: ReplicatedStorage.Shared.Sounds.
-- Everything here only plays on this client: vehicle engines/crashes (all cars, computed locally),
-- reactions to my own data changes (purchases, builds, unlocks, rebirth, steals), knock "oof", horn input.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ContentProvider = game:GetService("ContentProvider")
local ContextActionService = game:GetService("ContextActionService")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Sounds = require(Shared:WaitForChild("Sounds"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local player = Players.LocalPlayer

local sfxGroup = Sounds.Group()
local function syncSfxGroupVolume()
	local muted = sfxGroup:GetAttribute("Muted")
	local userVol = sfxGroup:GetAttribute("UserVolume")
	if muted == nil and userVol == nil then
		return
	end
	if muted == true then
		sfxGroup.Volume = 0
	else
		local parsed = if userVol ~= nil then tonumber(userVol) else (tonumber(sfxGroup:GetAttribute("DefaultVolume")) or 1)
		local v = if parsed ~= nil and parsed == parsed then parsed else 1
		sfxGroup.Volume = math.clamp(v, 0, 1)
	end
end
syncSfxGroupVolume()
sfxGroup:GetAttributeChangedSignal("Muted"):Connect(syncSfxGroupVolume)
sfxGroup:GetAttributeChangedSignal("UserVolume"):Connect(syncSfxGroupVolume)

Sounds.Watch(workspace)

-- Health check: tells the tester which ids fail to load (moderated/removed asset).
-- Preload real Sound instances: passing bare id strings to PreloadAsync makes Roblox
-- guess the asset type and every audio id reports "Asset type does not match".
task.spawn(function()
	local ids = Sounds.AllIds()
	local probes: { Sound } = {}
	local holder = Instance.new("Folder")
	holder.Name = "SFXPreload"
	holder.Parent = game:GetService("SoundService")
	for _, id in ids do
		local snd = Instance.new("Sound")
		snd.SoundId = id
		snd.Volume = 0
		snd.Parent = holder
		table.insert(probes, snd)
	end
	pcall(function()
		ContentProvider:PreloadAsync(probes)
	end)
	local t0 = os.clock()
	local failed = {}
	for _, snd in probes do
		while not snd.IsLoaded and os.clock() - t0 < 15 do
			task.wait(0.2)
		end
		if not snd.IsLoaded then
			table.insert(failed, snd.SoundId)
			Sounds.MarkFailed(snd.SoundId)
		end
	end
	holder:Destroy()
	if #failed > 0 then
		warn("[Sounds] failed to load " .. #failed .. "/" .. #ids .. " (using built-in fallbacks): " .. table.concat(failed, ", "))
	else
		print("[Sounds] all " .. #ids .. " sounds loaded")
	end
end)

----------------------------------------------------------------------
-- My data changes -> feedback sounds
----------------------------------------------------------------------
local last: any = nil

local function count(t: any): number
	local n = 0
	if type(t) == "table" then
		for _, v in t do
			if v then
				n += 1
			end
		end
	end
	return n
end

local function stat(s: any, key: string): number
	return (type(s.Stats) == "table" and tonumber(s.Stats[key])) or 0
end

local function onData(snap: any)
	if type(snap) ~= "table" then
		return
	end
	local prev = last
	last = snap
	if not prev then
		return
	end
	if (tonumber(snap.Rebirths) or 0) > (tonumber(prev.Rebirths) or 0) then
		Sounds.Play("Rebirth")
		return -- rebirth resets everything; skip the rest
	end
	local playedBig = false
	local lvl, plvl = tonumber(snap.Level) or 0, tonumber(prev.Level) or 0
	if lvl > plvl and plvl > 0 then
		Sounds.Play("LevelUp")
		playedBig = true
	elseif (tonumber(snap.XP) or 0) > (tonumber(prev.XP) or 0) then
		Sounds.Play("XP")
	end
	local titles, ptitles = count(snap.Titles), count(prev.Titles)
	if (titles > ptitles) or (snap.Title ~= nil and prev.Title ~= nil and snap.Title ~= prev.Title) then
		Sounds.Play("TitleUnlock")
		playedBig = true
	end
	if stat(snap, "Steals") > stat(prev, "Steals") then
		Sounds.Play("StealSuccess")
		playedBig = true
	end
	if stat(snap, "TimesRobbed") > stat(prev, "TimesRobbed") then
		Sounds.Play("Robbed")
	end
	if count(snap.Buildings) > count(prev.Buildings) then
		Sounds.Play("Build")
		playedBig = true
	end
	if count(snap.Vehicles) > count(prev.Vehicles) or count(snap.Weapons) > count(prev.Weapons) then
		Sounds.Play("Unlock")
		playedBig = true
	end
	local lockNow = tonumber(snap.LockedUntil) or 0
	if lockNow > (tonumber(prev.LockedUntil) or 0) and lockNow > os.time() then
		Sounds.Play("Lock")
	end
	local cash, pcash = tonumber(snap.Cash) or 0, tonumber(prev.Cash) or 0
	if cash < pcash and not playedBig then
		Sounds.Play("Purchase")
	end
end

task.spawn(function()
	local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
	onData(PlayerData.Current)
	PlayerData.Changed:Connect(onData)
	Remotes.Event("Knocked").OnClientEvent:Connect(function()
		Sounds.Play("Oof")
	end)
end)

----------------------------------------------------------------------
-- Weapon equip
----------------------------------------------------------------------
local function hookChar(char: Model)
	char.ChildAdded:Connect(function(c)
		if c:IsA("Tool") and c:GetAttribute("WeaponId") ~= nil then
			Sounds.Play("Equip")
		end
	end)
end
if player.Character then
	hookChar(player.Character)
end
player.CharacterAdded:Connect(hookChar)

----------------------------------------------------------------------
-- Vehicles: engine loop (pitch = speed), crash, skid, cargo load/unload
----------------------------------------------------------------------
type Car = {
	Model: Model,
	Chassis: BasePart,
	Engine: Sound?,
	LastSpeed: number,
	LastCargo: number,
	CrashCd: number,
	SkidCd: number,
	AirSince: number?,
	NextRay: number,
	Drifting: boolean,
	NitroActive: boolean,
}
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local cars: { [Model]: Car } = {}

local function addCar(model: Model)
	if cars[model] then
		return
	end
	task.spawn(function()
		local chassis = model:WaitForChild("Chassis", 5)
		if not chassis or not chassis:IsA("BasePart") or not model.Parent then
			return
		end
		local engine = Sounds.Attach("Engine", chassis)
		if engine then
			engine:Play()
		end
		local car: Car = {
			Model = model,
			Chassis = chassis,
			Engine = engine,
			LastSpeed = 0,
			LastCargo = tonumber(model:GetAttribute("CargoCount")) or 0,
			CrashCd = 0,
			SkidCd = 0,
			AirSince = nil,
			NextRay = 0,
			Drifting = model:GetAttribute("Drifting") == true,
			NitroActive = model:GetAttribute("NitroActive") == true,
		}
		cars[model] = car
		model:GetAttributeChangedSignal("Drifting"):Connect(function()
			car.Drifting = model:GetAttribute("Drifting") == true
			if car.Drifting then
				local vel = chassis.AssemblyLinearVelocity
				local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
				local now = os.clock()
				if speed > 15 and now > car.SkidCd then
					car.SkidCd = now + 0.6
					Sounds.PlayAt("Skid", chassis)
				end
			end
		end)
		model:GetAttributeChangedSignal("NitroActive"):Connect(function()
			car.NitroActive = model:GetAttribute("NitroActive") == true
		end)
		model:GetAttributeChangedSignal("CargoCount"):Connect(function()
			local n = tonumber(model:GetAttribute("CargoCount")) or 0
			if n > car.LastCargo then
				Sounds.PlayAt("CargoLoad", chassis)
			elseif n < car.LastCargo then
				Sounds.PlayAt("CargoUnload", chassis)
			end
			car.LastCargo = n
		end)
		model.AncestryChanged:Connect(function()
			if not model:IsDescendantOf(workspace) then
				cars[model] = nil
			end
		end)
	end)
end

local function maybeCar(d: Instance)
	if d:IsA("Model") and d:GetAttribute("VehicleId") ~= nil then
		addCar(d)
	end
end
for _, d in workspace:GetDescendants() do
	maybeCar(d)
end
workspace.DescendantAdded:Connect(maybeCar)

RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	for model, car in cars do
		local ch = car.Chassis
		if not ch.Parent then
			cars[model] = nil
			continue
		end
		local vel = ch.AssemblyLinearVelocity
		local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
		local seat = model:FindFirstChildWhichIsA("VehicleSeat", true)
		local occupied = seat ~= nil and seat.Occupant ~= nil
		if car.Engine then
			local throttle = if seat then math.abs(seat.ThrottleFloat) else 0
			local targetPitch = if occupied then 0.75 + math.min(speed / 90, 1.1) + throttle * 0.1 else 0.6
			if car.NitroActive then
				targetPitch *= 1.25
			end
			local targetVol = if occupied then 0.22 + math.min(speed / 120, 0.3) else 0.0
			car.Engine.PlaybackSpeed += (targetPitch - car.Engine.PlaybackSpeed) * math.min(dt * 6, 1)
			car.Engine.Volume += (targetVol - car.Engine.Volume) * math.min(dt * 4, 1)
		end
		-- sudden stop = crash
		local drop = car.LastSpeed - speed
		if drop > 28 and car.LastSpeed > 30 and now > car.CrashCd then
			car.CrashCd = now + 0.8
			Sounds.PlayAt("Crash", ch, { Volume = math.clamp(drop / 60, 0.4, 1) })
		end
		-- drifting or hard steering at speed = tire chirp
		if car.Drifting and speed > 15 and now > car.SkidCd then
			car.SkidCd = now + 0.6
			Sounds.PlayAt("Skid", ch)
		elseif seat and math.abs(seat.SteerFloat) > 0.8 and speed > 45 and now > car.SkidCd then
			car.SkidCd = now + 2.5
			Sounds.PlayAt("Skid", ch)
		end
		-- ramp jumps: airborne check (only cars near the camera, ~20 rays/s each)
		local cam = workspace.CurrentCamera
		if now >= car.NextRay and cam and (cam.CFrame.Position - ch.Position).Magnitude < 220 then
			car.NextRay = now + 0.05
			rayParams.FilterDescendantsInstances = { model }
			local grounded = workspace:Raycast(ch.Position, Vector3.new(0, -7, 0), rayParams) ~= nil
			if not grounded and not car.AirSince then
				car.AirSince = now
				if vel.Y > 12 and speed > 25 then
					Sounds.PlayAt("JumpLaunch", ch)
				end
			elseif grounded and car.AirSince then
				local air = now - car.AirSince
				car.AirSince = nil
				if air > 0.45 then
					Sounds.PlayAt("Land", ch, { Volume = math.clamp(air * 0.6, 0.4, 1) })
					car.CrashCd = now + 0.6 -- landing slowdown is not a crash
				end
			end
		end
		car.LastSpeed = speed
	end
end)

----------------------------------------------------------------------
-- Horn: H on keyboard / gamepad Y / touch button, only while driving
----------------------------------------------------------------------
local HORN_ACTION = "IC_Horn"
local hornBound = false
local function hornAction(_name: string, state: Enum.UserInputState)
	if state == Enum.UserInputState.Begin then
		task.spawn(function()
			pcall(function()
				Remotes.Event("Horn"):FireServer()
			end)
		end)
	end
	return Enum.ContextActionResult.Sink
end

local function refreshHorn()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	local driving = seat ~= nil and seat:IsA("VehicleSeat")
	if driving and not hornBound then
		hornBound = true
		ContextActionService:BindAction(HORN_ACTION, hornAction, true, Enum.KeyCode.H, Enum.KeyCode.ButtonY)
		ContextActionService:SetTitle(HORN_ACTION, "📢")
		ContextActionService:SetPosition(HORN_ACTION, UDim2.new(1, -170, 1, -150))
	elseif not driving and hornBound then
		hornBound = false
		ContextActionService:UnbindAction(HORN_ACTION)
	end
end

local function watchSeat(char: Model)
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	if hum then
		hum:GetPropertyChangedSignal("SeatPart"):Connect(refreshHorn)
	end
	refreshHorn()
end
if player.Character then
	task.spawn(watchSeat, player.Character)
end
player.CharacterAdded:Connect(watchSeat)

----------------------------------------------------------------------
-- Local tag contract: AddTag(inst, "LSFX:<Key>") on a client-side instance -> only this client hears it.
-- Zone contract: player attribute "Zone" (string) change -> ZoneEnter; server/UI may call
-- Sounds.Play("ZoneLocked") themselves when a level gate blocks the player.
----------------------------------------------------------------------
for key in Sounds.Library do
	local tag = "LSFX:" .. key
	local function play(inst: Instance)
		local where: any = inst
		if inst:IsA("Model") then
			where = inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
		end
		if where and (where:IsA("BasePart") or where:IsA("Attachment")) then
			Sounds.PlayAt(key, if where:IsA("BasePart") then where.Position else where.WorldPosition)
		else
			Sounds.Play(key)
		end
		task.defer(function()
			CollectionService:RemoveTag(inst, tag)
		end)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(play)
end

local lastZone = player:GetAttribute("Zone")
player:GetAttributeChangedSignal("Zone"):Connect(function()
	local z = player:GetAttribute("Zone")
	if z ~= nil and z ~= lastZone then
		Sounds.Play("ZoneEnter")
	end
	lastZone = z
end)
player:GetAttributeChangedSignal("ZoneLocked"):Connect(function()
	if player:GetAttribute("ZoneLocked") then
		Sounds.Play("ZoneLocked")
	end
end)
