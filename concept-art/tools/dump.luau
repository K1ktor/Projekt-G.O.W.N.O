-- usage: luau tools/dump.luau -a <path/to/gen.luau> <outdir>
local args = { ... }
local genPath, outDir = args[1], args[2]
local json = require("./json")
local f = assert(io.open(genPath, "r")) local src = f:read("*a") f:close()
local chunk = assert(loadstring(src, "=" .. genPath))
local gen = chunk()
assert(type(gen.build) == "function" and type(gen.samples) == "table", "gen must return {build=fn, samples={...}}")
for i, params in ipairs(gen.samples) do
	local spec = gen.build(params)
	spec.id = spec.id or ("sample" .. i)
	local p = outDir .. "/" .. spec.id .. ".json"
	local o = assert(io.open(p, "w")) o:write(json(spec)) o:close()
	print(p, #spec.parts)
end
