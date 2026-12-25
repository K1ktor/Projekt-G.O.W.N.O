-- Drama Launcher numbers + the steering, shared by server (the real rocket) and client (the shooter's own view of it).
local T = {
	Folder = "DramaRockets", -- in workspace: one invisible part per rocket (attributes Owner, Steered)
	Speed = 105,
	Turn = 2.4, -- radians per second
	SteerEvery = 0.12, -- seconds between two aim messages
	Radius = 18,
	Up = 78, -- the blast throws people high
	Out = 42,
	JumpRadius = 14, -- how close your own rocket has to be to throw you
	JumpUp = 82,
	JumpOut = 34,
	Color = Color3.fromRGB(255, 80, 110),
}

-- New direction of a rocket at pos that is steered towards aim. Close to the aim point it just goes on.
function T.Steer(pos: Vector3, dir: Vector3, aim: Vector3?, dt: number): Vector3
	local d = if aim then aim - pos else Vector3.zero
	if d.Magnitude < 6 then
		return dir
	end
	local want = d.Unit
	local angle = math.acos(math.clamp(dir:Dot(want), -1, 1))
	if angle < 0.001 then
		return want
	end
	local axis = dir:Cross(want)
	if axis.Magnitude < 0.001 then -- straight behind: any way round
		axis = if math.abs(dir.Y) < 0.9 then Vector3.new(0, 1, 0) else Vector3.new(1, 0, 0)
	end
	return CFrame.fromAxisAngle(axis.Unit, math.min(angle, T.Turn * dt)):VectorToWorldSpace(dir).Unit
end

return T
