# 강호만물상 | Gangho General Store

오리지널 무협 경영 로그라이트. 플레이어는 만물상 점주로 강호의 인물들을 후원한다.

## 현재 단계 · 5인 기본 모드 · 15일 여정

새 여정은 백운, 장무진, 화진, 소연, 하연으로 시작한다. [하연 분기와 검증](docs/hayeon.md)

[15일 일정·사건 등록과 전략별 300회 검증](docs/season.md)을 참고한다. 기존 5인 10일 모드는 `godot --path . -- --classic`으로 시작한다.

소연 포함 4인 테스트는 `godot --path . -- --soyeon`으로 실행한 뒤 새 여정을 시작한다. 이어하기는 기존 여정의 인원을 유지한다. [소연 설정과 검증](docs/soyeon.md)

- [공급상인과 거래 장부](docs/supplier.md)에서 수량별 거래 미리보기와 오늘·누적 실현 손익 확인
- [손님 거래 화면](docs/guest-trade.md)에서 직업별 정보와 요청을 보고 판매·선물 수량 및 예상 차익 확인
- 로비나 영업 화면 상단의 날짜를 누르면 [여정 진행표](docs/route.md)에서 확인한 주요 사건과 남은 기간 조회
- [강호록](docs/chronicle.md)에서 점주의 일기, 강호열전에서 현재 인연·지난 이야기·인물별 결말 확인
- 공급상인 목록과 창고 상세에서 기준가와 당일 가격, 선택한 판매 수량의 원가와 예상 차익 확인
- [개방](docs/guild.md)에서 곽삼에게 인물 근황, 시세 전망, 강호 동향과 희귀 기연 정보 구매
- [천하표국](docs/delivery.md)에서 만난 인물과 개방에서 확인한 인물에게 물품 발송 및 반송품 회수
- Godot 4.x / GDScript / 가로형 1280×720 / Compatibility
- 날짜, 은자, 창고, 22종 카탈로그, 공급상인 재고 유지, 관심 물품, 창고 확장
- 백운·장무진·화진·소연·하연 방문, 판매·교환·선물 및 호감도
- 기본 배경 소박한 만물상과 방문객 전신 이미지, 강호열전·항전 초상 표시, 결말 일러스트 확대 감상
- 인물 자율 활동, 제5일과 제10일의 무작위 주요 사건, 성장, 일기와 강호열전
- 부상 단계와 치료, 무공 지도, 침공 전 의료 기여도 계산
- 지도 약속과 비급 준비, 인물별 대화·간접 후원·보답
- 경계·신뢰·은인 관계, 치료 준비와 지원 이력, 약재 품귀·호위 위험·희귀 약초 정보
- 만물보감에서 풍경 4종, 별호 6종, 가업 5종의 해금 현황 확인
- 초기값: 은자 300, 창고 12칸(5칸 사용)
- 제15일 마지막 영업 후 침공과 항전, 전체 결말 6종과 수집 가능한 개인 결말 18종
- 정식 본편 30일 규칙은 변경하지 않음

## 실행

Godot 프로젝트 관리자에서 `project.godot`을 가져온 뒤 F5를 누른다. **새 여정 시작**에서 가업을 고르고 **여정 시작**을 누르거나 **이어하기**로 로비에 들어간 뒤 **영업 준비** 또는 **영업 재개**를 누른다. 영업 중에는 오른쪽 위 **메뉴**에서 로비나 메인 화면으로 돌아갈 수 있다.

![메인 타이틀 실행 화면](docs/screenshots/main-menu.png)

자동 저장 슬롯은 한 개이며, 유효한 진행 중 여정이 있을 때만 **이어하기**를 선택할 수 있다. 완료된 항전 기록은 보존되며 기존 개발용 명령 `godot --path . -- --last-result`로 메뉴를 건너뛰고 조회할 수 있다. **게임 종료**는 PC에서 동작한다.

로컬/헤드리스 테스트는 프로젝트 루트에서:

```sh
godot --headless --path . --import
godot --headless --path . --script res://tests/test_main_menu.gd
godot --headless --path . --script res://tests/test_event_badges.gd
godot --headless --path . --script res://tests/test_journey.gd
godot --headless --path . --script res://tests/test_archive.gd
godot --headless --path . --script res://tests/test_legacy.gd
godot --headless --path . --script res://tests/test_shop_state.gd
godot --headless --path . --script res://tests/test_shop_screen.gd
godot --headless --path . --script res://tests/test_trade_ui.gd
godot --headless --path . --script res://tests/test_visitors.gd
godot --headless --path . --script res://tests/test_activities.gd
godot --headless --path . --script res://tests/test_growth.gd
godot --headless --path . --script res://tests/test_item_effects.gd
godot --headless --path . --script res://tests/test_discovery.gd
godot --headless --path . --script res://tests/test_economy.gd
godot --headless --path . --script res://tests/test_market.gd
godot --headless --path . --script res://tests/test_supplier.gd
godot --headless --path . --script res://tests/test_market_book.gd
godot --headless --path . --script res://tests/test_route.gd
godot --headless --path . --script res://tests/test_notebook.gd
godot --headless --path . --script res://tests/test_special.gd
godot --headless --path . --script res://tests/test_major.gd
godot --headless --path . --script res://tests/test_guild.gd
godot --headless --path . --script res://tests/test_delivery.gd
godot --headless --path . --script res://tests/test_recovery.gd
godot --headless --path . --script res://tests/test_readiness.gd
godot --headless --path . --script res://tests/test_interactions.gd
godot --headless --path . --script res://tests/test_story.gd
godot --headless --path . --script res://tests/test_soyeon.gd
godot --headless --path . --script res://tests/test_visit_stories.gd
godot --headless --path . --script res://tests/test_world.gd
godot --headless --path . --script res://tests/test_quality.gd
godot --headless --path . --script res://tests/test_defense.gd
godot --headless --path . --quit-after 3
```

환경에 따라 Godot 실행 파일 이름을 변경할 것.

## 기준 문서

- [7-4단계 시세 계산과 공급상인 거래 기록, 만물상 풍경](docs/prototype-stage-07-4.md)
- [7-2·7-3단계 장비 개선과 인물별 수입·매출 비교](docs/prototype-stage-07-3.md)
- [7-1단계 성장 규칙과 후원 전략별 항전 결과](docs/prototype-stage-07-1.md)
- [6-5단계 만물보감과 가업 적용 및 저장 호환](docs/prototype-stage-06-5.md)
- [6-3·6-4단계 결말 수집과 역대 여정 기록](docs/prototype-stage-06-4.md)
- [6-2단계 로비 화면과 저장 형식 및 검증](docs/prototype-stage-06-2.md)

- [종합 기획서 v1.1](docs/design-v1.1.md)
- [프로토타입 구현 범위와 임시 데이터](docs/prototype-stage-01.md)
- [방문객 구현과 테스트 규칙](docs/prototype-stage-02.md)
- [자율 활동과 인연록의 테스트 규칙](docs/prototype-stage-03.md)
- [공동 활동과 의료 지원](docs/prototype-stage-04.md)
- [방문 목적과 무공 지도 연쇄 사건](docs/mentor-chain.md)
- [4-2단계 변경과 시드 3 플레이 방법](docs/prototype-stage-04-2.md)
- [5단계 최종 항전 규칙과 결과 다시 보기](docs/prototype-stage-05.md)
- [약재 지원과 항전 준비·결과 상세](docs/recovery-defense.md)

## 구현 범위


현재는 기능 검증용 UI이며 아이템 이미지, 음악, 최종 전투 연출은 포함하지 않는다.

## 품질 개선

[첫 만남, 창고 툴팁, 특별 입고와 공동 소식 검증](docs/prototype-quality.md)

## 기본 그래픽 설정

`data/visuals.json`의 `background`가 현재 배경 ID다. 기본값은 `basic`이며 배경 목록에 이름, 경로, 기본 제공 여부를 함께 둔다. 만물보감에서 선택한 풍경은 영구 기록에 저장되며 준비 화면, 로비와 영업 화면에 적용된다.

인물별 `body`와 `portrait`는 원본 PNG의 왼쪽 위를 기준으로 한 [x, y, 너비, 높이] 픽셀 영역이다. 투명 여백을 제외한 전신과 상반신을 같은 파일에서 가져온다. `height`와 `floor`는 거래 화면 초상 영역의 높이에 대한 그림 높이와 발 위치의 비율이다. 결말 전용 이미지가 생기면 `data/endings.json`의 해당 `image`에 경로를 입력한다.
