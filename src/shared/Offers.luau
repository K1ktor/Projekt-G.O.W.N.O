-- Offers: which Robux offer pops up and when. Pure rules, no UI (the window is UI/OfferPromo).
-- One schedule for everything that pops up by itself, so two sales windows never come back to back:
--   * the Battle Pass window once per visit, PASS_AT s after joining (UI/PassPromo)
--   * then one offer about every 10 minutes, each offer once before any comes back
-- Nothing is sold in the tutorial and in the first NewPlayerFor seconds of a new player.
-- An offer is skipped when it can't be bought (Id 0 outside Studio, PaidRandomOff), is owned, or already runs.
local Config = require(script.Parent.Config)

local Offers = {}

Offers.PassAt = 300 -- s after joining
Offers.FirstAt = 600 -- first ordinary offer when there was no Battle Pass window before it
Offers.NewPlayerFor = 900 -- s since the very first join without any sales window
Offers.GapMin, Offers.GapMax = 540, 660 -- s between two windows

export type Offer = { Key: string, Kind: "Pass" | "Product", Image: string, Color: Color3, Hero: string, Fx: { string }, Head: string, Lines: { string } }
-- State = { Snapshot, Now (server time), Studio, RandomOff, LuckEventUntil, MegaLuckUntil, PassPromo (it can be shown) }
export type State = { [string]: any }

-- Hero = the big shout in the window; Image / Fx = names of the icon pack (Fx floats in the background).
-- {now} {x2} {cash} are filled with the player's real numbers (Offers.Lines, Offers.HeroCount)
Offers.List = {
	{ Key = "VIP", Kind = "Pass", Image = "Crown", Color = Color3.fromRGB(255, 160, 20), Hero = "+50% CASH", Fx = { "Crown", "Star" }, Head = "BECOME A VIP", Lines = { "Everything you earn: x1.5", "Crates at your base open 25% faster", "+2 loot slots in every Viral Run" } },
	{ Key = "DoubleCash", Kind = "Pass", Image = "CashStack", Color = Color3.fromRGB(30, 180, 80), Hero = "{x2}/s", Fx = { "Cash", "Coin", "CashStack" }, Head = "DOUBLE EVERYTHING YOU EARN", Lines = { "You make {now}/s now", "Works together with VIP", "Buy once, keep it FOREVER" } },
	{ Key = "Luck", Kind = "Pass", Image = "Clover", Color = Color3.fromRGB(40, 180, 60), Hero = "x2 LUCK", Fx = { "Clover", "Star" }, Head = "GET LUCKY", Lines = { "Rarer influencers in every crate", "Works together with potions", "Buy once, keep it FOREVER" } },
	{ Key = "ExtraSlots", Kind = "Pass", Image = "Upgrade", Color = Color3.fromRGB(235, 60, 160), Hero = "+5 SLOTS", Fx = { "Star", "Upgrade" }, Head = "MORE ROOM FOR INFLUENCERS", Lines = { "5 more influencers in your base", "More of them earning cash", "Buy once, keep it FOREVER" } },
	{ Key = "AutoCollect", Kind = "Pass", Image = "Coin", Color = Color3.fromRGB(30, 150, 235), Hero = "100% AUTO", Fx = { "Coin", "Cash" }, Head = "NEVER COLLECT AGAIN", Lines = { "Cash goes straight to your wallet", "No more running to the collector", "Buy once, keep it FOREVER" } },
	{ Key = "RocketCar", Kind = "Pass", Image = "Rocket", Color = Color3.fromRGB(235, 40, 170), Hero = "TOP SPEED", Fx = { "Rocket", "Lightning", "Fire" }, Head = "FASTEST CAR IN THE GAME", Lines = { "Leave everybody behind", "Carries 4 crates at once", "Buy once, keep it FOREVER" } },
	{ Key = "BanHammer", Kind = "Pass", Image = "Hammer", Color = Color3.fromRGB(225, 50, 60), Hero = "BONK!", Fx = { "Hammer", "Lightning" }, Head = "SEND THEM FLYING", Lines = { "Knocks back everybody around you", "Great against thieves", "Buy once, keep it FOREVER" } },
	{ Key = "TowerSpeed", Kind = "Pass", Image = "Lightning", Color = Color3.fromRGB(125, 70, 240), Hero = "10x SPEED", Fx = { "Lightning", "Star" }, Head = "SPEED UP YOUR FAME TOWER", Lines = { "5x and 10x speed buttons", "Climb your tower much faster", "Buy once, keep it FOREVER" } },
	{ Key = "TurboOpCrate", Kind = "Product", Image = "Lightning", Color = Color3.fromRGB(230, 20, 90), Hero = "100% SECRET", Fx = { "Lightning", "Star", "Crate" }, Head = "THE BEST CRATE THERE IS", Lines = { "Always with a mutation", "Opens right away" } },
	{ Key = "TurboCrate", Kind = "Product", Image = "Rocket", Color = Color3.fromRGB(245, 95, 20), Hero = "GODLY OR SECRET", Fx = { "Rocket", "Fire", "Crate" }, Head = "FULL SPEED TO THE TOP", Lines = { "Always with a mutation", "Opens right away" } },
	{ Key = "ViralCrate", Kind = "Product", Image = "Star", Color = Color3.fromRGB(240, 165, 10), Hero = "LEGENDARY+", Fx = { "Star", "Fire", "Crate" }, Head = "GO VIRAL TODAY", Lines = { "Always with a mutation", "Opens right away" } },
	{ Key = "LuckPotion", Kind = "Product", Image = "Potion", Color = Color3.fromRGB(160, 60, 230), Hero = "15 MINUTES", Fx = { "Potion", "Clover" }, Head = "OPENING CRATES SOON?", Lines = { "x2 luck in every crate you open", "Works together with every other luck" } },
	{ Key = "CashSmall", Kind = "Product", Image = "Cash", Color = Color3.fromRGB(30, 180, 80), Hero = "{cash}", Fx = { "Cash", "Coin" }, Head = "CASH RIGHT NOW", Lines = { "Straight to your wallet", "Spend it on anything" } },
	{ Key = "CashLarge", Kind = "Product", Image = "Coin", Color = Color3.fromRGB(20, 170, 90), Hero = "{cash}", Fx = { "Coin", "Cash", "CashStack" }, Head = "A BIG PILE OF CASH", Lines = { "Straight to your wallet", "Spend it on anything" } },
	{ Key = "Shield", Kind = "Product", Image = "Shield", Color = Color3.fromRGB(40, 120, 245), Hero = "15 MIN SAFE", Fx = { "Shield", "Lock" }, Head = "PROTECT YOUR BASE", Lines = { "Nobody can steal from you", "Go out and explore without worries" } },
	{ Key = "ViralHour", Kind = "Product", Image = "Fire", Color = Color3.fromRGB(240, 80, 20), Hero = "x2 CASH", Fx = { "Fire", "Cash", "Coin" }, Head = "BE THE SERVER HERO", Lines = { "For EVERYONE on this server", "Lasts 10 minutes", "The whole server sees your name" } },
	{ Key = "ServerLuck", Kind = "Product", Image = "Clover", Color = Color3.fromRGB(30, 175, 95), Hero = "x2 LUCK", Fx = { "Clover", "Star" }, Head = "LUCK FOR THE WHOLE SERVER", Lines = { "For EVERYONE on this server", "Lasts 10 minutes", "The whole server sees your name" } },
	{ Key = "ServerBar", Kind = "Product", Image = "Clover", Color = Color3.fromRGB(20, 170, 150), Hero = "x5 LUCK", Fx = { "Clover", "Star", "Lightning" }, Head = "START MEGA LUCK", Lines = { "For EVERYONE on this server", "Lasts 5 minutes", "The whole server sees your name" } },
} :: { Offer }

function Offers.Def(o: Offer): any
	return if o.Kind == "Pass" then Config.GamePasses[o.Key] else Config.Products[o.Key]
end

-- Can this product be sold to this player at all?
function Offers.Sellable(def: any, st: State): boolean
	return def ~= nil and (def.Id > 0 or st.Studio == true) and not (def.PaidRandom and st.RandomOff)
end

-- Normal income, without the x5 of a worn crown: that is what the server pays cash packs from.
local function income(snapshot: any): number
	return tonumber(snapshot and (snapshot.BaseIncome or snapshot.IncomePerSecond)) or 0
end

function Offers.CashAmount(def: any, snapshot: any): number
	return math.floor(math.max(def.Min or 0, income(snapshot) * (def.Seconds or 0)))
end

function Offers.Lines(o: Offer, snapshot: any): { string }
	local ips = income(snapshot)
	local values = {
		now = "$" .. Config.FormatNumber(ips),
	}
	local out = {}
	for i, line in o.Lines do
		out[i] = (string.gsub(line, "{(%w+)}", values))
	end
	return out
end

-- The number in a Hero that counts up: from, to. nil = the Hero is plain text.
function Offers.HeroCount(o: Offer, snapshot: any): (number?, number?)
	if string.find(o.Hero, "{x2}", 1, true) then
		return income(snapshot), income(snapshot) * 2
	elseif string.find(o.Hero, "{cash}", 1, true) then
		return 0, Offers.CashAmount(Offers.Def(o), snapshot)
	end
	return nil, nil
end

function Offers.CanOffer(o: Offer, st: State): boolean
	local s = st.Snapshot
	if type(s) ~= "table" or not Offers.Sellable(Offers.Def(o), st) then
		return false
	end
	if o.Kind == "Pass" and type(s.Passes) == "table" and s.Passes[o.Key] then
		return false
	end
	local function over(t: any): boolean
		return (tonumber(t) or 0) <= st.Now
	end
	if o.Key == "DoubleCash" then
		return income(s) > 0
	elseif o.Key == "TowerSpeed" then
		return type(s.Base) == "table" and (tonumber(s.Base.fametower) or 0) > 0
	elseif o.Key == "LuckPotion" then
		return over(s.LuckPotionUntil)
	elseif o.Key == "Shield" then
		return over(s.ShieldUntil)
	elseif o.Key == "ViralHour" then
		return over(s.ServerBoostUntil)
	elseif o.Key == "ServerLuck" then
		return over(st.LuckEventUntil)
	elseif o.Key == "ServerBar" then
		return over(st.MegaLuckUntil)
	end
	return true
end

----------------------------------------------------------------------
-- Schedule of one visit. Times are seconds since joining.
----------------------------------------------------------------------
function Offers.NewSchedule(rng: any)
	local self = { NextAt = Offers.PassAt, PassDone = false, Bag = {} :: { Offer }, LastKey = nil :: string? }

	-- What to show now: "Pass" (the Battle Pass window), an offer, or nil = nothing yet. Changes nothing.
	function self.Pick(t: number, st: State): any
		local s = st.Snapshot
		if t < self.NextAt or type(s) ~= "table" then
			return nil
		end
		local learning = type(s.Tutorial) == "table" and s.Tutorial.Id ~= nil and s.ObjectiveHidden ~= true
		if learning or st.Now - (tonumber(s.FirstJoin) or 0) < Offers.NewPlayerFor then
			return nil
		end
		if st.PassPromo and not self.PassDone then
			return "Pass"
		end
		if t < Offers.FirstAt then
			return nil
		end
		for _ = 1, 2 do
			for _, o in self.Bag do
				if o.Key ~= self.LastKey and Offers.CanOffer(o, st) then
					return o
				end
			end
			-- everything that fits was shown: a new round in a new order
			self.Bag = table.clone(Offers.List)
			for i = #self.Bag, 2, -1 do
				local j = rng:NextInteger(1, i)
				self.Bag[i], self.Bag[j] = self.Bag[j], self.Bag[i]
			end
		end
		return nil
	end

	-- A sales window was on screen until t (what = the Pick result, nil = one from somewhere else, e.g. Viral Run).
	function self.Shown(t: number, what: any)
		self.NextAt = math.max(self.NextAt, t + rng:NextInteger(Offers.GapMin, Offers.GapMax))
		if what == "Pass" then
			self.PassDone = true
		elseif what then
			self.LastKey = what.Key
			local i = table.find(self.Bag, what)
			if i then
				table.remove(self.Bag, i)
			end
		end
	end

	return self
end

return Offers
