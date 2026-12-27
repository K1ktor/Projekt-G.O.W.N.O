-- Keeps the labels over things readable (rules in Shared/WorldText): the "WorldLabel" billboards never cover each
-- other, only a handful is drawn at once, and their detail lines come up when the player is close.
-- Hiding works through MaxDistance: Enabled belongs to the scripts that own the label (disguises, locked pads...).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local WorldText = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("WorldText"))

local player = Players.LocalPlayer
local EVERY = 0.15 -- s
local OFF = 0.01 -- a MaxDistance nobody is inside of (0 would mean no limit)
local LIMIT = if UserInputService.TouchEnabled then 8 else 12 -- labels on the screen at once

type Entry = { Gui: BillboardGui, Max: number, Shown: boolean }
local entries: { [BillboardGui]: Entry } = {}

local function add(gui: Instance)
	if not gui:IsA("BillboardGui") or entries[gui] then
		return
	end
	-- a copy of a label (chaos minutes, streaming) can arrive while the original is hidden
	local max = gui:GetAttribute("FullDistance") or gui.MaxDistance
	gui:SetAttribute("FullDistance", max)
	entries[gui] = { Gui = gui, Max = max, Shown = false }
	gui.MaxDistance = OFF
end

local function dressLine(line: GuiObject, distance: number, newbie: boolean)
	local within = line:GetAttribute("ShowWithin")
	if within then
		local limit = if line.Visible then within * 1.15 else within
		line.Visible = distance <= limit and (newbie or not line:GetAttribute("NewbieOnly"))
	end
end

local function step()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local me = if root and root:IsA("BasePart") then root.Position else eye
	local newbie = (player:GetAttribute("Level") or 1) < WorldText.NewbieLevel

	local items = {}
	for gui, e in entries do
		local at = if gui.Enabled then WorldText.Anchor(gui) else nil
		local far = if at then (at - eye).Magnitude else math.huge
		if at and (e.Max <= 0 or far <= e.Max) then
			local distance = (at - me).Magnitude
			local near = false
			for _, d in gui:GetDescendants() do
				if d:IsA("GuiObject") and d:GetAttribute("ShowWithin") then
					dressLine(d, distance, newbie)
					near = near or d.Visible
				end
			end
			local rect = WorldText.ScreenRect(gui, camera, near)
			if rect then
				table.insert(items, {
					Entry = e, Rect = rect, Priority = gui:GetAttribute("Priority") or 0, Always = gui:GetAttribute("Always") == true,
					Distance = distance, Shown = e.Shown,
				})
			end
		end
	end
	local picked = WorldText.Pick(items, LIMIT)
	local show: { [Entry]: boolean } = {}
	for item in picked do
		show[item.Entry] = true
	end
	for gui, e in entries do
		local on = show[e] == true
		if on ~= e.Shown then
			e.Shown = on
			gui.MaxDistance = if on then e.Max else OFF
		end
	end
end

for _, gui in CollectionService:GetTagged(WorldText.Tag) do
	add(gui)
end
CollectionService:GetInstanceAddedSignal(WorldText.Tag):Connect(add)
CollectionService:GetInstanceRemovedSignal(WorldText.Tag):Connect(function(gui)
	entries[gui :: BillboardGui] = nil
end)

while true do
	step()
	task.wait(EVERY)
end
