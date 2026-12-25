-- NewsBoards: the VIRALO NEWS screens on the hub. A running strip on the roof edge of the Crate Market and
-- two TVs carried by drones over both corners of the Crown Clash arena, turned towards the spawn.
-- The screens are parts tagged "NewsScreen" (attribute Mode = "TV" | "Ticker"); client News.client draws on
-- their front face, Services/NewsService writes the headlines.
local CollectionService = game:GetService("CollectionService")

local Kit = require(script.Parent.DecorKit)

local NewsBoards = {}

local DARK, STEEL, RED, WHITE, YELLOW, CYAN = "#12162B", "#30384A", "#FF3B5C", "#F4F6FF", "#FFD23F", "#37D6FF"

local function screen(b: any, x: number, y: number, z: number, w: number, h: number, mode: string)
	local p = b:B(x, y, z, w, h, 0.4, DARK)
	p.Name = "NewsScreen"
	p.CanCollide = false
	p.CanQuery = false
	p:SetAttribute("Mode", mode)
	CollectionService:AddTag(p, "NewsScreen")
end

-- TV carried by two news drones, so it needs no ground. cf = middle of the screen, front = local -Z. About 34 x 21 studs
function NewsBoards.TV(cf: CFrame): any
	local b = Kit.new("NewsTV", cf)
	b:B(0, 0, 0.4, 28, 15, 1.6, STEEL, "Metal")
	b:B(0, 7.4, 0, 28.6, 0.5, 2, RED, "Neon")
	b:B(0, -7.4, 0, 28.6, 0.5, 2, YELLOW, "Neon")
	for _, sx in { -1, 1 } do
		b:B(sx * 14, 0, 0, 0.5, 14.5, 1.8, CYAN, "Neon")
		local x = sx * 9
		b:B(x, 9, 0.4, 0.4, 3, 0.4, STEEL, "Metal") -- cable
		b:B(x, 11.2, 0.4, 4.4, 1.8, 3.6, WHITE)
		b:B(x, 11.3, -1.5, 2.6, 0.7, 0.3, RED, "Neon")
		b:B(x, 11.9, 0.4, 11, 0.5, 0.7, STEEL, "Metal")
		for _, rx in { -1, 1 } do
			b:C(x + rx * 5.2, 12.6, 0.4, 0.2, 5.4, CYAN, "Neon").Transparency = 0.55
		end
	end
	screen(b, 0, 0, -0.5, 26.6, 13.6, "TV")
	return b
end

-- cf = middle of the roof edge, front = local -Z
function NewsBoards.Strip(cf: CFrame, width: number): any
	local b = Kit.new("NewsStrip", cf)
	b:B(0, 0, 0.5, width + 1.2, 4.2, 0.8, STEEL, "Metal")
	for _, sy in { -1, 1 } do
		b:B(0, sy * 2, 0, width + 1.2, 0.25, 0.7, WHITE, "Neon")
	end
	screen(b, 0, 0, 0, width, 3.6, "Ticker")
	return b
end

return NewsBoards
