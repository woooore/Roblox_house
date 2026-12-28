--[[
	🎉 토요일 이벤트 일정. 서버와 클라이언트가 같은 계산을 씀.

	- 매주 토요일 두 번, 1시간씩. 두 번 다 같은 이벤트이고 모든 서버에서 열림
	  · 한국 토요일 오후 3시 (미국 동부 토요일 새벽 1시, 서머타임 때 2시)
	  · 미국 동부 토요일 오후 3시 (서부 낮 12시, 한국 일요일 새벽 5시 / 미국 서머타임 때 4시)
	- 한 번에 하나만 열림. LIST 순서대로 한 주에 하나씩 돌아감 → 4주에 한 바퀴
	- 사람이 없어도 자동으로 열리고 닫힘
	- 미리 해보기: Config.EVENT_TEST = "crown" 처럼. "all" 이면 2분마다 하나씩 돌아감 (Studio 에서만 적용)
	- 실제 진행은 src/server/Services/EventService.luau
]]

local RunService = game:GetService("RunService")

local Config = require(script.Parent.Config)

export type Event = {
	id: string,
	name: string,
	description: string,
}

local Events = {}

local DAY = 86400
Events.DURATION = 3600
local TEST_SECONDS = 120 -- EVENT_TEST = "all" 일 때 이벤트 하나의 길이
local LOCAL_HOUR = 15 -- 한국·미국 동부 각자의 오후 3시

Events.LIST = {
	{ id = "crown", name = "👑 왕관 뺏기", description = "왕관을 쓰고 있으면 코인! 부딪혀서 뺏으세요" },
	{ id = "golden", name = "🌟 골든 러시", description = "마트에 골든·레인보우 가구가 쏟아져요" },
	{ id = "ufo", name = "🛸 UFO 습격", description = "길에 떨어지는 한정 가구를 먼저 주우세요" },
	{ id = "blackout", name = "🌙 대정전", description = "계속 밤! 침입 수익이 더 커져요" },
} :: { Event }
local FIRST_WEEK = 2 -- 순서 맞추기: 2027년 1월 2일이 LIST 의 첫 번째

-- 그 해 month 월의 n 번째 일요일 (UTC 기준 일 번호)
local function nthSunday(year: number, month: number, n: number): number
	local first = math.floor(os.time({ year = year, month = month, day = 1, hour = 0 }) / DAY)
	local weekday = (first + 4) % 7 -- 0 = 일요일
	return first + (7 - weekday) % 7 + (n - 1) * 7
end

-- 이 토요일에 열리는 시각들 (빠른 순서: 한국, 미국). 미국 서머타임(3월 둘째 일요일 ~ 11월 첫째 일요일)이면 1시간 빨라짐
local function startsOf(saturday: number): { number }
	local year = os.date("!*t", saturday * DAY).year
	local summer = saturday >= nthSunday(year, 3, 2) and saturday < nthSunday(year, 11, 1)
	return {
		saturday * DAY + (LOCAL_HOUR - 9) * 3600,
		saturday * DAY + (LOCAL_HOUR + (if summer then 4 else 5)) * 3600,
	}
end

local function eventOf(saturday: number): Event
	return Events.LIST[(saturday // 7 + FIRST_WEEK) % #Events.LIST + 1]
end

-- 이번 주 토요일 (일요일 ~ 토요일이 한 주)
local function saturdayOf(now: number): number
	local day = math.floor(now / DAY)
	return day - (day + 4) % 7 + 6
end

function Events.get(id: string): Event?
	for _, event in ipairs(Events.LIST) do
		if event.id == id then
			return event
		end
	end
	return nil
end

-- 지금 열린 이벤트와 끝나는 시각 (없으면 nil)
function Events.current(now: number): (Event?, number)
	if RunService:IsStudio() and Config.EVENT_TEST == "all" then
		local turn = now // TEST_SECONDS
		return Events.LIST[turn % #Events.LIST + 1], (turn + 1) * TEST_SECONDS
	end
	local test = if RunService:IsStudio() and Config.EVENT_TEST ~= "" then Events.get(Config.EVENT_TEST) else nil
	if test then
		return test, (now // Events.DURATION + 1) * Events.DURATION
	end
	local saturday = saturdayOf(now)
	for _, start in ipairs(startsOf(saturday)) do
		if now >= start and now < start + Events.DURATION then
			return eventOf(saturday), start + Events.DURATION
		end
	end
	return nil, 0
end

function Events.isActive(id: string, now: number): boolean
	local event = Events.current(now)
	return event ~= nil and event.id == id
end

-- 다음에 열릴 이벤트와 시작 시각
function Events.next(now: number): (Event, number)
	local saturday = saturdayOf(now)
	for _, start in ipairs(startsOf(saturday)) do
		if now < start then
			return eventOf(saturday), start
		end
	end
	return eventOf(saturday + 7), startsOf(saturday + 7)[1]
end

-- 그 시각이 들어 있는 주의 이벤트 / 열리는 시각들 (게시판용)
function Events.ofWeek(at: number): Event
	return eventOf(saturdayOf(at))
end

function Events.sessionsOf(at: number): { number }
	return startsOf(saturdayOf(at))
end

return Events
