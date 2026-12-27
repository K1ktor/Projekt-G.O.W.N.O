--!strict
-- Where the pack icons of Icons.AutoSwap go around a TextScaled text.
-- Roblox cuts the spaces off both ends of such a line, so a gap made of spaces is no gap: the text is
-- written without its emoji, padding keeps room for the icons and they stand outside the letters.
-- All numbers in pixels of the label. Test: lune run tests/icon_fit_test
local Fit = {}

Fit.MAX_TEXT = 100 -- TextScaled never goes above this size
Fit.ICON = 1.1 -- icon side per line height
Fit.GAP = 0.18 -- space between an icon and the letters, per line height

-- Room one icon needs next to a line of this height.
function Fit.Room(lineH: number): number
	return lineH * (Fit.ICON + Fit.GAP)
end

-- Line height of the text with its icons on one line.
-- ratio = width of the text per line height, icons = 1 or 2, w x h = room inside the label's own padding.
-- nil = the text is bigger on two lines, or there is no room (the caller keeps the plain emoji).
function Fit.LineHeight(ratio: number, icons: number, w: number, h: number, canWrap: boolean): number?
	local natural = math.min(Fit.MAX_TEXT, h)
	local size = math.min(natural, w / (ratio + icons * Fit.Room(1)))
	if size <= 0 or (canWrap and size < math.min(natural, h / 2)) then
		return nil
	end
	return size
end

-- Centres of the leading and the trailing icon, from the left edge of the `w` wide space of the text.
-- align = 0 left, 0.5 centred, 1 right.
function Fit.Centers(textW: number, lineH: number, w: number, align: number): (number, number)
	local left = (w - textW) * align
	local off = lineH * (Fit.GAP + Fit.ICON / 2)
	return left - off, left + textW + off
end

return Fit
