local function enc(v, out)
	local t = type(v)
	if t == "table" then
		if #v > 0 or next(v) == nil then
			table.insert(out, "[")
			for i, x in ipairs(v) do if i > 1 then table.insert(out, ",") end enc(x, out) end
			table.insert(out, "]")
		else
			table.insert(out, "{")
			local keys = {}
			for k in pairs(v) do table.insert(keys, tostring(k)) end
			table.sort(keys)
			for i, k in ipairs(keys) do
				if i > 1 then table.insert(out, ",") end
				table.insert(out, string.format("%q:", k)); enc(v[k], out)
			end
			table.insert(out, "}")
		end
	elseif t == "string" then table.insert(out, string.format("%q", v))
	elseif t == "number" then
		if v ~= v or v == math.huge or v == -math.huge then error("bad number") end
		table.insert(out, string.format("%.4f", v))
	elseif t == "boolean" then table.insert(out, tostring(v))
	elseif v == nil then table.insert(out, "null")
	else error("cannot encode " .. t) end
end
return function(v) local o = {} enc(v, o) return table.concat(o) end
