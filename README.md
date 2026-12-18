# 🏠 Roblox House (가제: 하우스 도둑)

내 집을 가구로 꾸미고, 남의 집에 몰래 숨어들어 돈을 벌고 가구를 훔치는 로블록스 멀티플레이 게임.

## 문서
- [게임 기획서](docs/기획서.md)
- [개발환경 설치 가이드](docs/개발환경_설치가이드.md)

## 폴더 구조
```
src/
├─ shared/                 → ReplicatedStorage.Shared (서버·클라 공용)
│  ├─ Config.luau          밸런스 수치 (돈, 레벨, 거리 등)
│  └─ Util.luau            숫자 포맷 등
├─ server/                 → ServerScriptService.Server
│  ├─ init.server.luau     서버 시작점
│  └─ Services/
│     ├─ DataService       돈/레벨 저장 (DataStore)
│     ├─ PlotService       집터 12개 생성, 배정/해제
│     └─ IntrusionService  침입 수익, 집주인에게 잡히기
└─ client/                 → StarterPlayerScripts.Client
   ├─ init.client.luau     클라이언트 시작점
   └─ UI/Hud.luau          돈/레벨/침입 배너/알림 UI
```

## 테스트 방법
1. 이 폴더에서 터미널 열고 `rojo serve`
2. Roblox Studio → Rojo 플러그인 → **Connect**
3. Studio 상단 **테스트(Test)** 탭 → 클라이언트 및 서버(Clients and Servers)에서 플레이어 **2명** 선택 → **시작**
4. 한 명으로 다른 사람 집터(노란 테두리)에 들어가서 돈이 쌓이는지, 나가면 확정되는지, 집주인이 몸으로 닿으면 뺏기는지 확인

> 돈/레벨을 저장까지 테스트하려면 게임을 한 번 Publish 하고 Game Settings → Security → "Enable Studio Access to API Services" 켜기. 안 켜도 저장만 안 될 뿐 플레이는 됨.

## 진행 상황
- [x] 기획 초안 정리 + 주요 결정 사항 확정
- [x] 개발환경 세팅 (Roblox Studio, VS Code, Rojo)
- [x] M1: 집터 배정 / 돈·레벨 UI / 데이터 저장
- [x] M3 일부: 남의 집 침입 → 초당 수익, 나가면 확정, 집주인 몸에 닿으면 뺏김 + 쫓겨남
- [ ] M2: 마트 & 가구 구매/배치
- [ ] M3 나머지: 가구에 숨기 / 가구 조사해서 찾기
- [ ] M4: 가구 훔치기 (무게에 따른 속도), 들고 가다 부딪히면 떨어뜨리기
- [ ] M5: 레벨/집 확장/경비 시스템
- [ ] M6: 게임패스·개발자 상품, 레벨별 서버 매칭
