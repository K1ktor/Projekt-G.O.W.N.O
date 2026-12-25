-- Airships: makes every player's Airship (base upgrade "airship", built by BaseBuilder.L.airship) bob
-- gently in place and spins its propellers. Local only: the server's parts never move, so nothing is sent.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local TAG = "Airship"
local SETTLE = 2.5 -- the server's build animation (parts rising into place) must be over first
local MAX_DIST = 1500 -- further away the bobbing is not visible anyway
local BOB, BOB_TIME = 1.6, 7 -- studs up / down, seconds per wave
local SWAY = math.rad(1.5)
local TAU = math.pi * 2

local FAR, FAR_STEP = 350, 1 / 12 -- further away it moves less smoothly: up to eight ships, ~100 parts each

type Ship = { MovedAt: number, Home: CFrame, Phase: number, Parts: { BasePart }, Offsets: { CFrame }, Spins: { boolean } }
local ships: { [Instance]: Ship } = {}

local function add(model: Instance)
	task.wait(SETTLE)
	local home = model:GetAttribute("HomeCF")
	if not model:IsDescendantOf(Workspace) or typeof(home) ~= "CFrame" then
		return
	end
	local ship: Ship = { MovedAt = 0, Home = home, Phase = (home.X + home.Z) % BOB_TIME, Parts = {}, Offsets = {}, Spins = {} }
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(ship.Parts, d)
			table.insert(ship.Offsets, home:ToObjectSpace(d.CFrame))
			table.insert(ship.Spins, d.Name == "Propeller")
		end
	end
	ships[model] = ship
end

for _, m in CollectionService:GetTagged(TAG) do
	task.spawn(add, m)
end
CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(m)
	ships[m] = nil
end)

RunService.Heartbeat:Connect(function()
	local cam = Workspace.CurrentCamera
	if not cam or next(ships) == nil then
		return
	end
	local now = os.clock()
	local parts, cfs = {}, {}
	for _, ship in ships do
		local dist = (ship.Home.Position - cam.CFrame.Position).Magnitude
		if dist > MAX_DIST or dist > FAR and now - ship.MovedAt < FAR_STEP then
			continue
		end
		ship.MovedAt = now
		local a = (now + ship.Phase) / BOB_TIME * TAU
		local cf = ship.Home * CFrame.new(0, math.sin(a) * BOB, 0) * CFrame.Angles(0, math.sin(a / 2) * SWAY, math.cos(a) * SWAY)
		local spin = CFrame.Angles(now * 14 % TAU, 0, 0)
		for i, p in ship.Parts do
			local target = cf * ship.Offsets[i]
			table.insert(parts, p)
			table.insert(cfs, if ship.Spins[i] then target * spin else target)
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
