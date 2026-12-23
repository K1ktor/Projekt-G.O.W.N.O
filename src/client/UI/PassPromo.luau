-- PassPromo: the window that shows the Battle Pass and its limited influencer, once per visit.
-- UI/OfferPromo decides when it opens (5 minutes after joining, at a calm moment).
-- Never shown to: Premium owners, players who may not buy random items (PaidRandomOff), when no season is
-- running or when the pass has no product Id yet.
-- ctx.ShowPassPromo() opens it at once (dev console).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Pass = require(Shared:WaitForChild("BattlePass"))
local Theme = require(script.Parent.Theme)
local BattlePass = require(script.Parent.BattlePass)
local PromoCard = require(script.Parent.PromoCard)

local PassPromo = {}

local ctx: any

function PassPromo.Show()
	local season = Pass.Current(BattlePass.Now())
	if not season then
		return
	end
	local inf = Config.Influencers[season.Limited]
	PromoCard.Open({
		Name = "PassPromo",
		Gui = ctx.Gui,
		Color = season.Color,
		Head = "ONLY IN THE BATTLE PASS",
		Title = inf.Name,
		Hero = "%s/s",
		Count = { From = 0, To = inf.Income, Format = Theme.Money },
		Rows = {
			-- say plainly that it is a reward to play for, not something you get right after paying
			string.format("Get PREMIUM and reach level %d", Pass.MaxLevel),
			"Yours FOREVER, even after a REBIRTH",
			"Nobody can steal it",
		},
		Badge = "LIMITED!",
		Picture = function(parent, alive)
			BattlePass.InfluencerView(parent, inf, UDim2.new(), UDim2.fromScale(1, 1), alive)
		end,
		Fx = { "Crown", "Star", "Fire" },
		Buy = { Text = "PREMIUM " .. BattlePass.Price("BattlePass"), Callback = function()
			ctx.Fire("PromptPurchase", "Product", "BattlePass")
		end },
		Other = { Text = "SEE REWARDS", Callback = function()
			ctx.OpenPanel("BattlePass")
		end },
	})
end

-- Is there something to sell to this player? When it opens is up to UI/OfferPromo.
function PassPromo.CanShow(): boolean
	local st = type(ctx.Snapshot) == "table" and ctx.Snapshot.BattlePass
	return type(st) == "table"
		and st.Premium ~= true
		and Pass.Current(BattlePass.Now()) ~= nil
		and Players.LocalPlayer:GetAttribute("PaidRandomOff") ~= true
		and (Config.Products.BattlePass.Id > 0 or RunService:IsStudio())
end

function PassPromo.Init(c: any)
	ctx = c
	ctx.ShowPassPromo = PassPromo.Show
end

return PassPromo
