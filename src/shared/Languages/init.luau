--[[
	Languages: 한글 문구를 플레이어 언어로 바꿔 줌. 화면에 적용하는 건 src/client/Localizer.luau

	- 게임 코드는 지금처럼 한글로 쓰면 됨. 번역은 같은 폴더의 파일에 한 줄씩:
	    Items(가구·집·탈것 이름) / Shop(상점) / Messages(알림·간판·버튼)
	    { "한글", "영어", "일본어", "스페인어", "포르투갈어", "인도네시아어" }
	- 한글에 %s, %d 가 있으면 번역에는 순서대로 {1}, {2} … (나라마다 말 순서가 달라도 됨)
	- 문구를 추가·수정한 뒤에는  python tools/check_translations.py  로 빠진 게 없는지 확인
	- 번역이 없는 언어를 쓰는 사람에게는 영어로 보임
]]

local Players = game:GetService("Players")

local Languages = {}

-- 번역표에서 몇 번째 칸인지 (1번 = 한글)
local COLUMNS: { [string]: number } = { en = 2, ja = 3, es = 4, pt = 5, id = 6 }
local CACHE_LIMIT = 2000

type Template = { pattern: string, output: string, weight: number }

-- "ko-kr" → "ko", "en-us" → "en", 번역이 없는 언어 → "en"
function Languages.fromLocale(locale: string): string
	local code = string.lower(string.match(locale, "^%a+") or "en")
	if code == "ko" or COLUMNS[code] then
		return code
	end
	return "en"
end

function Languages.hasHangul(text: string): boolean
	return string.find(text, "[\234-\237]") ~= nil -- 한글 글자(UTF-8)의 첫 바이트
end

-- "%s님의 %s" → "^(.-)님의 (.-)$"
local function toPattern(source: string): string
	local result = "^"
	local position = 1
	while position <= #source do
		local spec = string.match(source, "^%%%d*[sd%%]", position)
		if spec then
			local kind = string.sub(spec, -1)
			result ..= if kind == "s" then "(.-)" elseif kind == "d" then "(%-?%d+)" else "%%"
			position += #spec
		else
			result ..= (string.gsub(string.sub(source, position, position), "%p", "%%%0"))
			position += 1
		end
	end
	return result .. "$"
end

-- 문장 속 단어 바꾸기. 더 긴 한글 단어의 일부면 건너뜀 ("벽난로" 의 "벽")
local function replaceWord(text: string, word: string, output: string): string
	local start = 1
	while true do
		local first, last = string.find(text, word, start, true)
		if not first or not last then
			return text
		end
		-- 앞 글자가 한글인지: 글자 하나 = 3바이트
		local joinedBefore = Languages.hasHangul(string.sub(word, 1, 1)) and first > 3 and Languages.hasHangul(string.sub(text, first - 3, first - 3))
		local joinedAfter = #word >= 3 and Languages.hasHangul(string.sub(word, -3, -3)) and Languages.hasHangul(string.sub(text, last + 1, last + 1))
		if joinedBefore or joinedAfter then
			start = last + 1
		else
			text = string.sub(text, 1, first - 1) .. output .. string.sub(text, last + 1)
			start = first + #output
		end
	end
end

-- 그 언어로 바꿔 주는 함수를 만듦
function Languages.translator(language: string): (string) -> string
	local column = COLUMNS[language]
	if not column then
		return function(text)
			return text
		end
	end

	local exact: { [string]: string } = {}
	local words: { string } = {}
	local templates: { Template } = {}
	for _, moduleName in ipairs({ "Items", "Shop", "Messages" }) do
		for _, row in ipairs((require :: any)(script:WaitForChild(moduleName))) do
			local source, output = row[1], row[column]
			if string.find(source, "%", 1, true) then
				table.insert(templates, {
					pattern = toPattern(source),
					output = output,
					weight = #(string.gsub(source, "%%%d*[sd]", "")),
				})
			else
				exact[source] = output
				table.insert(words, source)
			end
		end
	end
	-- 글자가 많이 정해진 문장부터, 긴 단어부터
	table.sort(templates, function(a, b)
		return a.weight > b.weight
	end)
	table.sort(words, function(a, b)
		return #a > #b
	end)

	local cache: { [string]: string } = {}
	local cacheSize = 0
	local translate: (string) -> string

	local function translateValue(value: string): string
		for _, other in ipairs(Players:GetPlayers()) do
			if other.DisplayName == value then
				return value -- 사람 이름은 그대로
			end
		end
		return translate(value)
	end

	local function compute(text: string): string
		if exact[text] then
			return exact[text]
		end
		for _, template in ipairs(templates) do
			local values = { string.match(text, template.pattern) }
			if #values > 0 then
				return (string.gsub(template.output, "{(%d)}", function(index)
					return translateValue(values[tonumber(index) :: number] or "")
				end))
			end
		end
		-- 버프 줄처럼 여러 문구를 두 칸 띄워 이은 것
		if string.find(text, "  ", 1, true) then
			local parts = string.split(text, "  ")
			for i, piece in ipairs(parts) do
				parts[i] = translate(piece)
			end
			return table.concat(parts, "  ")
		end
		-- "🦁 사자 · 150,000 코인" 처럼 단어가 섞인 것
		for _, word in ipairs(words) do
			if string.find(text, word, 1, true) then
				text = replaceWord(text, word, exact[word])
			end
		end
		return text
	end

	translate = function(text: string): string
		if not Languages.hasHangul(text) then
			return text
		end
		local saved = cache[text]
		if saved then
			return saved
		end
		if cacheSize >= CACHE_LIMIT then
			cache = {}
			cacheSize = 0
		end
		local result = compute(text)
		cache[text] = result
		cacheSize += 1
		return result
	end
	return translate
end

return Languages
