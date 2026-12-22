-- ShowroomTests: client side of the test drops in the showroom (stands: Showroom.server, buildTests).
-- Prompts with the attribute ShowroomTest: "gacha" plays UI/GachaScene, "tradeup" opens the trade-up test.
-- Both run only on this client and never change the player's data.
local ProximityPromptService = game:GetService("ProximityPromptService")

local GachaScene = require(script.Parent.GachaScene)
local TradeUp = require(script.Parent.TradeUp)

local ShowroomTests = {}

function ShowroomTests.Init(ctx: any)
	-- on the client this fires only for the local player
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt)
		local kind = prompt:GetAttribute("ShowroomTest")
		if kind == nil or ctx.IsOpeningCrate and ctx.IsOpeningCrate() then
			return
		end
		if kind == "gacha" then
			GachaScene.Play(tostring(prompt:GetAttribute("Influencer")))
		elseif kind == "tradeup" then
			TradeUp.OpenTest()
		end
	end)
end

return ShowroomTests
