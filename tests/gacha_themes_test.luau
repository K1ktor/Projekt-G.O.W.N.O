-- Gacha animation of every crate (src/client/UI/GachaThemes). Run from the repo root with Lune:
--   lune run tests/gacha_themes_test            all crates
--   lune run tests/gacha_themes_test gold neon  only these
-- Checks: every crate has its own animation that runs without errors; the camera starts where the hammer room leaves it,
-- never jumps and never sits inside a solid part; nothing of the theme stands in front of the influencer at the end;
-- the parts stay within the budget and the sounds exist.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local failed = 0
local told: { [string]: boolean } = {}
local function check(ok: any, theme: string, what: string, detail: string?)
	if not ok then
		failed += 1
		if not told[theme .. what] then -- once per kind, the first frame says enough
			told[theme .. what] = true
			print(string.format("FAIL %s: %s %s", theme, what, detail or ""))
		end
	end
end

-- anything you ask of it exists and does nothing
local function dummy(): any
	local d
	d = setmetatable({}, {
		__index = function()
			return d
		end,
		__newindex = function() end,
		__call = function()
			return d
		end,
		__iter = function()
			return next, {}
		end,
	})
	return d
end

local env: any
local cache: { [string]: any } = {}
local function node(path: string): any
	return setmetatable({ __path = path }, {
		__index = function(_, k)
			if k == "Parent" then
				return node((path:gsub("/[^/]+$", "")))
			elseif k == "FindFirstChild" or k == "WaitForChild" then
				return function(_, n)
					return node(path .. "/" .. n)
				end
			end
			return node(path .. "/" .. k)
		end,
	})
end
local function req(n: any): any
	local p = n.__path
	if cache[p] == nil then
		local e = table.clone(env)
		e.script = node(p)
		cache[p] = luau.load(fs.readFile(p .. ".luau"), { debugName = p, environment = e, injectGlobals = true })()
	end
	return cache[p]
end
env = {}
for k, v in roblox :: any do
	env[k] = v
end
env.CFrame = setmetatable({
	identity = roblox.CFrame.new(),
	lookAt = function(p, q)
		local l = (q - p).Unit
		local r = l:Cross(roblox.Vector3.new(0, 1, 0)).Unit
		return roblox.CFrame.fromMatrix(p, r, r:Cross(l), -l)
	end,
}, { __index = roblox.CFrame })
local shared = node("src/shared")
env.game = {
	GetService = function(_, name)
		return if name == "ReplicatedStorage" then { Shared = shared, WaitForChild = function() return shared end } else dummy()
	end,
}
env.require = req
env.warn = print
cache["src/client/UI/Theme"] = { IsTouch = function() return true end }
cache["src/shared/Sounds"] = dummy()

local Config = req(node("src/shared/Config"))
local Scene = req(node("src/client/UI/GachaScene"))
local T = Scene.Times
local soundSource = fs.readFile("src/shared/Sounds.luau")
local V = roblox.Vector3
local MAX_PARTS = 750

local crates = {}
for _, id in process.args do
	table.insert(crates, id)
end
if #crates == 0 then
	for _, crate in Config.CrateList do
		table.insert(crates, crate.Id)
	end
	table.insert(crates, "wheel") -- not a crate: the trade-up wheel of fortune (UI/TradeUpWheel) has its own animation too
end

local function finite(v: any): boolean
	return v == v and math.abs(v) < 1e6
end

local frames = 0
for _, crateId in crates do
	local theme = Scene.ThemeFor(crateId)
	check(theme, crateId, "has no animation of its own")
	if not theme then
		continue
	end
	for _, s in theme.Sounds or {} do
		check(s[1] >= T.LAUNCH and s[1] < T.IMPACT, crateId, "sound outside of the flight", tostring(s[2]))
		check(soundSource:find("\n\t" .. s[2] .. " = {"), crateId, "unknown sound", tostring(s[2]))
	end
	-- the rarest influencer this crate can give, and one of the biggest as the worst case for the last shot
	local best, bestOrder = nil, 0
	for name, odds in if crateId == "wheel" then Config.Crates.gold.Odds else Config.Crates[crateId].Odds do
		local pool = Config.CratePool(if crateId == "wheel" then "gold" else crateId, name)
		if odds > 0 and #pool > 0 and Config.Rarities[name].Order > bestOrder then
			best, bestOrder = pool[1].Id, Config.Rarities[name].Order
		end
	end
	for run, setup in { { best, 1.78 }, { best, 0.5 }, { "case_uh", 1.78 } } do
		local id, aspect = setup[1], setup[2]
		local origin = roblox.CFrame.new(-9000, 1600.6, -9000)
		local from = env.CFrame.lookAt((origin * roblox.CFrame.new(-1.2, 6, -16)).Position, (origin * roblox.CFrame.new(-1.2, 5, 0)).Position)
		if theme.HostCam then -- a host without a room of its own starts where its theme says
			from = origin * theme.HostCam
		end
		local st = Scene.NewStage(id, roblox.Instance.new("ScreenGui"), {
			Crate = crateId,
			Origin = origin,
			Cam = from,
			Fov = 50,
			Words = {},
			Wheel = if crateId == "wheel" then { Count = 9, Index = 4, Angle = 77, Known = { true, false, true } } else nil,
			Info = { Stars = 1, MaxStars = 5, Stickers = {}, Income = "+$1/s" },
		})
		for _, d in st.Folder:GetDescendants() do
			check(not d:IsA("SurfaceGui") or d.MaxDistance == 0, crateId, "light or sky that stops drawing far away")
		end
		local own, count = {}, 0
		for _, p in st.ThemeFolder:GetDescendants() do
			if p:IsA("BasePart") then
				count += 1
				table.insert(own, p)
			end
		end
		check(count <= MAX_PARTS, crateId, "too many parts", tostring(count))
		check(count >= 30, crateId, "almost nothing of its own", tostring(count))
		local last, lastStep = from, 0
		for t = if run == 3 then T.REVEAL + 1 else T.CHARGE, if run == 3 then 14 else 15, 1 / 30 do
			frames += 1
			local cam, fov = st:Update(t, aspect)
			local when = string.format("at %.2f (aspect %.2f)", t, aspect)
			check(finite(cam.X) and finite(cam.LookVector.X) and fov > 20 and fov < 100, crateId, "bad camera", when)
			if t < T.IMPACT then
				local step = (cam.Position - last.Position).Magnitude
				-- fast is fine, a sudden change of speed is a cut
				check(math.abs(step - lastStep) < 5, crateId, "camera jumps", string.format("%.1f studs %s", step, when))
				check(t < T.CHARGE + 1.3 or cam.LookVector:Dot(last.LookVector) > 0.9, crateId, "camera snaps to another direction", when)
				last, lastStep = cam, step
			end
			local chest = (origin * roblox.CFrame.new(0, st.FigSize.Y * 0.6, 0)).Position
			for _, p in if frames % 3 == 0 then own else {} do
				if p.Transparency < 1 then
					local s = p.Size
					check(finite(p.CFrame.X) and s.X > 0 and s.Y > 0 and s.Z > 0 and math.max(s.X, s.Y, s.Z) <= 2048, crateId, "bad part " .. p.Name, when)
					if p.Transparency < 0.5 then
						local v = p.CFrame:PointToObjectSpace(cam.Position)
						local pad = 0.2
						local inside
						if p.ClassName == "Part" and p.Shape.Name == "Ball" or p:FindFirstChildOfClass("SpecialMesh") then
							inside = (v / V.new(s.X / 2 + pad, s.Y / 2 + pad, s.Z / 2 + pad)).Magnitude < 1
						elseif p.ClassName == "Part" and p.Shape.Name == "Cylinder" then
							inside = math.abs(v.X) < s.X / 2 + pad and math.sqrt(v.Y ^ 2 + v.Z ^ 2) < s.Y / 2 + pad
						else
							inside = math.abs(v.X) < s.X / 2 + pad and math.abs(v.Y) < s.Y / 2 + pad and math.abs(v.Z) < s.Z / 2 + pad
						end
						check(not inside, crateId, "camera inside " .. p.Name, when)
						if t >= T.REVEAL + 1 then
							-- does the line from the camera to the chest go through it?
							for k = 1, 9 do
								local w = p.CFrame:PointToObjectSpace(cam.Position:Lerp(chest, k / 10))
								check(math.abs(w.X) > s.X / 2 or math.abs(w.Y) > s.Y / 2 or math.abs(w.Z) > s.Z / 2, crateId, p.Name .. " stands in front of the influencer", when)
							end
						end
					end
				end
			end
			check(not st.ThemeError, crateId, "broke", tostring(st.ThemeError))
			if st.ThemeError then
				break
			end
		end
		if st.ThemeError then
			break
		end
	end
end
print(string.format("gacha themes: %d crates, %d frames checked, %d failed", #crates, frames, failed))
if failed > 0 then
	process.exit(1)
end
