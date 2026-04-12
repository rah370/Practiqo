import json
import logging
import uuid
from typing import Any, Optional

from fastapi import APIRouter, WebSocket, WebSocketDisconnect

from app.auth.jwt import safe_decode
from app.config import get_settings
from app.db.session import SessionLocal
from app.models.feedback_event import FeedbackEvent
from app.models.session import Session as PractiqoSession
from app.services.rate_limit import allow_message
from app.services.rule_engine import process_landmark_frame
from app.services.user_sync import get_or_create_dev_user, upsert_user_from_jwt

router = APIRouter()
log = logging.getLogger(__name__)

_last_log_ms: dict[str, int] = {}
_last_tick_ms: dict[str, int] = {}


@router.websocket("/sessions/{session_id}/landmarks")
async def landmarks_stream(websocket: WebSocket, session_id: str):
    await websocket.accept()
    token: Optional[str] = websocket.query_params.get("access_token")
    db = SessionLocal()
    try:
        settings = get_settings()
        if settings.dev_auth_bypass:
            user = get_or_create_dev_user(db, settings)
        else:
            if not token:
                await websocket.close(code=4401)
                return
            payload = safe_decode(token)
            if not payload:
                await websocket.close(code=4401)
                return
            user = upsert_user_from_jwt(db, payload)

        try:
            sid = uuid.UUID(session_id)
        except ValueError:
            await websocket.close(code=4400)
            return
        sess = db.get(PractiqoSession, sid)
        if sess is None or sess.user_id != user.id:
            await websocket.close(code=4403)
            return

        await websocket.send_json({"type": "ready", "session_id": str(sid)})

        while True:
            data: Any = await websocket.receive_json()
            if not isinstance(data, dict):
                await websocket.send_json({"type": "error", "detail": "expected JSON object"})
                continue
            if data.get("type") != "landmarks":
                await websocket.send_json({"type": "error", "detail": "unknown message type"})
                continue
            t_ms = data.get("timestamp_ms")
            if not isinstance(t_ms, int):
                await websocket.send_json({"type": "error", "detail": "timestamp_ms required"})
                continue
            if settings.ws_landmarks_rate_per_second > 0:
                rl_key = f"ws:{sid}"
                if not allow_message(rl_key, settings.ws_landmarks_rate_per_second):
                    await websocket.send_json(
                        {"type": "error", "detail": "rate limit exceeded", "timestamp_ms": t_ms}
                    )
                    continue
            key = str(sid)
            pl = data.get("pose_landmarks")
            pose_n = len(pl) if isinstance(pl, list) else 0
            hands = data.get("hands_landmarks")
            hn = len(hands) if isinstance(hands, list) else 0
            if t_ms - _last_log_ms.get(key, 0) > 2000:
                _last_log_ms[key] = t_ms
                log.info("landmarks session=%s t_ms=%s pose_pts=%s hands=%s", sid, t_ms, pose_n, hn)
            if settings.persist_landmark_ticks:
                interval = max(1000, settings.landmark_tick_interval_ms)
                if t_ms - _last_tick_ms.get(key, 0) >= interval:
                    _last_tick_ms[key] = t_ms
                    db.add(
                        FeedbackEvent(
                            session_id=sid,
                            step_id=None,
                            event_type="landmark_tick",
                            message=json.dumps({"pose_landmarks": pose_n, "hands": hn}),
                            timestamp_ms=t_ms,
                            severity="info",
                        )
                    )
                    db.commit()
            engine = process_landmark_frame(
                db,
                sess,
                int(t_ms),
                pl if isinstance(pl, list) else [],
                hands if isinstance(hands, list) else [],
            )
            db.refresh(sess)
            await websocket.send_json(
                {"type": "ack", "timestamp_ms": t_ms, "engine": engine}
            )
    except WebSocketDisconnect:
        pass
    finally:
        db.close()
