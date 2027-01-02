--!strict

-- 1234567 becomes "$1,234,567".
return function(amount: number): string
	local digits = string.format("%d", math.abs(amount))
	local grouped = string.gsub(string.reverse(digits), "(%d%d%d)", "%1,")
	local text = string.gsub(string.reverse(grouped), "^,", "")
	return if amount < 0 then `-${text}` else `${text}`
end
