# 패러글라이딩 브리핑

진코리아 패러글라이딩 아카데미에서 교육받을 때, 비행 일정을 정하기 위해 지도와 날씨 앱을 수시로 오가는 모습을 봤습니다. 그래서 활공장을 고르면 **시간대별 바람**을 한 화면에서 비교할 수 있는 Flutter 앱을 만들었습니다. 비행 후에는 같은 기록으로 **3D 경로**를 다시 보고 **비행일지 초안**을 자동으로 채웁니다.

**[▶ 57초 시연 보기](para_project/docs/demo/README.md)** · [원본 MP4 다운로드](https://github.com/gimseyun690-jpg/Phoneix_project_kim/raw/refs/heads/main/para_project/docs/demo/flight-demo.mp4) · Android 시제품 · 무음

[![시간대별 바람, 실제 비행 경로를 따라가는 3D 리플레이, 기록을 자동으로 옮겨 주는 비행일지 초안. 누르면 전체 시연이 열립니다.](para_project/docs/demo/overview.webp)](para_project/docs/demo/README.md)

## 한 시간 뒤에도 교육생이 비행할 수 있을까?

숙련자에게 괜찮은 바람도 교육생에게는 부담이 될 수 있습니다. 바람이 바뀌면 수업을 취소해야 할 때도 있어 같은 활공장의 풍향과 풍속을 여러 번 확인했습니다. 비행이 끝나면 기록은 또 다른 곳에서 관리했습니다.

한성대학교 패러글라이딩 동아리 **피닉스 회장**으로 활동하며 비행자들의 불편을 가까이에서 접했습니다. 동국대학교 패러글라이딩 동아리 **바람소리 회장**, 피닉스 졸업 선배님, **진코리아 패러글라이딩 아카데미 대표**이자 진글라이더 총판 이사님께 의견을 구하며 기능을 다듬었습니다.

### 비행 전에는 지도에서 바람을 확인합니다

아카데미 대표님은 국내 비행장 정보를 담으려면 [대한패러글라이딩협회의 활공장 지도](https://www.kpga.or.kr/content/?m_code=location2&p_code=gameitem)를 살펴보라고 조언했습니다. 지도 자료의 KMZ 파일을 변환해 **141개 지점**을 반영하고, 지도에서 지점을 고르면 해당 좌표의 풍향·풍속과 예보를 별도로 조회하도록 만들었습니다. 대표님께 다시 보여드렸을 때 이전보다 확인하기 편해졌다는 의견을 들었습니다.

처음에는 활공장을 고른 뒤 아래로 스크롤해야 시간별 예보가 보였습니다. 수업 시간까지 바람이 어떻게 달라질지 바로 비교할 수 있도록 **현재 바람과 다음 세 시간의 예보**를 지도 아래 한 줄에 모았습니다. 시간을 누르면 풍향계와 함께 기온, 풍속, 예상 돌풍도 바뀝니다.

### 비행 후에는 지형과 경로를 함께 봅니다

기존 2D 비행 경로를 본 바람소리 회장은 비행을 직관적으로 돌아보려면 3D 지형 위에서 경로를 따라볼 수 있으면 좋겠다고 했습니다. SportsTrackLive 등 기존 앱을 직접 사용해 보고, AI와 함께 Android에서 Mapbox 기반 3D 리플레이를 빠르게 구현해 다시 보여드렸습니다. 경로를 더 직관적으로 이해할 수 있다는 긍정적인 반응을 들었습니다.

실제 기록을 재생해 보니 이륙을 기다린 시간도 기록에 들어 있었습니다. 그래서 **재생 시간과 이동 거리를 따로 계산**했습니다. 제자리에 있으면 시간이 흘러도 경로는 늘어나지 않습니다. 선회할 때는 카메라 방향을 유지해 어느 능선 옆을 도는지 놓치지 않도록 했습니다.

### 비행일지에 기록을 옮겨 적는 시간을 줄였습니다

피닉스에서 비행을 가르쳐 주시는 졸업 선배님은 비행 후 일지 작성을 늘 강조하셨습니다. 비행 시간과 거리, 최고 고도는 이미 앱에 남아 있습니다. 부원들이 이 숫자들을 따로 찾아 옮겨 적지 않아도 되도록 비행 기록과 일지 작성을 연결했습니다.

[시연 영상의 마지막 8초](para_project/docs/demo/README.md)에서 9월 12일 기록의 **비행일지 작성**을 누르면 제목과 다음 두 문장이 자동으로 채워집니다.

> 29분 27초 동안 7.7km를 이동했습니다. 15:34에 최고 고도 887m를 기록했습니다.

부원들은 초안을 고치거나 그날 배운 점과 사진을 덧붙일 수 있습니다. 새 일지는 기본적으로 나만 볼 수 있고, 비행 중 남긴 메모는 원할 때만 본문에 가져옵니다.

## AI와 작업한 방식

제가 현장에서 들은 의견을 바탕으로 기능의 우선순위와 화면 흐름을 정해 명세를 작성했고, 코드 구현 대부분은 AI에 맡겼습니다. 3D 화면은 실제 비행 기록으로 이전 버전과 수정 버전을 비교하면서 현재 위치와 선회 경로가 더 잘 보이는 쪽을 골랐습니다. 이륙 대기 중 거리 표시와 선회 중 카메라 방향은 [자동 테스트](para_project/frontend/test/flight_analysis_replay_test.dart)로도 확인합니다.

## 출시를 보류한 이유

커뮤니티는 시제품까지 만들었지만 꾸준히 글을 올릴 사람이 적을 것으로 보고 우선순위를 낮췄습니다. 예상 이용 규모로는 서버와 지도 API 비용을 감당하기 어렵다고 판단해 앱 출시도 보류했습니다. 실제 재사용률과 운영 비용은 아직 검증하지 못했습니다.

다시 시작한다면 동아리원들이 다음 비행 때도 같은 활공장의 예보를 찾아보는지, 비행 한 번에 지도와 예보를 몇 번 불러오는지부터 확인하겠습니다.

## 구현 살펴보기

| 단계 | 동작 | 관련 코드 |
| --- | --- | --- |
| 비행 전 | 지점을 선택하면 좌표로 Open-Meteo 예보를 조회합니다. | [KMZ 변환](para_project/frontend/tool/import_kmz_sites.py) · [지점 선택](para_project/frontend/lib/screens/site_list_screen.dart) · [날씨 조회](para_project/frontend/lib/core/live_weather_service.dart) · [시간별 비교](para_project/frontend/lib/widgets/wind_briefing.dart) |
| 비행 중 | 네트워크 연결과 관계없이 위치와 고도를 기기에 기록합니다. | [기록 저장](para_project/frontend/lib/core/flight_record_manager.dart) · [위치 필터](para_project/frontend/lib/core/telemetry_filter.dart) |
| 비행 후 | 기록 사이의 위치를 시간에 맞춰 계산하고 3D 지형 위에 표시합니다. | [재생 계산](para_project/frontend/lib/core/flight_analysis_replay.dart) · [3D 지도](para_project/frontend/lib/widgets/flight_analysis_3d_view.dart) |
| 일지 작성 | 저장된 비행에서 제목과 본문을 채우고, 다시 열 때는 직접 수정한 글을 유지합니다. | [분석 요약](para_project/frontend/lib/core/flight_analysis_summary.dart) · [비행일지 작성](para_project/frontend/lib/screens/flight_journal_composer_screen.dart) · [자동 입력 테스트](para_project/frontend/test/flight_journal_composer_screen_test.dart) |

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
