# 🏠 Roblox House (가제: 하우스 도둑)

내 집을 가구로 꾸미고, 남의 집에 몰래 숨어들어 돈을 벌고 가구를 훔치는 로블록스 멀티플레이 게임.

## 문서
- [게임 기획서](docs/기획서.md)
- [개발환경 설치 가이드](docs/개발환경_설치가이드.md)
- [현질 상품 등록 가이드](docs/현질_상품_등록가이드.md) ← 실제로 팔려면 상품 ID 넣어야 함

## 폴더 구조
```
src/
├─ shared/                 → ReplicatedStorage.Shared (서버·클라 공용)
│  ├─ Config.luau          밸런스 수치 (돈, 레벨, 거리, 무게 등)
│  ├─ FurnitureCatalog     가구 목록 (이름, 가격, 무게, 모양)
│  ├─ HouseStages          집 확장 단계 (가격, 크기, 경비)
│  ├─ MapLayout            마을 배치도 (집터·도로·마트 위치, 미니맵 범위)
│  ├─ Conveyor             회전 마트 벨트 위 가구 위치 계산 (서버·클라 공용)
│  ├─ HouseSkins           집 꾸미기 스킨 (벽·지붕·바닥 색, 스티커)
│  ├─ FurnitureBuilder     카탈로그로 가구 3D 모델 만들기 (서버·클라 공용)
│  ├─ Monetization         현질 상품 목록 (ID, 가격) + 수익/경험치 배수 계산
│  └─ Util.luau            숫자 포맷 등
├─ server/                 → ServerScriptService.Server
│  ├─ init.server.luau     서버 시작점
│  └─ Services/
│     ├─ DataService       돈/레벨/가구 배치 저장 (DataStore)
│     ├─ TownService       도로·차선·가로등·나무
│     ├─ PlotService       집터 12개 생성, 배정/해제
│     ├─ HouseService      집 단계별 건물 짓기, 표지판에서 확장 판매
│     ├─ SecurityService   알림벨 / CCTV / 경비견
│     ├─ MonetizationService 게임패스 확인, 개발자 상품 결제 지급
│     ├─ FurnitureService  가구 들기/내려놓기/부딪히면 떨어뜨리기
│     ├─ MarketService     마을 가운데 🍣 회전 가구 마트 (컨베이어 벨트), 구매 확인
│     ├─ HideService       가구에 숨기/나오기, 집주인 조사로 들키기
│     └─ IntrusionService  침입 수익, 집주인에게 잡히기
└─ client/                 → StarterPlayerScripts.Client
   ├─ init.client.luau     클라이언트 시작점
   ├─ CarryController      G키로 내려놓기
   ├─ HideController       F키로 숨은 곳에서 나오기
   ├─ SecurityController   CCTV에 찍힌 도둑 내 화면에 표시
   ├─ UI/Shop.luau         🛒 상점 화면
   ├─ UI/Minimap.luau      오른쪽 위 마을 지도
   ├─ UI/Decorate.luau     🎨 집 꾸미기 화면 (색 바꾸기, 스티커 붙이기)
   ├─ ConveyorClient.luau  회전 마트 벨트 위 가구를 움직이고 구매 버튼 달기
   ├─ PromptFilter         가구 프롬프트를 나에게 해당되는 것만 보이게
   └─ UI/Hud.luau          돈/레벨/침입 배너/알림 UI
```

## 테스트 방법
1. 이 폴더에서 터미널 열고 `rojo serve`
2. Roblox Studio → Rojo 플러그인 → **Connect**
3. Studio 상단 **테스트(Test)** 탭 → 클라이언트 및 서버(Clients and Servers)에서 플레이어 **2명** 선택 → **시작**
4. 한 명으로 다른 사람 집터(노란 테두리)에 들어가서 돈이 쌓이는지, 나가면 확정되는지, 집주인이 몸으로 닿으면 뺏기는지 확인
5. 마을 가운데 🍣 회전 가구 마트에서 벨트 위로 지나가는 가구에 **E키(꾹)** 로 구매 → 머리 위에 들고 집까지 가서 **G키** 로 내려놓기
6. 들고 가는 사람에게 다른 플레이어가 부딪히면 떨어뜨리는지, 떨어진 걸 **E키** 로 주울 수 있는지 확인
7. A가 B 집의 침대/옷장/식탁/소파에 **F키**로 숨기 → B가 그 가구를 **F키**로 조사 → A가 튀어나오면 몸으로 닿아서 잡기
8. A가 B 집 가구를 **E키 꾹**으로 훔쳐서 A 집에 G키로 놓기 → 성공 알림/경험치, B 쪽에서 사라졌는지 확인. 들고 가다 B에게 닿으면 B 집에 떨어지는지도 확인
9. 집 앞 표지판에서 **E키 1초 꾹** → 집 확장. 원룸(알림벨), 2층(CCTV), 저택(경비견)에서 B 집에 A가 들어가면 각각 동작하는지 확인
   - 💡 테스트용으로 돈이 부족하면 `src/shared/Config.luau`의 `STARTING_MONEY`를 잠깐 `2000000`으로 올리기 (저장 꺼진 Studio에선 매번 시작 금액으로 시작함). 테스트 후 꼭 되돌리기!
10. 나갔다 다시 들어와서 가구 배치가 그대로인지 확인 (저장 켜져 있을 때)

## 조작
| 키 | 동작 |
|---|---|
| E (꾹) | 마트에서 구매 / 내 집 가구 들기 / 떨어진 가구 줍기 / 남의 집 가구 훔치기 (무거울수록 오래) |
| G | 들고 있는 가구 내려놓기 (모바일은 화면 버튼) |
| F (꾹) | 남의 집 가구에 숨기 / 내 집 가구 조사하기 |
| F | 숨은 곳에서 나오기 (모바일은 화면 버튼) |
| E (1초 꾹) | 집 앞 표지판에서 집 확장 |

> 지금은 테스트용으로 **Studio에서 코인 무제한** (`Config.STUDIO_UNLIMITED_MONEY = true`). 실제 서버엔 영향 없음. 돈 밸런스 테스트할 땐 `false`로.

> 돈/레벨을 저장까지 테스트하려면 게임을 한 번 Publish 하고 Game Settings → Security → "Enable Studio Access to API Services" 켜기. 안 켜도 저장만 안 될 뿐 플레이는 됨.

## 진행 상황
- [x] 기획 초안 정리 + 주요 결정 사항 확정
- [x] 개발환경 세팅 (Roblox Studio, VS Code, Rojo)
- [x] M1: 집터 배정 / 돈·레벨 UI / 데이터 저장
- [x] M3 일부: 남의 집 침입 → 초당 수익, 나가면 확정, 집주인 몸에 닿으면 뺏김 + 쫓겨남
- [x] M2: 마트 & 가구 구매/배치 (가구 12종, 들고 운반, 집터 격자에 90도 단위 배치, 저장)
- [x] M4 일부: 무게에 따른 이동속도, 들고 가다 부딪히면 떨어뜨리기, 떨어진 가구 줍기
- [x] M3: 가구에 숨기 / 나오기 / 집주인이 조사해서 찾기
- [x] M4: 남의 집 가구 훔치기 (경보 알림, 도난품 빨간 테두리, 내 집에 놓으면 성공 + 경험치, 잡히면 되찾음)
- [x] M5: 집 확장 4단계 (오두막~저택) + 경비 시스템 (알림벨, CCTV, 경비견)
- [x] M6: 게임패스 6종 + 개발자 상품 4종, 상점 UI, 효과 표시 (상품 ID는 등록 후 입력 필요)
- [x] 마을 지도 + 미니맵 + 🍣 회전 가구 마트, 레벨 무제한·레벨별 이동속도
- [x] 🎨 집 꾸미기: 벽·지붕·바닥 색, 스티커 (프리미엄 스킨·스티커팩 게임패스)
- [ ] 레벨별 서버 매칭
- [ ] M7: 사운드, 이펙트, 튜토리얼, 밸런스
