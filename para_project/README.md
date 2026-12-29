# 패러글라이딩 비행 준비와 기록

**[▶ 57초 시연 보기](docs/demo/README.md)** · [프로젝트를 만든 이유와 개발 과정](../README.md) · [원본 MP4 다운로드](https://github.com/gimseyun690-jpg/Phoneix_project_kim/raw/refs/heads/main/para_project/docs/demo/flight-demo.mp4)

동아리원이 활공장을 선택해 기상을 확인하고, 비행을 마친 뒤 기기에 저장한 기록으로 경로와 고도 변화를 다시 보고 비행일지 초안을 작성하는 시제품입니다. Flutter 앱은 서버 없이 실행할 수 있습니다. FastAPI를 연결하면 예제 활공장별 기상 기준과 조종 수준에 따라 평가 근거를 비교할 수 있습니다.

[![시간대별 예보, 3D 비행 경로, 자동으로 채운 비행일지 초안. 누르면 57초 무음 시연이 열립니다.](docs/demo/overview.webp)](docs/demo/README.md)

| 기능 | 코드에서 확인할 내용 |
| --- | --- |
| [활공장과 날씨](frontend/lib/screens/korea_maps_screen.dart) | [KMZ에서 변환한 지점](frontend/lib/core/kmz_site_catalog.dart)과 서버에 등록된 활공장을 구분해 좌표별 예보를 조회합니다. |
| [비행 기록](frontend/lib/core/flight_record_manager.dart) | 위치와 고도를 기기에 저장하고 경로를 JSON 파일로 공유합니다. |
| [리플레이](frontend/lib/widgets/flight_analysis_replay_section.dart) | 2D 경로를 재생하거나 Android에서 Mapbox 3D 지형과 자동 카메라를 사용합니다. |
| [비행일지](frontend/lib/screens/flight_journal_composer_screen.dart) | 기록 시간과 거리, 최고 고도를 초안에 채웁니다. 현장 메모와 사진을 추가해 기기에 저장할 수 있습니다. |
| [활공장 평가](backend/app/services/assessment.py) | FastAPI가 사이트별 기준, 저장된 기상 관측값, 조종 수준에 따라 점수와 사유를 계산합니다. |

## 앱만 실행하기

저장소 루트에서 실행합니다. Flutter와 Chrome이 필요합니다.

```sh
cd para_project/frontend
flutter pub get
flutter run -d chrome
```

기본 입력된 샘플 계정으로 **로그인 → 지도 → 활공장 검색**에 들어가 `양평 패러밸리`를 찾습니다. 이름을 누르면 지도에서 현재 바람과 이후 세 시간의 예보를 비교할 수 있습니다. 즐겨찾기에 추가하면 다음에는 홈에서 바로 열 수 있습니다.

Chrome은 2D로 동작합니다. **비행 → 저장된 비행 기록**에는 직접 기록한 경로가 표시됩니다. 샘플 계정에는 실제 비행 경로가 포함되지 않습니다. [Android 실행과 3D 설정](frontend/README.md)을 참고하세요.

## 데이터가 오는 곳

- **계정과 운영 정보**는 [모의 저장소](frontend/lib/repositories/mock_app_repository.dart) 또는 [API 저장소](frontend/lib/repositories/api_app_repository.dart)가 제공합니다. 개발 모드는 모의 저장소를 기본으로 사용합니다. 홈, 등록 활공장, 훈련 기록과 공지가 여기에 해당합니다.
- **지도와 예보**는 모의 모드에서도 인터넷을 사용합니다. [기상 조회 코드](frontend/lib/core/live_weather_service.dart)는 선택한 좌표로 Open-Meteo에 요청합니다. 등록 비행장 자료로 대체한 값은 실황과 구분합니다. 지정한 좌표의 예보를 받지 못하면 지도에 미수신으로 표시합니다. 풍향 정보가 빠진 경우에도 북풍(0°)과 구분합니다.
- **비행 경로**는 기기에 저장합니다. API를 연결해도 서버와 자동 동기화되지 않습니다. 위치 권한이 필요하며 앱 종료나 기기의 백그라운드 제한으로 기록이 중단될 수 있습니다.

> 앱의 기상 정보와 등급은 참고용입니다. 등록 활공장에 대한 API 평가에는 데이터베이스의 최신 스냅샷을 사용합니다. 예제 데이터로 산출한 등급은 실제 비행 가능 여부를 나타내지 않습니다.

## FastAPI 연결하기

Python 3.11과 별도의 개발용 데이터베이스를 기준으로 설명합니다. 각 단계는 **저장소 루트**에서 새 터미널을 열고 시작합니다. 데이터베이스는 아래 두 방법 중 하나를 선택합니다.

### 1. 데이터베이스 선택

**SQLite로 시작하기** — `para_project/.env`와 시스템 환경에 `DATABASE_URL` 설정이 없으면 [기본 설정](backend/app/core/config.py)에 따라 `backend/dev.db`를 사용합니다. 별도 DB 설치 없이 2단계로 이동합니다.

**PostgreSQL 16으로 시작하기** — Docker Compose를 준비합니다. 아래 명령은 기존 `.env`가 없는 새 작업 폴더 기준입니다. 기존 설정이 있다면 파일을 덮어쓰지 말고 [환경 변수 예시](.env.example)와 [Compose 설정](docker-compose.yml)을 비교하세요.

PowerShell

```powershell
Set-Location para_project
if (-not (Test-Path -LiteralPath .env)) { Copy-Item -LiteralPath .env.example -Destination .env }
docker compose up -d postgres
docker compose exec postgres pg_isready -U postgres -d paragliding_mvp
```

Bash 또는 WSL

```bash
cd para_project
test -e .env || cp .env.example .env
docker compose up -d postgres
docker compose exec postgres pg_isready -U postgres -d paragliding_mvp
```

`pg_isready`가 `accepting connections`를 반환하면 다음 단계로 이동합니다.

### 2. 의존성 설치와 서버 실행

> **시드 실행 전 확인**  [시드 함수](backend/app/services/seeds.py)는 연결된 데이터베이스에서 기존 사용자, 활공장, 날씨, 평가, 훈련 기록과 공지를 삭제하고 예제 데이터를 채웁니다. 새 개발용 DB에서 한 번만 실행하세요. 데이터를 유지하려면 `scripts/seed.py` 실행 줄을 건너뜁니다.

PowerShell

```powershell
Set-Location para_project
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r backend/requirements.txt
Set-Location backend
..\.venv\Scripts\python.exe -m alembic upgrade head
..\.venv\Scripts\python.exe scripts/seed.py
..\.venv\Scripts\python.exe -m uvicorn app.main:app --reload
```

Bash 또는 WSL

```bash
cd para_project
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r backend/requirements.txt
cd backend
python -m alembic upgrade head
python scripts/seed.py
python -m uvicorn app.main:app --reload
```

브라우저로 `http://127.0.0.1:8000/health`를 열어 `{"status":"ok"}`를 확인합니다. `http://127.0.0.1:8000/docs`에서 각 API의 입력과 응답을 시험할 수 있습니다.

### 3. Flutter에서 로컬 API 사용

서버를 실행한 상태로 새 터미널을 엽니다. 아래 명령은 기본 허용 출처인 `http://localhost:8080`에 맞춰 웹 포트를 고정합니다.

```sh
cd para_project/frontend
flutter pub get
flutter run -d chrome --web-hostname=localhost --web-port=8080 --dart-define=USE_MOCK_API=false --dart-define=API_BASE_URL=http://127.0.0.1:8000/api/v1
```

`.env`는 서버가 읽습니다. Flutter의 [실행 설정](frontend/lib/core/app_config.dart)은 `--dart-define`으로 전달합니다. 다른 웹 주소나 포트를 사용하면 서버의 `ALLOWED_ORIGINS`에도 해당 출처를 추가하고 서버를 다시 시작합니다.

## 예제 데이터와 API

[시드 스크립트](backend/scripts/seed.py)는 사용자 2명, 활공장 4곳, 활공장별 기준과 날씨 스냅샷 각 4건, 훈련 기록 3건과 공지 3건을 구성합니다. [로그인 화면](frontend/lib/screens/login_screen.dart)에 일반 사용자와 관리자용 샘플 계정이 표시됩니다. 인증은 로컬 시연용입니다.

예제 활공장은 양평 패러밸리, 단양 리지포인트, 제주 코스탈 클리프, 문경 활공랜드입니다. 앱에 포함된 [KMZ 변환 데이터 141건](frontend/assets/data/kmz_paragliding_sites.json)은 별도입니다.

[API 라우터](backend/app/api/router.py)의 공통 경로는 `/api/v1`입니다.

| 기능 | 경로 |
| --- | --- |
| 로그인 · 홈 | `POST /auth/login` · `GET /home` |
| 활공장 | `GET /sites` · `GET /sites/{site_id}` |
| 기상 · 평가 | `GET /weather/sites/{site_id}/latest` · `GET /assessments/sites/{site_id}` |
| 훈련 기록 | `GET /training-logs` · `POST /training-logs` |
| 공지 | `GET /notices` · `GET /notices/{notice_id}` |
| 관리 | `POST /admin/site-rules` · `PUT /admin/site-rules/{site_id}` · `POST /admin/notices` · `PUT /admin/notices/{notice_id}` |

예를 들어 `http://127.0.0.1:8000/api/v1/assessments/sites/3?pilot_level=beginner`에서 `pilot_level`을 `intermediate` 또는 `advanced`로 바꿔 봅니다. [평가 함수](backend/app/services/assessment.py)는 100점에서 시작해 풍향, 평균 풍속, 돌풍과 편차, 강수, 초급 제한에 따라 감점합니다. 응답에는 `score`, `status`(`good` · `caution` · `bad`), `reasons`, `summary_text`가 포함됩니다.

[서버 진입점](backend/app/main.py) · [샘플 요청과 응답](backend/sample_responses/) · [구조 설명](docs/overview.md) · [앱 테스트](frontend/README.md)
