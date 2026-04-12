from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    database_url: str = "postgresql+psycopg2://practiqo:practiqo@localhost:5432/practiqo"
    supabase_jwt_secret: str = ""
    supabase_jwt_audience: str = "authenticated"
    dev_auth_bypass: bool = False
    dev_bypass_user_id: str = "00000000-0000-4000-8000-000000000001"
    dev_bypass_email: str = "dev@practiqo.local"
    dev_bypass_role: str = "admin"
    cors_origins: str = "*"
    # When true, WebSocket landmark stream writes throttled feedback_events (audit / debugging).
    persist_landmark_ticks: bool = False
    landmark_tick_interval_ms: int = 10_000
    # REST POST /sessions/{id}/frame-event — max requests per client IP per second (0 = disabled).
    frame_event_rate_per_second: int = 30
    # WebSocket landmark messages per session per second (0 = disabled).
    ws_landmarks_rate_per_second: int = 45


@lru_cache
def get_settings() -> Settings:
    return Settings()
