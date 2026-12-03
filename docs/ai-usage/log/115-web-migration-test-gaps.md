# 2026-12-03 · KMP 이전으로 빠진 웹 테스트 보강

- 이슈·PR: (이 PR)
- 커밋: 108dc11, bd95b4c, 20421d5

> **요약** PR #166에서 "옮긴 곳을 찾지 못했다"고 적은 웹 동작 8개를 다시 확인했다. 5개는 이름만 달라 이미 공유 Kotlin 테스트에 있었고, 실제로 빠진 3개 영역(테스트 4개)을 보강했다. 새 테스트마다 구현을 일부러 깨뜨려 그 테스트만 실패하는지 확인했다.

## 사용 도구

- 도구: Claude Code (Claude Opus 5.5), Gradle, Vitest
- 플러그인·스킬: 없음

## 요청

PR #166 본문의 빠진 웹 테스트 8개를 채우자는 요청이었다.

## AI 산출물

| 동작 | 결과 |
| :--- | :--- |
| 복원 두 번 제출·비밀번호 바로 비움 | 이미 있음: `SettingsInteractorTest.복원하는_동안에는_취소와_입력을_받지_않는다` |
| 복원 취소 시 비밀번호·파일 버림 | 이미 있음: `SettingsInteractorTest.복원_모달을_취소하면_입력과_오류를_지운다` |
| 늦게 온 파일 선택 무시 | 다시 고른 경우는 이미 있음. 내보내기를 시작한 경우를 `SettingsInteractorTest`에 추가 |
| 복원 뒤 "백업에서 복원" 버튼으로 포커스 | `SettingsRibScreen.test.tsx`에 추가 |
| 비밀번호 변경·계정 삭제 창의 Tab 가두기 | `SettingsRibScreen.test.tsx`에 추가(두 창) |
| 탈퇴 실패 뒤 동기화 경고·오프라인 표시 유지 | 설정 쪽(실패 시 `changed`만 알림)은 이미 있음. Main 쪽을 `MainInteractorTest`에 추가 |
| 바꾼 것 없는 편집은 저장하지 않음 | 이미 있음: `VaultListInteractorTest.doesNotSaveWhenNothingChanged` |
| 보던 항목이 다른 기기에서 지워지면 목록으로 | 이미 있음: `VaultListInteractorTest.goesBackToTheListWhenTheViewedItemIsDeletedElsewhere` |

## 사람의 판단

| 판단 | 내용 |
| :--- | :--- |
| 채택 | 빠진 테스트는 머지 뒤 main에서 채운다(PR #166에서 정함). |

## 검증

| 검증 | 결과 |
| :--- | :--- |
| `:features:settings:tests:jvmTest`, `:features:main:tests:jvmTest` (해당 클래스) | 통과 |
| `npm run check` (Apps/Web) | 통과, 511개 |
| 구현을 깨뜨린 변이 4개(내보내기 시 선택 무효화 제거, 시도 알림에서 경고 지우기, Tab 가두기 끄기, 복원 버튼 포커스 대상 제거) | 각각 새 테스트만 실패 |

## 검증하지 못한 것

1. 공유 테스트는 JVM 대상만 돌렸다. JS·iOS 대상은 CI에서 확인한다.
2. 실제 브라우저의 Tab 이동은 보지 않았다. 테스트는 대화상자 끝에서의 처리만 확인한다.

## AI의 오류와 정정

| 오류 | 발견 | 조치 |
| :--- | :--- | :--- |
| PR #166 대조에서 한국어 테스트 이름으로만 찾아 영어 이름 테스트와 이름이 다른 테스트를 빠졌다고 보고했다. 8개 중 5개가 이미 있었다. | AI, 보강 전 공유 테스트를 다시 읽다가 | 테스트 본문을 읽어 다시 판정하고, 실제로 빠진 것만 보강했다. |
