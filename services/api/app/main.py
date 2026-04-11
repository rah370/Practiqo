from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.config import get_settings
from app.routers import admin, auth_me, health, instructor, procedures, sessions, users, ws

app = FastAPI(
    title="Practiqo API",
    description="Clinical skills training: procedures, sessions, scoring.",
    version="0.2.1",
)

_settings = get_settings()
_origins = (
    [o.strip() for o in _settings.cors_origins.split(",") if o.strip()]
    if _settings.cors_origins != "*"
    else ["*"]
)
app.add_middleware(
    CORSMiddleware,
    allow_origins=_origins,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(health.router, tags=["health"])
app.include_router(auth_me.router, prefix="/auth", tags=["auth"])
app.include_router(procedures.router, prefix="/procedures", tags=["procedures"])
app.include_router(sessions.router, prefix="/sessions", tags=["sessions"])
app.include_router(users.router, prefix="/users", tags=["users"])
app.include_router(instructor.router, prefix="/instructor", tags=["instructor"])
app.include_router(admin.router, prefix="/admin", tags=["admin"])
app.include_router(ws.router, prefix="/ws", tags=["websocket"])


@app.get("/")
def root():
    return {"service": "practiqo-api", "docs": "/docs"}
