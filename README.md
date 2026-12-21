# 강호만물상 | Gangho General Store

오리지널 무협 경영 로그라이트. 플레이어는 만물상 점주로 강호의 인물들을 후원한다.

## 현재 단계: 프로토타입 5 · 마교 침공과 최종 항전

- Godot 4.x / GDScript / 가로형 1280×720 / Compatibility
- 날짜, 은자, 창고, 15종 카탈로그, 공급상인 재고 유지, 관심 물품, 창고 확장
- 백운·장무진·화진 방문, 판매·교환·선물 및 호감도
- 인물 자율 활동 9종, 제5일 무림대회, 성장, 일일 소식과 강호인연록
- 부상 단계와 치료, 무공 지도, 침공 전 의료 기여도 계산
- 지도 약속과 비급 준비, 인물별 대화·간접 후원·보답
- 경계·신뢰·은인 관계, 치료 준비와 지원 이력, 약재 품귀·호위 위험·희귀 약초 정보
- 초기값: 은자 300, 창고 12칸(5칸 사용)
- 개발용 제1~9일 운영, 제10일 침공과 항전, 전체 결말 6종과 개인 결말 12종
- 정식 본편 30일 규칙은 변경하지 않음

## 실행

Godot 프로젝트 관리자에서 `project.godot`을 가져온 뒤 F5.
로컬/헤드리스 테스트는 프로젝트 루트에서:

```sh
godot --headless --path . --script res://tests/test_shop_state.gd
godot --headless --path . --script res://tests/test_shop_screen.gd
godot --headless --path . --script res://tests/test_visitors.gd
godot --headless --path . --script res://tests/test_activities.gd
godot --headless --path . --script res://tests/test_interactions.gd
godot --headless --path . --script res://tests/test_story.gd
godot --headless --path . --script res://tests/test_world.gd
godot --headless --path . --script res://tests/test_defense.gd
godot --headless --path . --quit-after 3
```

환경에 따라 Godot 실행 파일 이름을 변경할 것.

## 기준 문서

- [종합 기획서 v1.1](docs/design-v1.1.md)
- [프로토타입 구현 범위와 임시 데이터](docs/prototype-stage-01.md)
- [방문객 구현과 테스트 규칙](docs/prototype-stage-02.md)
- [자율 활동과 인연록의 테스트 규칙](docs/prototype-stage-03.md)
- [공동 활동과 의료 지원](docs/prototype-stage-04.md)
- [방문 목적과 무공 지도 연쇄 사건](docs/mentor-chain.md)
- [4-2단계 변경과 시드 3 플레이 방법](docs/prototype-stage-04-2.md)
- [5단계 최종 항전 규칙과 결과 다시 보기](docs/prototype-stage-05.md)

## 앞으로

강호열전과 역대 만물상 기록, 재도전 특전

현재는 기능 검증용 UI이며 정식 캐릭터·아이템 이미지, 음악, 최종 전투 연출은 포함하지 않는다.
