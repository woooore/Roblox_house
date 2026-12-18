local Util = {}

-- 1234567 → "1,234,567"
function Util.formatNumber(n: number): string
	local s = tostring(math.floor(n))
	local sign = ""
	if string.sub(s, 1, 1) == "-" then
		sign = "-"
		s = string.sub(s, 2)
	end
	local formatted = string.reverse(s):gsub("(%d%d%d)", "%1,")
	formatted = string.reverse(formatted)
	if string.sub(formatted, 1, 1) == "," then
		formatted = string.sub(formatted, 2)
	end
	return sign .. formatted
end

return Util
