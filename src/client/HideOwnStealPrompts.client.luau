-- Hides the "Steal" prompt on your own influencers and those of your crew, and owner-only prompts from everybody else
-- (the server also refuses them).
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

local OWNER_ONLY = { DrivePrompt = true, TakePrompt = true, FusePromptA = true, FusePromptB = true, LeverPrompt = true, FlexBuy = true, FlexMoon = true, FlexLaunch = true }
local stealPrompts: { [ProximityPrompt]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function refreshSteal(prompt: ProximityPrompt)
	local owner = ownerOf(prompt)
	local crew = localPlayer:GetAttribute("CrewId")
	local other = owner and Players:GetPlayerByUserId(owner)
	local mate = crew ~= nil and other ~= nil and other:GetAttribute("CrewId") == crew
	prompt.Enabled = owner ~= localPlayer.UserId and not mate
end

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
			if inst.Parent then
				stealPrompts[inst] = true
				refreshSteal(inst)
			end
		end)
	end
end

-- somebody joined or left a crew
local function watch(p: Player)
	p:GetAttributeChangedSignal("CrewId"):Connect(function()
		for prompt in stealPrompts do
			if prompt.Parent then
				refreshSteal(prompt)
			end
		end
	end)
end
for _, p in Players:GetPlayers() do
	watch(p)
end
Players.PlayerAdded:Connect(watch)

for _, d in workspace:GetDescendants() do
	handle(d)
end
workspace.DescendantAdded:Connect(handle)
