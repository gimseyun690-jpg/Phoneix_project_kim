# 패러글라이딩 앱 · Flutter

**지도**에서 활공장별 날씨를 비교하고 **비행**에서 경로를 기록합니다. 저장한 경로는 지형 위에서 시간순으로 다시 볼 수 있고, 같은 기록으로 비행일지 초안을 작성할 수 있습니다.

| 화면 | 확인할 동작 | 주요 코드 |
| --- | --- | --- |
| 지도 → 활공장 검색 | 이름과 지역, 풍향 메모를 검색하고 지점별 예보를 확인합니다. | [검색](lib/screens/site_list_screen.dart) · [지점 정보](lib/core/kmz_site_catalog.dart) · [기상 조회](lib/core/live_weather_service.dart) |
| 비행 → 비행 기록 시작 | 위치와 고도를 수집해 기기에 저장합니다. | [기록 관리](lib/core/flight_record_manager.dart) · [위치 필터](lib/core/telemetry_filter.dart) |
| 비행 → 저장된 비행 기록 | 기록 한 건을 열고 경로와 고도 변화를 재생합니다. | [비행 분석](lib/screens/flight_record_detail_screen.dart) · [재생 구간](lib/core/flight_analysis_replay.dart) · [3D 카메라](lib/widgets/flight_analysis_3d_view.dart) |
| 비행 → 저장된 비행 기록 → 비행일지 작성 | 날짜와 비행 기록으로 제목과 본문을 채웁니다. 저장한 일지가 있으면 기존 내용을 엽니다. | [일지 작성](lib/screens/flight_journal_composer_screen.dart) · [자동 입력 테스트](test/flight_journal_composer_screen_test.dart) |

새 일지는 **나만 보기**가 기본값입니다. 현장 메모가 있는 비행이라면 **현장 메모 가져오기**로 본문에 추가할 수 있습니다. 일지 작성 시점의 날씨를 비행 당시의 날씨로 기록하지 않습니다.

## Chrome에서 시작하기

개발 환경은 Flutter 3.41.6 기준입니다. 아래 명령은 모두 `para_project/frontend`에서 실행합니다. [패키지 설정](pubspec.yaml)이 `third_party` 아래의 Mapbox와 Turf를 참조하므로 두 디렉터리도 함께 있어야 합니다.

```sh
flutter --version
flutter pub get
flutter run -d chrome
```

1. 기본 입력된 샘플 계정으로 로그인합니다. 개발 모드는 모의 저장소를 사용합니다.
2. **지도 → 활공장 검색**에서 시연에 나오는 `양평 패러밸리`를 찾습니다.
3. 활공장 이름을 누르면 지도가 해당 지점으로 이동합니다. 현재 풍향·풍속과 이후 세 시간대의 예보를 비교하고, 시간을 눌러 기온과 돌풍을 확인합니다. 주황색 바늘은 바람이 불어오는 방향입니다. 별표로 저장하면 홈의 즐겨찾기에 추가됩니다.
4. 겹친 지점은 숫자로 묶어 표시합니다. 숫자를 누르면 확대됩니다. 지도 설정에서 지형·위성·일반 중 하나를 선택할 수 있습니다. 지형 모드는 멀리서 볼 때 위성 지도를, 확대하면 Esri World Hillshade를 표시합니다.

Chrome은 2D만 지원합니다. 모의 모드에서도 지도와 좌표별 날씨는 외부 데이터를 요청합니다. 기상 등급과 예제 데이터는 참고용입니다.

## Android에서 기록하고 3D로 재생하기

개발 환경은 Flutter 3.41.6, JDK 21, Android SDK Platform 36 기준입니다. Gradle은 Java 경로를 로컬 환경에서 읽습니다. Android 기기나 에뮬레이터를 준비하고 `flutter devices`에서 기기 ID를 확인하세요.

```sh
flutter doctor -v
flutter devices
```

Windows에서 Android 전용으로 개발하는 경우에는 아래처럼 현재 PowerShell 세션에서만 Windows 데스크톱 빌드를 끌 수 있습니다. 디바이스 목록에 표시된 Android 장치를 선택합니다.

```powershell
$env:FLUTTER_WINDOWS = "false"
flutter pub get
flutter devices
```

### Mapbox 설정

| 변수 | 용도 | 전달 위치 |
| --- | --- | --- |
| `MAPBOX_DOWNLOADS_TOKEN` | 비공개 SDK 저장소에서 인증을 요구하는 경우에만 쓰는 다운로드 전용 토큰 | [Gradle](third_party/mapbox_maps_flutter/android/build.gradle)이 읽는 로컬 환경 변수 또는 사용자 Gradle 속성 |
| `MAPBOX_ACCESS_TOKEN` | 앱에서 지도와 3D 지형을 표시할 때 사용하는 공개 액세스 토큰 | [앱 설정](lib/core/app_config.dart)의 `--dart-define` |

공개 배포본은 별도 다운로드 토큰 없이 먼저 빌드합니다. 다운로드 토큰이 필요하다면 빌드 도구에만 전달합니다. 소스와 저장소의 설정 파일에 토큰 값을 기록하지 마세요. 공개 액세스 토큰을 로컬 환경 변수로 설정한 상태에서 아래 명령의 `DEVICE_ID`를 실제 기기 ID로 바꿉니다.

PowerShell

```powershell
flutter run -d DEVICE_ID "--dart-define=MAPBOX_ACCESS_TOKEN=$env:MAPBOX_ACCESS_TOKEN"
```

Bash

```bash
flutter run -d DEVICE_ID "--dart-define=MAPBOX_ACCESS_TOKEN=$MAPBOX_ACCESS_TOKEN"
```

### 재생 화면 확인

1. **비행 → 비행 기록 시작**을 누르고 위치 권한을 허용합니다. 앱을 강제 종료하거나 기기가 백그라운드 위치 수집을 제한하면 기록이 끊길 수 있습니다.
2. **종료하고 분석 보기**로 기록을 저장합니다. 이전 기록은 **비행 → 저장된 비행 기록**에서 한 건을 선택합니다.
3. **3D 보기 → 지형 → 전체화면 → 재생**을 누릅니다. 주황색 점은 현재 재생 위치입니다. **자동 연출**은 선회할 때도 카메라 방향을 유지하고, 선택한 구간의 처음과 끝에서 시야를 넓힙니다. **보조 정보 보기**에서 구간과 시점을 바꿀 수 있습니다.

3D의 **지형**은 Mapbox의 고도 데이터로 산과 계곡에 음영을 입힙니다. 위성 사진은 2D의 **위성**에서 볼 수 있습니다. [리플레이](lib/core/flight_analysis_replay.dart)는 GPS 기록 사이의 위치를 시간에 따라 보간하고, 이동한 거리만큼 경로를 강조합니다. 이륙 전에 한곳에서 기다리면 재생 시간은 흐르지만 경로는 그대로 유지됩니다.

[리플레이 화면](lib/widgets/flight_analysis_replay_section.dart)은 Mapbox 공개 토큰과 시각·위도·경도·고도로 구성된 재생 프레임 두 개 이상이 있어야 3D를 표시합니다. 저장된 경로가 없는 계정에는 예제 비행이 자동으로 생기지 않습니다. 현재 저장소에는 Android 빌드 프로젝트가 포함되어 있고 iOS 빌드 프로젝트는 없습니다.

### 공유와 저장 범위

- **요약 공유**는 비행 요약과 `session`, `track_points`를 담은 JSON 파일을 공유합니다. 위치와 시간이 포함되므로 공유 전에 내용을 확인하세요.
- **리플레이 내보내기**는 현재 장면 이미지를 공유합니다. 앱 내 연속 영상 내보내기와 외부 비행 파일 가져오기 화면은 제공하지 않습니다.
- 비행 기록, 즐겨찾기, [커뮤니티 시제품](lib/core/community_manager.dart)은 기기 저장소를 사용합니다. 다른 기기에 자동 동기화되지 않습니다.

## 서버 연결과 빌드

[앱 진입점](lib/main.dart)에서 Mapbox를 초기화하고 [앱 구성](lib/app.dart)에서 [모의 저장소](lib/repositories/mock_app_repository.dart)와 [API 저장소](lib/repositories/api_app_repository.dart) 중 하나를 선택합니다. 개발 모드는 기본적으로 모의 저장소, 릴리스 모드는 API 저장소를 사용합니다. `USE_MOCK_API`로 선택을 바꿀 수 있습니다.

[로컬 FastAPI를 준비](../README.md)한 뒤 Chrome에서 연결합니다.

```sh
flutter run -d chrome --web-hostname=localhost --web-port=8080 --dart-define=USE_MOCK_API=false --dart-define=API_BASE_URL=http://127.0.0.1:8000/api/v1
```

Android 에뮬레이터에서 개발 PC의 서버에 접속하려면 `API_BASE_URL`에 `http://10.0.2.2:8000/api/v1`을 사용합니다. 실기기는 기기에서 접근할 수 있는 서버 주소가 필요합니다.

아래 명령은 로컬 점검용 APK를 만듭니다. [Android 빌드 설정](android/app/build.gradle.kts)은 릴리스에도 디버그 서명을 사용합니다. 이 예시는 모의 모드로 빌드하며 3D에는 앞서 설명한 공개 토큰을 추가로 전달해야 합니다.

```sh
flutter build apk --release --dart-define=USE_MOCK_API=true
```

## 테스트

```sh
flutter test
```

주요 테스트는 [KMZ 지점 변환](test/kmz_site_catalog_test.dart), [위치 필터](test/telemetry_filter_test.dart), [기록 저장](test/flight_record_manager_test.dart), [리플레이 계산](test/flight_analysis_replay_test.dart)입니다. 실제 지형 표시와 위치 권한 동작은 Android 환경에서 별도로 확인합니다.
