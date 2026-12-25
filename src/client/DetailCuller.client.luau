-- DetailCuller.client: doesn't draw small parts of the map and the bases that are too far away to be seen (a few
-- pixels), and switches off far lights. One fully built base is ~3700 parts, most of them smaller than 4 studs, and
-- up to eight bases plus the hub are loaded at once.
--   * Rules and distances: Shared/DetailPlan. Big parts are never touched, so the skyline stays the same.
--   * Only LocalTransparencyModifier (and Light.Enabled) changes, on this client. Nothing is moved or removed.
--   * Hides earlier on touch screens, and earlier still with Settings "Effects" Low / Off or below ~35 FPS.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Plan = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DetailPlan"))

local LOOK = 0.25 -- seconds between looks around
local BUDGET = 1200 -- parts switched per frame at most, after a teleport it takes a few frames
local LOAD_BATCH = 2000 -- parts sorted per frame while joining

local localPlayer = Players.LocalPlayer
local LIGHTS = #Plan.CLASSES + 1 -- the last group of a cell

type Group = { Items: { Instance }, Hidden: boolean }
type Cell = { X: number, Z: number, Groups: { [number]: Group } }
local cells: { [Vector3]: Cell } = {}
local groupOf: { [Instance]: Group } = {}
local indexOf: { [Instance]: number } = {}

----------------------------------------------------------------------
-- Switching
----------------------------------------------------------------------
local queue: { Instance } = {} -- parts whose group has just changed
local queueAt = 1

local function set(inst: Instance, hidden: boolean)
	if inst:IsA("BasePart") then
		inst.LocalTransparencyModifier = if hidden then 1 else 0
	elseif inst:IsA("Light") then
		inst.Enabled = not hidden
	end
end

local function flush()
	local last = math.min(#queue, queueAt + BUDGET - 1)
	for i = queueAt, last do
		local inst = queue[i]
		local group = groupOf[inst]
		if group then
			set(inst, group.Hidden) -- the newest state, also if it changed again while waiting
		end
	end
	queueAt = last + 1
	if queueAt > #queue then
		table.clear(queue)
		queueAt = 1
	end
end

----------------------------------------------------------------------
-- Which parts there are (map streaming adds and removes them all the time)
----------------------------------------------------------------------
local function add(inst: Instance)
	if groupOf[inst] then
		return
	end
	local kind: number? = nil
	local pos: Vector3? = nil
	if inst:IsA("BasePart") then
		-- invisible parts are zones and hitboxes; the rest of a part with a screen on it would stay in the air
		if inst.Transparency < 1 and not inst:FindFirstChildWhichIsA("SurfaceGui") then
			kind, pos = Plan.ClassOf(inst.Size), inst.Position
		end
	elseif inst:IsA("PointLight") or inst:IsA("SpotLight") then
		local part = inst.Parent
		if inst.Enabled and part and part:IsA("BasePart") then
			kind, pos = LIGHTS, part.Position
		end
	end
	if not kind or not pos then
		return
	end
	local cx, cz = pos.X // Plan.CELL, pos.Z // Plan.CELL
	local key = Vector3.new(cx, 0, cz)
	local cell = cells[key]
	if not cell then
		cell = { X = (cx + 0.5) * Plan.CELL, Z = (cz + 0.5) * Plan.CELL, Groups = {} }
		cells[key] = cell
	end
	local group = cell.Groups[kind]
	if not group then
		group = { Items = {}, Hidden = false }
		cell.Groups[kind] = group
	end
	table.insert(group.Items, inst)
	groupOf[inst], indexOf[inst] = group, #group.Items
	if group.Hidden then
		set(inst, true)
	end
end

local function remove(inst: Instance)
	local group = groupOf[inst]
	if not group then
		return
	end
	local i, items = indexOf[inst], group.Items
	local last = items[#items]
	items[i] = last
	indexOf[last] = i
	items[#items] = nil
	groupOf[inst], indexOf[inst] = nil, nil
	if group.Hidden then
		set(inst, false)
	end
end

local function watch(root: Instance)
	root.DescendantAdded:Connect(add)
	root.DescendantRemoving:Connect(remove)
	for i, inst in root:GetDescendants() do
		if i % LOAD_BATCH == 0 then
			task.wait()
		end
		if inst.Parent then
			add(inst)
		end
	end
end

for _, name in { "Map", "Plots" } do
	task.spawn(function()
		watch(Workspace:WaitForChild(name, math.huge))
	end)
end

----------------------------------------------------------------------
-- Looking around
----------------------------------------------------------------------
local slow = false
local function detail(): number
	local q = localPlayer:GetAttribute("FxQuality")
	if slow or q == "Low" or q == "Off" then
		return Plan.K.Low
	end
	return if UserInputService.TouchEnabled then Plan.K.Normal else Plan.K.High
end

local function look()
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local eye = cam.CFrame.Position
	-- cutscenes put the camera far away for a moment: what is around the character stays ready
	local char = localPlayer.Character
	local root = char and char.PrimaryPart
	local body = if root then root.Position else eye
	local k = detail()
	local limits = {}
	for i in Plan.CLASSES do
		limits[i] = Plan.Distance(i, k)
	end
	limits[LIGHTS] = if k == Plan.K.Low then Plan.LIGHT / 2 else Plan.LIGHT
	for key, cell in cells do
		local d = math.min(math.sqrt((cell.X - eye.X) ^ 2 + (cell.Z - eye.Z) ^ 2), math.sqrt((cell.X - body.X) ^ 2 + (cell.Z - body.Z) ^ 2))
		local empty = true
		for kind, group in cell.Groups do
			if #group.Items == 0 then
				cell.Groups[kind] = nil
				continue
			end
			empty = false
			local hide = Plan.Hide(group.Hidden, d, limits[kind])
			if hide ~= group.Hidden then
				group.Hidden = hide
				table.move(group.Items, 1, #group.Items, #queue + 1, queue)
			end
		end
		if empty then
			cells[key] = nil
		end
	end
end

local lookIn, frames, fpsAt = 0, 0, os.clock()
RunService.Heartbeat:Connect(function(dt)
	frames += 1
	local now = os.clock()
	if now - fpsAt >= 4 then
		local fps = frames / (now - fpsAt)
		frames, fpsAt = 0, now
		slow = if slow then fps < 50 else fps < 35
	end
	lookIn -= dt
	if lookIn <= 0 then
		lookIn = LOOK
		look()
	end
	if #queue > 0 then
		flush()
	end
end)
