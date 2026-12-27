# 패러글라이딩 비행 준비와 기록

활공장 검색, 바람 확인, 비행 기록 관리에 각각 다른 도구를 쓰는 모습을 보고 만든 Flutter 앱입니다. 이륙장을 선택하면 그 지점의 예보를 볼 수 있고, 비행을 마치면 저장한 경로를 지형 위에서 다시 살펴볼 수 있습니다.

| 단계 | 앱에서 하는 일 | 구현 |
| --- | --- | --- |
| 비행 전 | 이륙장을 찾아 좌표별 풍향과 풍속, 시간대별 예보를 확인합니다. | [지점 선택](para_project/frontend/lib/screens/site_list_screen.dart) · [날씨 조회](para_project/frontend/lib/core/live_weather_service.dart) |
| 비행 중 | 위치와 고도를 기록하고 네트워크 연결과 관계없이 기기에 저장합니다. | [위치 기록과 저장](para_project/frontend/lib/core/flight_record_manager.dart) |
| 비행 후 | 경로와 고도 변화를 시간순으로 재생합니다. Android에서는 3D 지형 위에서 구간별로 시점을 바꿔 봅니다. | [재생 데이터](para_project/frontend/lib/core/flight_analysis_replay.dart) · [3D 카메라](para_project/frontend/lib/widgets/flight_analysis_3d_view.dart) |

## Chrome에서 둘러보기

Flutter와 Chrome이 설치된 환경에서 저장소 루트 기준으로 실행합니다. 개발 모드는 샘플 계정과 예제 데이터를 사용하므로 별도 서버가 필요 없습니다.

```sh
cd para_project/frontend
flutter pub get
flutter run -d chrome
```

로그인 화면에 입력된 샘플 계정으로 접속해 **지도 → 사이트 목록**에서 `사곡`을 검색해 보세요. 같은 이름의 이륙장이 세 곳 나옵니다. 각 지점의 풍향 메모는 북서, 동풍, 남서로 다릅니다. 앱은 이름이 같아도 지점별로 구분하고, **사이트 상세**에서 선택한 좌표의 날씨를 조회합니다.

- [KMZ 변환 도구](para_project/frontend/tool/import_kmz_sites.py)로 만든 지점 데이터는 141건입니다. [FastAPI의 예제 활공장](para_project/backend/app/services/seeds.py) 4곳과 구분해 표시합니다.
- 지도와 좌표별 날씨를 불러오려면 인터넷 연결이 필요합니다. Chrome은 2D를 지원합니다. 3D 재생에는 Android 기기, Mapbox 설정과 저장된 경로가 필요합니다.
- 이 프로젝트는 미출시 시제품입니다. 날씨와 [규칙 기반 평가](para_project/backend/app/services/assessment.py)는 참고 정보이며 실제 비행 가능 여부를 보장하지 않습니다.

[앱 실행 및 테스트](para_project/frontend/README.md) · [FastAPI와 데이터베이스 설정](para_project/README.md) · [시스템 구성](para_project/docs/overview.md)

## 동작 확인

`para_project/frontend`에서 `flutter test`로 기록 저장·삭제, 위치 오차 처리, 고도 보정과 화면 렌더링을 확인합니다. 정적 분석은 `flutter analyze lib test`로 실행합니다. 테스트에는 예시 좌표를 사용하며 개인의 비행 기록은 포함하지 않습니다.
