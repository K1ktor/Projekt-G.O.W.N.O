-- Hides the "Steal" prompt on your own influencers and owner-only prompts from everybody else (server also refuses them).
local Players = game:GetService("Players")
local localPlayer = Players.LocalPlayer

local function ownerOf(prompt: ProximityPrompt): number?
	local node: Instance? = prompt.Parent
	while node and node ~= workspace do
		local owner = node:GetAttribute("OwnerUserId")
		if owner ~= nil then
			return tonumber(owner)
		end
		node = node.Parent
	end
	return nil
end

local OWNER_ONLY = { DrivePrompt = true, TakePrompt = true, FusePromptA = true, FusePromptB = true, LeverPrompt = true }

local function handle(inst: Instance)
	if inst:IsA("ProximityPrompt") and OWNER_ONLY[inst.Name] then
		task.defer(function()
			if inst.Parent and ownerOf(inst) ~= localPlayer.UserId then
				inst.Enabled = false
				inst:GetPropertyChangedSignal("Enabled"):Connect(function()
					if inst.Enabled then
						inst.Enabled = false
					end
				end)
			end
		end)
	elseif inst:IsA("ProximityPrompt") and inst.Name == "StealPrompt" then
		task.defer(function()
			if inst.Parent and ownerOf(inst) == localPlayer.UserId then
				inst.Enabled = false
			end
		end)
	end
end

for _, d in workspace:GetDescendants() do
	handle(d)
end
workspace.DescendantAdded:Connect(handle)
