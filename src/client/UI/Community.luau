-- Community: Roblox's own "join the community" window, opened by the chest next to the spawn (CommunityService).
-- The server checks the membership by itself when the window closes.
local GroupService = game:GetService("GroupService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local Theme = require(script.Parent.Theme)

local Community = {}

function Community.Init(ctx: any)
	local open = false
	Remotes.Event("CommunityPrompt").OnClientEvent:Connect(function(groupId: any)
		if open or type(groupId) ~= "number" then
			return
		end
		open = true
		local ok, status = pcall(function()
			return GroupService:PromptJoinAsync(groupId)
		end)
		open = false
		if not ok then
			ctx.Toast("Couldn't open the community window. Try again later!", Theme.Colors.Red)
		elseif status == Enum.GroupMembershipStatus.Joined or status == Enum.GroupMembershipStatus.AlreadyMember then
			ctx.Fire("CommunityClaim")
		elseif status == Enum.GroupMembershipStatus.JoinRequestPending then
			ctx.Toast("Request sent! Open the chest again when you are accepted.", Theme.Colors.Yellow)
		end
	end)
end

return Community
