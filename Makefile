# Practiqo local dev — Postgres + API (Docker), then Flutter student app.
# Usage: make help

.PHONY: help setup-env up down wait-api logs \
	flutter-android flutter-ios flutter-macos \
	dev-android dev-ios openapi-export api-test

help:
	@echo "Practiqo dev targets:"
	@echo "  make setup-env     Copy services/api/.env from example if missing; enable DEV_AUTH_BYPASS"
	@echo "  make up            docker compose up --build -d"
	@echo "  make down          docker compose down"
	@echo "  make wait-api      Block until http://127.0.0.1:8000/health responds"
	@echo "  make logs          docker compose logs -f api"
	@echo "  make flutter-android   flutter run (API at 10.0.2.2 — Android emulator)"
	@echo "  make flutter-ios       flutter run (API at 127.0.0.1 — iOS Simulator)"
	@echo "  make flutter-macos     flutter run -d macos (API at 127.0.0.1)"
	@echo "  make dev-android   up + wait-api + flutter-android"
	@echo "  make dev-ios       up + wait-api + flutter-ios"
	@echo "  make openapi-export  Write services/api/openapi.json from the FastAPI app"
	@echo "  make api-test      pytest in services/api (integration tests need Postgres + alembic)"

setup-env:
	@test -f services/api/.env || (cp services/api/.env.example services/api/.env && echo "Created services/api/.env")
	@perl -i -pe 's/^DEV_AUTH_BYPASS=.*/DEV_AUTH_BYPASS=true/' services/api/.env
	@echo "DEV_AUTH_BYPASS=true in services/api/.env (local dev only)."

up:
	docker compose up --build -d

down:
	docker compose down

wait-api:
	@echo "Waiting for API at http://127.0.0.1:8000/health ..."
	@bash -c 'until curl -sf http://127.0.0.1:8000/health >/dev/null; do sleep 2; done'
	@echo "API is up."

logs:
	docker compose logs -f api

flutter-android:
	cd apps/student-mobile && flutter pub get && \
		flutter run --dart-define=PRACTIQO_API=http://10.0.2.2:8000

flutter-ios:
	cd apps/student-mobile && flutter pub get && \
		flutter run --dart-define=PRACTIQO_API=http://127.0.0.1:8000

flutter-macos:
	cd apps/student-mobile && flutter pub get && \
		flutter run -d macos --dart-define=PRACTIQO_API=http://127.0.0.1:8000

dev-android: setup-env up wait-api flutter-android

dev-ios: setup-env up wait-api flutter-ios

openapi-export:
	cd services/api && PYTHONPATH=. python3 scripts/export_openapi.py -o openapi.json

api-test:
	cd services/api && python3 -m pytest tests/ -q
