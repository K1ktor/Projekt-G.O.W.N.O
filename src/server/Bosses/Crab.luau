-- KING CRABARAZZI: stands in the middle and can be hit all the time. Phones, camera flash and belly flop in a random order,
-- then his battery is empty and hits count double. Used by BossService, numbers in Config.Boss, rules in Shared/BossPlan.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Plan = require(ReplicatedStorage.Shared.BossPlan)
local B = Config.Boss

return function(fight: any): any
	local bag: { string } = {} -- attacks left until the battery is empty
	local nextAttack = 0
	local lowUntil = 0

	local function phones(now: number)
		local spots = {}
		fight.Each(function(_, at)
			table.insert(spots, Vector3.new(at.X, Plan.Floor, at.Z))
		end)
		-- not everybody is a target every time, the rest of the phones lands anywhere
		local wanted = Plan.PhoneCount(#spots, fight.Health() < B.RageBelow)
		while #spots > math.max(1, wanted - 2) do
			table.remove(spots, math.random(1, #spots))
		end
		while #spots < wanted do
			table.insert(spots, Plan.Around(math.random() * math.pi * 2, Plan.Body + 8 + math.random() * (Plan.Radius - Plan.Body - 14)))
		end
		fight.Send({ Kind = "Phones", At = now, Spots = spots })
		fight.Later(now + B.Phones.Warn, function()
			fight.Each(function(player, at)
				for _, spot in spots do
					if Plan.InCircle(at, spot) then
						fight.Knock(player, "📵 Dropped call! Get out of the red circles.")
						break
					end
				end
			end)
		end)
	end

	local function flash(now: number)
		local at = fight.RandomFighter()
		if not at then
			return
		end
		fight.Face(at)
		local yaw = Plan.YawTo(at)
		fight.Send({ Kind = "Flash", At = now, Dir = yaw })
		fight.Later(now + B.Flash.Warn, function()
			fight.Each(function(player, pos)
				if Plan.InFlash(pos, yaw) then
					fight.Knock(player, "📸 Caught in 4K! Run out of the camera's view.")
				end
			end)
		end)
	end

	local function flop(now: number)
		fight.Send({ Kind = "Flop", At = now })
		local landed = now + B.Flop.Warn
		fight.Later(landed, function()
			fight.Each(function(player, at)
				if Plan.Dist(at) < Plan.Body + 4 then
					fight.Knock(player, "🌊 Belly flop! Keep away from him when he jumps.")
				end
			end)
			-- the wave reaches everybody once
			local passed: { [Player]: boolean } = {}
			local function step()
				local t = fight.Game.now()
				local front = Plan.Wave(t - landed - fight.Lag)
				fight.Each(function(player, at)
					if not passed[player] and Plan.Dist(at) <= front then
						passed[player] = true
						if Plan.Dist(at) >= Plan.Body + 4 and Plan.WaveHits(at.Y - fight.Stand - Plan.Floor) then
							fight.Knock(player, "🌊 JUMP over the wave!")
						end
					end
				end)
				if t - landed - fight.Lag < Plan.WaveSeconds() then
					fight.Later(t, step)
				end
			end
			step()
		end)
	end

	local ATTACKS: { [string]: (number) -> () } = { Phones = phones, Flash = flash, Flop = flop }
	local LENGTH = { Phones = B.Phones.Warn, Flash = B.Flash.Warn, Flop = B.Flop.Warn + 1 }

	local function attack(now: number)
		local rage = fight.Health() < B.RageBelow
		if #bag == 0 then
			-- every attack once in a random order, then he is out of battery
			bag = { "Phones", "Flash", "Flop" }
			for i = #bag, 2, -1 do
				local j = math.random(1, i)
				bag[i], bag[j] = bag[j], bag[i]
			end
			table.insert(bag, 1, "Low")
		end
		local kind = table.remove(bag) :: string
		if kind == "Low" then
			lowUntil = now + B.LowSeconds
			fight.Send({ Kind = "Low", At = now, Ends = lowUntil })
			nextAttack = lowUntil + B.RageGap
			return
		end
		ATTACKS[kind](now)
		nextAttack = now + (LENGTH :: any)[kind] + (if rage then B.RageGap else B.AttackGap)
		if rage then
			local again = (B :: any)[kind].Again
			fight.Later(now + again, function()
				ATTACKS[kind](fight.Game.now())
			end)
			nextAttack += again
		end
	end

	return {
		Id = "crab", Icon = "🦀", Name = B.Name, News = "boss",
		Body = Plan.Body, BodyHeight = Plan.BodyHeight, Segments = Plan.Segments,
		HealthPerPlayer = B.HealthPerPlayer, ShareUnit = B.HealthPerPlayer, RageBelow = B.RageBelow, FightSeconds = B.FightSeconds,
		GoneText = "got his photos and ran away. Get him next time!",
		Reset = function()
			bag, lowUntil = {}, 0
		end,
		Begin = function(now: number)
			nextAttack = now + 2.5
		end,
		Step = function(now: number)
			if now >= nextAttack then
				attack(now)
			end
		end,
		Hit = function(_, value: number, now: number): (number, number)
			if now < lowUntil then
				value *= B.LowMult
			end
			return value, value
		end,
	}
end
