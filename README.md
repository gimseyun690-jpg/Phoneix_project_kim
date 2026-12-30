# 패러글라이딩 브리핑 · 57초 시연

[![3D 비행 장면으로 시작해 활공장별 바람, 실제 비행 기록과 비행일지 초안을 보여 주는 57초 무음 시연](para_project/docs/demo/flight-demo.webp)](para_project/docs/demo/README.md)

**Android 앱 · 무음** · [구간별 설명](para_project/docs/demo/README.md) · [원본 MP4 다운로드](https://github.com/gimseyun690-jpg/Phoneix_project_kim/raw/refs/heads/main/para_project/docs/demo/flight-demo.mp4) · [앱 실행 방법](para_project/frontend/README.md)

**00:00** 3D 비행 · **00:05** 활공장과 바람 · **00:26** 비행 기록 · **00:30** 3D 리플레이 · **00:49** 일지 초안

## 한 시간 뒤에도 교육생이 비행할 수 있을까?

진코리아 패러글라이딩 아카데미에서 교육을 받을 때, 이사님이 수업 일정을 정하려고 지도와 날씨 앱을 오가며 같은 활공장의 바람을 여러 번 확인하는 모습을 봤습니다. 숙련자에게 괜찮은 바람도 교육생에게는 부담이 될 수 있어, 수업 직전까지 풍향과 풍속을 살펴야 했습니다.

그래서 활공장을 고르면 **현재 바람과 앞으로 세 시간의 예보**를 한 화면에서 비교할 수 있는 Flutter 앱을 만들었습니다. 비행을 마친 뒤에는 저장된 기록으로 **3D 경로**를 다시 보고 **비행일지 초안**을 작성할 수 있습니다.

한성대학교 패러글라이딩 동아리 **피닉스 회장**으로 활동하며 비행자들의 불편을 가까이에서 접했습니다. 동국대학교 패러글라이딩 동아리 **바람소리 회장**, 피닉스 졸업 선배님, **진코리아 패러글라이딩 아카데미 대표**이자 진글라이더 총판 이사님께 의견을 구하며 기능을 다듬었습니다.

### 비행 전에는 지도에서 바람을 확인합니다

[대한패러글라이딩협회의 활공장 지도](https://www.kpga.or.kr/content/?m_code=location2&p_code=gameitem)에서 받은 KMZ 파일을 변환해 **141개 지점**을 지도에 표시했습니다. 지점을 고르면 해당 좌표의 풍향과 풍속을 조회합니다.

처음에는 활공장을 고른 뒤 아래로 스크롤해야 시간별 예보가 보였습니다. 수업 시간까지 바람이 어떻게 달라질지 바로 비교할 수 있도록 **현재 바람과 다음 세 시간의 예보**를 지도 아래 한 줄에 모았습니다. 시간을 누르면 풍향계와 함께 기온, 풍속, 예상 돌풍도 바뀝니다.

### 비행 후에는 지형과 경로를 함께 봅니다

동아리원들은 평소 쓰던 SportsTrackLive에서 3D 지형을 볼 수 있는 점을 장점으로 꼽았습니다. 어느 능선 옆에서 선회했는지 확인할 수 있도록 Android 앱에 Mapbox 기반 3D 리플레이를 추가했습니다.

제 비행 기록을 두 가지 방식으로 재생해 보니, 선회할 때 카메라까지 따라 돌면 주변 능선을 놓치기 쉬웠습니다. 그래서 **카메라 방향을 고정한 채 비행 경로를 따라가도록** 바꿨습니다.

이륙을 기다린 시간도 비행 기록에 들어 있었습니다. **재생 시간과 이동 거리를 따로 계산**해 제자리에 있을 때는 시간이 흘러도 경로가 늘어나지 않게 했습니다. 대기 중 거리 표시와 선회 중 카메라 방향은 [자동 테스트](para_project/frontend/test/flight_analysis_replay_test.dart)로 확인합니다.

### 비행 기록으로 일지 초안을 채웁니다

피닉스에서 비행을 가르쳐 주시는 졸업 선배님은 비행 후 일지 작성을 늘 강조하셨습니다. 비행 시간과 거리, 최고 고도는 이미 앱에 남아 있습니다. 부원들이 이 숫자들을 따로 찾아 옮겨 적지 않아도 되도록 비행 기록과 일지 작성을 연결했습니다.

[시연 영상의 마지막 8초](para_project/docs/demo/README.md)에서 9월 12일 기록의 **비행일지 작성**을 누르면 제목과 다음 두 문장이 자동으로 채워집니다.

> 29분 27초 동안 7.7km를 이동했습니다. 15:34에 최고 고도 887m를 기록했습니다.

부원들은 초안을 고치거나 그날 배운 점과 사진을 덧붙일 수 있습니다. 새 일지는 기본적으로 나만 볼 수 있고, 비행 중 남긴 메모는 원할 때만 본문에 가져옵니다.

## 범위를 줄인 기준과 다음 단계

커뮤니티는 시제품까지 만들었지만 초기 사용자가 많지 않을 것으로 보고, 나중에 많은 사람이 쓰게 되면 확장하려고 우선순위를 미뤘습니다. 안전과 연결되는 [비행 판단](para_project/backend/app/services/assessment.py)은 LLM에 맡기지 않고 조종자의 숙련도와 활공장별 풍향·풍속·돌풍·강수 기준에 따라 계산했고, 일지 초안에도 작성 시점 날씨가 섞이지 않도록 실제 비행 기록에서 확인할 수 있는 정보만 채웠습니다.

현재는 기기 로컬 저장과 전경 추적 중심의 Android 시제품입니다. 다음에는 비행 중 화면이 꺼져도 경로 기록이 끊기지 않도록 백그라운드 추적을 보완하고, 비행 당시의 기상 정보를 기록과 함께 저장해 비행 전후 흐름을 하나로 이어 보려 합니다.

## 구현 살펴보기

| 단계 | 동작 | 관련 코드 |
| --- | --- | --- |
| 비행 전 | 지점 좌표로 Open-Meteo 예보 조회 | [KMZ 변환](para_project/frontend/tool/import_kmz_sites.py) · [지점 선택](para_project/frontend/lib/screens/site_list_screen.dart) · [날씨 조회](para_project/frontend/lib/core/live_weather_service.dart) · [시간별 비교](para_project/frontend/lib/widgets/wind_briefing.dart) |
| 비행 중 | 오프라인에서도 위치와 고도 저장 | [기록 저장](para_project/frontend/lib/core/flight_record_manager.dart) · [위치 필터](para_project/frontend/lib/core/telemetry_filter.dart) |
| 비행 후 | 시간에 맞춰 3D 지형 위에서 경로 재생 | [재생 계산](para_project/frontend/lib/core/flight_analysis_replay.dart) · [3D 지도](para_project/frontend/lib/widgets/flight_analysis_3d_view.dart) |
| 일지 작성 | 초안 자동 입력과 수정 내용 보존 | [분석 요약](para_project/frontend/lib/core/flight_analysis_summary.dart) · [비행일지 작성](para_project/frontend/lib/screens/flight_journal_composer_screen.dart) · [자동 입력 테스트](para_project/frontend/test/flight_journal_composer_screen_test.dart) |

## Chrome에서 둘러보기

Flutter와 Chrome이 설치된 환경에서 저장소 루트 기준으로 실행합니다. 개발 모드는 샘플 계정과 예제 데이터를 사용하므로 별도 서버가 필요 없습니다.

```sh
cd para_project/frontend
flutter pub get
flutter run -d chrome
```

로그인 화면에 입력된 샘플 계정으로 접속해 **지도 → 활공장 검색**에서 원하는 지점을 찾아보세요. 이름을 누르면 지도가 그 위치로 이동하고, 시간대를 누르면 풍향계, 기온, 풍속이 함께 바뀝니다.

- 협회 자료에서 변환한 141개 지점과 [FastAPI의 예제 활공장](para_project/backend/app/services/seeds.py) 4곳은 구분해 표시합니다.
- 지도와 좌표별 날씨를 불러오려면 인터넷 연결이 필요합니다. Chrome은 2D를 지원합니다. 3D 재생에는 Android 기기, Mapbox 설정과 저장된 경로가 필요합니다.
- 이 프로젝트는 미출시 시제품입니다. 날씨와 [규칙 기반 평가](para_project/backend/app/services/assessment.py)는 참고 정보이며 실제 비행 가능 여부를 보장하지 않습니다.

[앱 실행 및 테스트](para_project/frontend/README.md) · [FastAPI와 데이터베이스 설정](para_project/README.md) · [시스템 구성](para_project/docs/overview.md)

## 동작 확인

`para_project/frontend`에서 `flutter test`로 기록 저장·삭제, 위치 오차 처리, 고도 보정과 화면 렌더링을 확인합니다. 정적 분석은 `flutter analyze lib test`로 실행합니다. 테스트에는 예시 좌표를 사용합니다. 시연에 쓰인 개인 비행 기록의 원본 파일은 저장소에 포함하지 않았습니다.
