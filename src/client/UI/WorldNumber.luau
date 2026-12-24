-- WorldNumber: "You got #15 in the world!" after a pull (WorldCountService). Waits until the crate scene is over.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Theme = require(script.Parent.Theme)

local WorldNumber = {}

function WorldNumber.Init(ctx: any)
	Remotes.Event("WorldNumber").OnClientEvent:Connect(function(id: any, number: any)
		local inf = Config.Influencers[id]
		if not inf or type(number) ~= "number" then
			return
		end
		while ctx.IsOpeningCrate and ctx.IsOpeningCrate() do
			task.wait(0.5)
		end
		local text = if number == 1
			then string.format("🌍 You got the FIRST %s in the WORLD!", inf.Name)
			else string.format("🌍 Your %s is #%s in the world!", inf.Name, (string.gsub(string.reverse(string.gsub(string.reverse(tostring(number)), "(%d%d%d)", "%1,")), "^,", "")))
		ctx.Toast(text, Theme.RarityColor(inf.Rarity), if number <= Config.WorldCount.TellBelow then 7 else 5)
	end)
end

return WorldNumber
