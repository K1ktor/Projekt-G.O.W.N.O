-- Offers: which Robux offer pops up and when. Pure rules, no UI (the window is UI/OfferPromo).
-- One schedule for everything that pops up by itself, so two sales windows never come back to back:
--   * the Battle Pass window once per visit, PASS_AT s after joining (UI/PassPromo)
--   * then one offer about every 10 minutes, each offer once before any comes back
-- An offer is skipped when it can't be bought (Id 0 outside Studio, PaidRandomOff), is owned, or already runs.
local Config = require(script.Parent.Config)

local Offers = {}

Offers.PassAt = 300 -- s after joining
Offers.FirstAt = 600 -- first ordinary offer when there was no Battle Pass window before it
Offers.GapMin, Offers.GapMax = 540, 660 -- s between two windows

export type Offer = { Key: string, Kind: "Pass" | "Product", Icon: string, Head: string, Lines: { string } }
-- State = { Snapshot, Now (server time), Studio, RandomOff, LuckEventUntil, MegaLuckUntil, PassPromo (it can be shown) }
export type State = { [string]: any }

-- {now} {x2} {cash} are filled by Offers.Lines with the player's real numbers
Offers.List = {
	{ Key = "VIP", Kind = "Pass", Icon = "👑", Head = "BECOME A VIP", Lines = { "x1.5 income", "Crates at your base open 25% faster", "Buy once, keep it FOREVER" } },
	{ Key = "DoubleCash", Kind = "Pass", Icon = "💸", Head = "DOUBLE EVERYTHING YOU EARN", Lines = { "You make {now}/s now", "With x2 Cash: {x2}/s", "Buy once, keep it FOREVER" } },
	{ Key = "Luck", Kind = "Pass", Icon = "🍀", Head = "GET LUCKY", Lines = { "x2 luck in every crate", "Works together with potions", "Buy once, keep it FOREVER" } },
	{ Key = "ExtraSlots", Kind = "Pass", Icon = "🎬", Head = "MORE ROOM FOR INFLUENCERS", Lines = { "5 more influencers earning cash", "Buy once, keep it FOREVER" } },
	{ Key = "AutoCollect", Kind = "Pass", Icon = "🤖", Head = "NEVER COLLECT AGAIN", Lines = { "Cash goes straight to your wallet", "Buy once, keep it FOREVER" } },
	{ Key = "RocketCar", Kind = "Pass", Icon = "🚀", Head = "FASTEST CAR IN THE GAME", Lines = { "Leave everybody behind", "Carries 4 crates at once", "Buy once, keep it FOREVER" } },
	{ Key = "BanHammer", Kind = "Pass", Icon = "🔨", Head = "SEND THEM FLYING", Lines = { "Knocks back everybody around you", "Buy once, keep it FOREVER" } },
	{ Key = "TowerSpeed", Kind = "Pass", Icon = "⏩", Head = "SPEED UP YOUR FAME TOWER", Lines = { "5x and 10x speed buttons", "Buy once, keep it FOREVER" } },
	{ Key = "TurboOpCrate", Kind = "Product", Icon = "⚡", Head = "THE BEST CRATE THERE IS", Lines = { "Always with a mutation", "Opens right away" } },
	{ Key = "TurboCrate", Kind = "Product", Icon = "🚀", Head = "GODLY OR SECRET, NOTHING ELSE", Lines = { "Always with a mutation", "Opens right away" } },
	{ Key = "ViralCrate", Kind = "Product", Icon = "⭐", Head = "LEGENDARY OR BETTER", Lines = { "Always with a mutation", "Opens right away" } },
	{ Key = "LuckPotion", Kind = "Product", Icon = "🧪", Head = "OPENING CRATES SOON?", Lines = { "x2 luck for 15 minutes", "Works together with every other luck" } },
	{ Key = "CashSmall", Kind = "Product", Icon = "💵", Head = "CASH RIGHT NOW", Lines = { "{cash} straight to your wallet", "Spend it on anything you want" } },
	{ Key = "CashLarge", Kind = "Product", Icon = "💰", Head = "A BIG PILE OF CASH", Lines = { "{cash} straight to your wallet", "Spend it on anything you want" } },
	{ Key = "Shield", Kind = "Product", Icon = "🛡️", Head = "PROTECT YOUR BASE", Lines = { "Nobody can steal from you", "Lasts 15 minutes" } },
	{ Key = "ViralHour", Kind = "Product", Icon = "🔥", Head = "BE THE SERVER HERO", Lines = { "x2 cash for EVERYONE here", "Lasts 10 minutes", "The whole server sees your name" } },
	{ Key = "ServerLuck", Kind = "Product", Icon = "🍀", Head = "LUCK FOR THE WHOLE SERVER", Lines = { "x2 luck for EVERYONE here", "Lasts 10 minutes", "The whole server sees your name" } },
	{ Key = "ServerBar", Kind = "Product", Icon = "🍀", Head = "START MEGA LUCK", Lines = { "x5 luck for EVERYONE here", "Lasts 5 minutes", "The whole server sees your name" } },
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
	local def = Offers.Def(o)
	local values = {
		now = "$" .. Config.FormatNumber(ips),
		x2 = "$" .. Config.FormatNumber(ips * 2),
		cash = if def.Kind == "CashScaled" then "$" .. Config.FormatNumber(Offers.CashAmount(def, snapshot)) else "",
	}
	local out = {}
	for i, line in o.Lines do
		out[i] = (string.gsub(line, "{(%w+)}", values))
	end
	return out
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
		if st.PassPromo and not self.PassDone then
			return "Pass"
		end
		local learning = type(s.Tutorial) == "table" and s.Tutorial.Id ~= nil and s.ObjectiveHidden ~= true
		if t < Offers.FirstAt or learning then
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
