---
name: flutter-brick-breaker
description: Flutter 기본 SDK(CustomPainter, Ticker)만으로 크로스 플랫폼 벽돌깨기 게임을 구현하고 검증하는 스킬. 플러터로 벽돌깨기 게임 제작, 게임 루프·충돌 물리 수정, 또는 게임 동작 테스트 작성 시 사용한다.
---

# Flutter Brick Breaker

외부 게임 엔진 없이 Flutter 기본 위젯(`CustomPainter`, `Ticker`, `Focus`)만으로 웹(Chrome), 데스크톱(Windows), 모바일에서 동작하는 벽돌깨기 게임을 구현한다.

## When to Use

- Flutter 프로젝트에 벽돌깨기 게임 화면(`lib/main.dart`)을 새로 구현할 때
- 패들 조작, 공 반사 물리, 벽돌 내구도 및 콤보 점수 시스템을 수정할 때
- AAA 패턴 기준으로 게임 상태 전환 및 충돌 동작을 검증할 때

## Implementation Rules

1. **고정 논리 해상도 & 반응형 스케일링**
   - `400 x 600` 논리 좌표를 기준으로 물리를 계산하고, `AspectRatio`와 `FittedBox`로 감싸 모든 화면 비율에서 동일하게 렌더링한다.
2. **프레임 독립적 게임 루프 (`Ticker`)**
   - `SingleTickerProviderStateMixin`과 `Ticker`로 델타 타임(`dt`)을 계산한다.
   - 프레임 드랍 시 공이 벽돌을 관통하는 현상(터널링)을 방지하기 위해 `dt` 상한(`0.033s`)과 `subSteps = 2` 분할 충돌 검사를 적용한다.
3. **크로스 플랫폼 입력 처리**
   - 터치/마우스(`GestureDetector`의 `onTapDown`, `onHorizontalDragUpdate`)와 키보드(`Focus`의 `←`/`→`, `A`/`D`, `Space`, `P`) 입력을 동시에 지원한다.
4. **충돌 물리 및 점수 규칙**
   - **패들 반사:** 패들 중심과 충돌 지점의 거리 비율(`hitOffset`)에 따라 반사 각도를 계산한다.
   - **벽돌 충돌:** 서브스텝당 1개의 벽돌만 충돌 처리해 모서리 이중 반사를 막고, 상단 행에는 내구도(`hp = 2`)를 부여한다.
   - **콤보 & 속도 증가:** 패들에 다시 닿기 전 연속 파괴 시 콤보 보너스를 추가하고, 벽돌 파괴 시 공 속도를 점진적으로 높인다.
5. **Flutter Material 색상 상수 사용**
   - `Colors` 클래스에 없는 이름(`Colors.slate` 등) 대신 `Colors.blueGrey.shade400` 또는 `Color(0xFF...)` 16진수 코드를 사용한다.

## Verification (AAA Checklist)

구현 또는 수정 후 아래 순서로 동작을 확인한다.

- **Arrange (준비):** 초기 실행 시 `GameState.ready` 상태에서 공이 패들 중앙 위에 위치하고 생명 3개, 점수 0점인지 확인한다.
- **Act (실행):** 화면 탭 또는 `Space` 키로 공을 발사하고 패들을 좌우로 움직여 공을 반사시킨다.
- **Assert (검증):**
  - 벽돌 충돌 시 내구도 감소·파괴 및 점수·콤보가 갱신되는가
  - 바닥 낙하 시 생명이 감소하고 0이 되면 `GameState.gameOver` 화면이 표시되는가
  - 모든 벽돌 파괴 시 `GameState.victory` 화면이 표시되는가

## Gotchas

- 데스크톱/웹에서 키보드 조작이 반응하지 않으면 보드 탭 이벤트에서 `_focusNode.requestFocus()`가 호출되는지 확인한다.
- 위젯 테스트 작성 시 `Ticker`가 계속 실행되므로 `tester.pumpAndSettle()` 대신 `tester.pump(const Duration(milliseconds: 16))`으로 프레임을 수동 진행해야 타임아웃이 발생하지 않는다.