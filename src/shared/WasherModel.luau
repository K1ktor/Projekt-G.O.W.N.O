-- WasherModel: BARON SPINCYCLE, a posh giant washing machine with a moustache, a monocle and a taste for old socks.
-- Built and moved by every client (client/Bosses/Washer) with Shared/BossRig. Ground at Y = 0, front = -Z, about 50 tall.
-- Animate(now, info) -> root offset, joints, how far the door is open 0..1
local BossRig = require(script.Parent.BossRig)

local WasherModel = {}

export type Info = { Phase: string, StartAt: number, Attack: any?, Rage: boolean, OpenUntil: number, OpenAt: number, AteAt: number, Drop: number }

local rgb = Color3.fromRGB
local SHELL, SHELL2, MINT, CHROME = rgb(240, 244, 250), rgb(204, 214, 230), rgb(80, 214, 190), rgb(190, 200, 220)
local INK, WHITE, GOLD, RED = rgb(26, 22, 38), rgb(255, 255, 255), rgb(255, 205, 60), rgb(235, 60, 80)
local GINGER, YELLOW, GLASS, HOSE = rgb(226, 112, 40), rgb(255, 214, 50), rgb(120, 205, 255), rgb(120, 130, 156)

local PIVOTS: { [string]: Vector3 } = {
	Body = Vector3.new(0, 4, 0),
	Door = Vector3.new(-10, 17.5, -11.5),
	Drum = Vector3.new(0, 17.5, -11),
	Eyes = Vector3.new(0, 32, -12),
	Brow = Vector3.new(0, 36, -12.5),
	Stache = Vector3.new(0, 28.6, -12),
	Hat = Vector3.new(0, 39, 4),
	ArmL = Vector3.new(-13, 22, 0),
	ArmR = Vector3.new(13, 22, 0),
	LegL = Vector3.new(-7, 6, 0),
	LegR = Vector3.new(7, 6, 0),
	Tail = Vector3.new(6, 10, 11),
}

local rot, smooth, hump = BossRig.Rot, BossRig.Smooth, BossRig.Hump
WasherModel.Pose = BossRig.Pose

function WasherModel.Build(): BossRig.Rig
	local b = BossRig.new("BaronSpincycle", PIVOTS, {})
	local rig, box, ball, egg, lens, pole = b.rig, b.box, b.ball, b.egg, b.lens, b.pole
	local function can(x: number, y: number, z: number, h: number, d: number, c: Color3, m: Enum.Material?): Part
		return b.part(Vector3.new(h, d, d), CFrame.new(x, y, z) * CFrame.Angles(0, 0, math.pi / 2), c, m, Enum.PartType.Cylinder)
	end

	-- the machine
	box(0, 22, 0, 27, 33, 22, SHELL)
	box(0, 7, 0, 28, 3.4, 23, MINT)
	box(0, 38.4, 0, 28.6, 2, 23.6, SHELL2)
	box(0, 32.4, -10.6, 25.6, 8.6, 1.4, SHELL2) -- panel
	for _, sx in { -1, 1 } do
		box(sx * 13.7, 22, 0, 0.8, 24, 15, SHELL2)
	end
	box(-9.8, 37.4, -11.4, 6, 1.6, 1.2, MINT) -- soap drawer
	table.insert(rig.Screen, box(9.4, 37.4, -11.5, 5, 1.6, 0.8, rgb(130, 255, 90), nil, Enum.Material.Neon))
	box(0, 23, 11.4, 16, 20, 1, SHELL2) -- back
	for i = -1, 1 do
		box(0, 23 + i * 5, 12, 11, 1.4, 0.6, CHROME)
	end

	-- inside: a dark drum with somebody's washing
	lens(0, 17.5, -11, 1.4, 19, INK)
	table.insert(rig.Glow, lens(0, 17.5, -11.6, 0.4, 16, rgb(255, 120, 190), Enum.Material.Neon))
	b.joint("Drum")
	for i, c in { RED, MINT, GOLD, rgb(110, 120, 255), rgb(255, 130, 200) } do
		local a = i / 5 * math.pi * 2
		egg(math.sin(a) * 4.8, 17.5 + math.cos(a) * 4.8, -12, 6.4, 4.6, 1.8, c, { 0, 0, -math.deg(a) })
	end
	b.joint("Door")
	for i = 0, 15 do -- chrome ring
		local a = (i + 0.5) / 16 * math.pi * 2
		box(math.sin(a) * 9.8, 17.5 + math.cos(a) * 9.8, -13, 4.1, 3, 2.6, CHROME, { 0, 0, -math.deg(a) }, Enum.Material.Metal)
	end
	lens(0, 17.5, -13.2, 0.8, 17.4, GLASS, Enum.Material.Glass).Transparency = 0.45
	for i = -2, 2 do -- teeth
		box(i * 2.7, 24.4 - math.abs(i) * 0.7, -14.2, 2.3, 2.6, 0.8, WHITE, { 0, 0, i * 5 })
	end
	box(1.4, 10.8, -14.2, 2.3, 2.4, 0.8, WHITE)
	box(-1.4, 10.6, -14.2, 2.3, 2, 0.8, GOLD, nil, Enum.Material.Metal)
	box(11, 17.5, -14, 1.8, 6, 1.6, MINT) -- handle

	-- a very posh face
	b.joint("Eyes")
	for _, sx in { -1, 1 } do
		lens(sx * 6, 32.6, -12, 1.8, 7.4, WHITE)
		lens(sx * 5.4, 32, -13.1, 0.8, 3.6, INK)
		ball(sx * 5.4 + 0.9, 33, -13.5, 1.1, WHITE, Enum.Material.Neon)
	end
	for i = 0, 11 do -- monocle
		local a = i / 12 * math.pi * 2
		box(6 + math.sin(a) * 4.2, 32.6 + math.cos(a) * 4.2, -13.1, 2.4, 0.9, 1.2, GOLD, { 0, 0, -math.deg(a) }, Enum.Material.Metal)
	end
	pole(Vector3.new(10, 31, -13), Vector3.new(12.6, 22, -12), 0.5, GOLD)
	b.joint("Brow")
	box(-6, 37, -13, 7, 1.5, 1.6, GINGER, { 0, 0, -14 })
	box(6, 38, -13, 7, 1.5, 1.6, GINGER, { 0, 0, -10 })
	b.joint("Stache")
	for _, sx in { -1, 1 } do
		egg(sx * 4, 28.2, -14.4, 9, 3.6, 3, GINGER, { 0, 0, sx * -10 })
		egg(sx * 9.2, 29.4, -14.4, 5.4, 2.6, 2.4, GINGER, { 0, 0, sx * 34 })
		ball(sx * 11.4, 31.4, -14.4, 2, GINGER)
	end

	b.joint("Hat")
	can(0, 40, 4, 1.4, 20, INK)
	can(0, 46, 4, 11, 14, INK)
	can(0, 42.2, 4, 2.6, 14.4, RED)
	box(5, 45, -3.4, 1.2, 6, 0.8, YELLOW, { 0, 0, -14 }) -- clothes peg on the ribbon
	box(6.2, 45, -3.4, 1.2, 6, 0.8, YELLOW, { 0, 0, 8 })

	for _, side in { "L", "R" } do
		local sx = if side == "L" then -1 else 1
		-- hoses with rubber gloves
		b.joint("Arm" .. side)
		pole(Vector3.new(sx * 13, 22, 0), Vector3.new(sx * 21, 19, -3), 3.4, HOSE)
		ball(sx * 21, 19, -3, 4, HOSE)
		pole(Vector3.new(sx * 21, 19, -3), Vector3.new(sx * 23, 11, -8), 3.4, HOSE)
		can(sx * 23, 10.4, -8.4, 2.6, 6, YELLOW)
		egg(sx * 23, 6.6, -9, 6.4, 7, 5, YELLOW)
		for i = -1, 1 do
			egg(sx * 23 + i * 2.1, 2.6, -9.4, 2, 5, 2.4, YELLOW)
		end
		egg(sx * 19.4, 6.6, -9.6, 2.2, 5, 2.4, YELLOW, { 0, 0, sx * -30 })
		-- rain boots
		b.joint("Leg" .. side)
		can(sx * 7, 4.4, 0, 5, 6, RED)
		egg(sx * 7, 1.6, -3, 7.4, 4, 12, RED)
		box(sx * 7, 0.4, -2.6, 6.4, 0.8, 10.6, INK)
	end
	b.joint("Tail") -- the plug
	pole(Vector3.new(6, 10, 11), Vector3.new(11, 7, 19), 1.6, INK)
	pole(Vector3.new(11, 7, 19), Vector3.new(8, 13, 25), 1.6, INK)
	box(8, 15, 26, 4.4, 4.4, 4.4, INK)
	for _, sx in { -1, 1 } do
		box(8 + sx * 1.1, 18.4, 26, 0.7, 3, 0.9, CHROME, nil, Enum.Material.Metal)
	end
	return rig
end

function WasherModel.Animate(now: number, info: Info): (CFrame, { [string]: CFrame }, number)
	local angry = if info.Rage then 1.5 else 1
	local w = now % 1000 * angry
	local y, tilt, roll, spin = 0, 0, math.sin(w * 1.8) * 2, 0
	local arms, wave, step, hat, brow, drum = 6 + math.sin(w * 1.8) * 6, 0, 0, math.sin(w * 1.8) * 3, 0, w * 90
	local t = now - info.StartAt
	local open = 0
	if info.Phase == "Fight" and now < info.OpenUntil then
		open = math.min(smooth((now - info.OpenAt) / 0.35), smooth((info.OpenUntil - now) / 0.4))
	end

	if info.Phase == "Fight" and t < info.Drop then
		y = 320 * (1 - math.clamp(t / info.Drop, 0, 1))
		spin, arms, hat = t * 700, 70, 18
	elseif info.Phase == "Fight" and t < info.Drop + 0.6 then
		local a = (t - info.Drop) / 0.6
		y = math.sin(a * math.pi) * 3
		hat = 24 * (1 - a)
	elseif info.Phase == "Down" then
		-- shakes himself to pieces, falls on his back and shoots away like a washing machine on 9000 rpm
		local a = smooth((t - 1.6) / 0.6)
		open = 1
		roll = if t < 1.6 then math.sin(now * 38) * 7 * math.min(1, t) else 0
		tilt = 86 * a
		y = 12 * a + math.max(0, t - 4.4) ^ 2 * 90
		spin = math.max(0, t - 3.6) ^ 2 * 420
		arms, hat, brow = 60 + math.sin(now * 15) * 24, 30 * a, 14
		drum = now * 700
	elseif info.Phase == "Gone" then
		wave = math.sin(now * 9) * 26
		y = if t < 2 then 0 else math.max(0, t - 2.4) ^ 2 * 130
		spin = math.max(0, t - 1.8) ^ 2 * 300
	end

	local attack = info.Attack
	if attack and info.Phase == "Fight" then
		local at = now - attack.At
		if open > 0 then
			-- choking on socks: he can't hold anything any more
			roll = math.sin(now * 30) * 4 * open
			tilt = math.sin(now * 7) * 5 * open
			arms, brow, hat = 58 * open + math.sin(now * 13) * 16, 16, math.sin(now * 17) * 12
			drum = now * 300
		elseif attack.Kind == "Spin" then
			local ends = attack.Ends - now
			local a = math.min(smooth(at / 1.2), smooth(ends / 0.5))
			arms, brow, drum = arms + 74 * a, -8 * a, now * 500
			y = math.abs(math.sin(now * 9)) * 1.4 * a
			hat = math.sin(now * 12) * 10 * a
		elseif attack.Kind == "Hop" and at < attack.Warn + 0.5 then
			local crouch = 0.6
			if at < crouch then
				y, tilt = -1.6 * smooth(at / crouch), 6 * smooth(at / crouch)
			elseif at < attack.Warn then
				local a = (at - crouch) / (attack.Warn - crouch)
				y = 34 * 4 * a * (1 - a)
				spin, arms, step, hat = 360 * a, 70, 34, 22 * math.sin(a * math.pi)
			else
				y = -1.6 * math.sin((at - attack.Warn) / 0.5 * math.pi)
			end
		elseif attack.Kind == "Suck" and now < attack.Ends + 0.6 then
			local a = hump(at, 0.8, attack.Ends - attack.At, 0.3)
			open = 0.55 * a
			tilt = 12 * a - 26 * hump(now - attack.Ends + 0.05, 0.08, 0.2, 0.35)
			arms, brow, drum = arms + 40 * a, -12 * a, now * 800
			roll = math.sin(now * 40) * 1.2 * a
		elseif attack.Kind == "Line" and at < 1.6 then
			wave = 60 * hump(at, 0.4, 1, 0.5) -- "bring in the laundry!"
		end
	end
	-- swallows a sock: a bounce, moustache up
	local gulp = math.max(0, 1 - (now - info.AteAt) / 0.4)

	local joints: { [string]: CFrame } = {}
	joints.Body = rot({ tilt, spin, roll })
	joints.Door = rot({ 0, 138 * open, 0 })
	joints.Drum = CFrame.Angles(0, 0, math.rad(drum % 360))
	joints.Eyes = CFrame.new(math.sin(w * 0.9) * 0.5, if open > 0.8 then math.sin(now * 20) * 0.5 else 0, 0)
	joints.Brow = CFrame.new(0, brow * 0.1 + math.max(0, math.sin(w * 0.7)) * 0.6, 0) * rot({ 0, 0, brow * 0.4 })
	joints.Stache = CFrame.new(0, gulp * 1.6, 0) * rot({ 0, 0, math.sin(w * 6) * 3 + gulp * 14 })
	joints.Hat = CFrame.new(0, math.abs(hat) * 0.12 + gulp * 2, 0) * rot({ 0, 0, hat })
	joints.ArmL = rot({ 0, 0, -arms })
	joints.ArmR = rot({ -math.abs(wave) * 0.4, 0, arms + math.max(0, wave) })
	joints.LegL = rot({ step, 0, 0 })
	joints.LegR = rot({ -step, 0, 0 })
	joints.Tail = rot({ 0, math.sin(w * 3) * 16, 0 })
	return CFrame.new(0, y, 0), joints, open
end

return WasherModel
