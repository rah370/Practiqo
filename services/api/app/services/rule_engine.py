"""Config-driven rule evaluation for live landmark streams."""

from __future__ import annotations

from datetime import datetime, timezone
from typing import Any, Optional

from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.models.feedback_event import FeedbackEvent
from app.models.procedure_step import ProcedureStep
from app.models.procedure_rule import ProcedureRule
from app.models.session import Session as PractiqoSession
from app.models.session_step import SessionStep

from .geometry import angle_degrees_at_b, debug_pose_angles, landmark_by_type, point_xy, pose_stats
from .scoring import finalize_session_scores


def _default_state() -> dict[str, Any]:
    return {"version": 1, "timing": {}, "feedback_ts": {}, "safety_suppress_until_ms": 0}


def _load_state(raw: Any) -> dict[str, Any]:
    if isinstance(raw, dict):
        s = _default_state()
        s.update(raw)
        if "timing" not in s or not isinstance(s["timing"], dict):
            s["timing"] = {}
        if "feedback_ts" not in s or not isinstance(s["feedback_ts"], dict):
            s["feedback_ts"] = {}
        if "safety_suppress_until_ms" not in s:
            s["safety_suppress_until_ms"] = 0
        return s
    return _default_state()


def _severity_rank(severity: str) -> int:
    s = (severity or "warning").lower()
    if s == "safety":
        return 3
    if s == "warning":
        return 2
    return 1


def _can_emit_feedback(state: dict[str, Any], key: str, t_ms: int, cooldown_ms: int) -> bool:
    fb = state["feedback_ts"]
    last = fb.get(key, 0)
    if t_ms - last < cooldown_ms:
        return False
    fb[key] = t_ms
    return True


def _rule_satisfied_timing(
    cfg: dict[str, Any],
    rule_id: str,
    pose: list[Any],
    t_ms: int,
    state: dict[str, Any],
) -> bool:
    min_sec = float(cfg.get("min_duration_sec", 0))
    min_pts = int(cfg.get("min_pose_landmarks", 0))
    min_lh = float(cfg.get("min_avg_likelihood", 0.0))
    n, avg_lh = pose_stats(pose)
    condition = True
    if min_pts > 0:
        condition = condition and n >= min_pts
    if min_lh > 0:
        condition = condition and avg_lh >= min_lh
    timing = state["timing"]
    if rule_id not in timing:
        timing[rule_id] = {"since_ms": None}
    slot = timing[rule_id]
    if not condition:
        slot["since_ms"] = None
        return False
    if slot["since_ms"] is None:
        slot["since_ms"] = t_ms
        return False
    elapsed = (t_ms - int(slot["since_ms"])) / 1000.0
    return elapsed >= min_sec


def _rule_satisfied_landmark_visibility(cfg: dict[str, Any], pose: list[Any]) -> bool:
    min_count = int(cfg.get("min_count", 0))
    min_lh = float(cfg.get("min_likelihood", 0.35))
    ok = 0
    for lm in pose:
        if not isinstance(lm, dict):
            continue
        try:
            if float(lm.get("likelihood", 0)) >= min_lh:
                ok += 1
        except (TypeError, ValueError):
            pass
    return ok >= min_count


def _rule_satisfied_angle(cfg: dict[str, Any], pose: list[Any]) -> bool:
    a_name = str(cfg.get("point_a", ""))
    b_name = str(cfg.get("point_b", ""))
    c_name = str(cfg.get("point_c", ""))
    lo = float(cfg.get("min_deg", 0))
    hi = float(cfg.get("max_deg", 180))
    la = landmark_by_type(pose, a_name)
    lb = landmark_by_type(pose, b_name)
    lc = landmark_by_type(pose, c_name)
    if not la or not lb or not lc:
        return False
    pa, pb, pc = point_xy(la), point_xy(lb), point_xy(lc)
    if pa is None or pb is None or pc is None:
        return False
    ang = angle_degrees_at_b(pa, pb, pc)
    return lo <= ang <= hi


def _evaluate_rule(
    rule: ProcedureRule,
    pose: list[Any],
    t_ms: int,
    state: dict[str, Any],
) -> bool:
    cfg = rule.rule_config_json if isinstance(rule.rule_config_json, dict) else {}
    rid = str(rule.id)
    rt = rule.rule_type
    if rt == "timing":
        return _rule_satisfied_timing(cfg, rid, pose, t_ms, state)
    if rt == "landmark_visibility":
        return _rule_satisfied_landmark_visibility(cfg, pose)
    if rt == "angle":
        return _rule_satisfied_angle(cfg, pose)
    if rt == "sequence":
        return True
    return True


def process_landmark_frame(
    db: Session,
    session: PractiqoSession,
    timestamp_ms: int,
    pose_landmarks: Optional[list[Any]],
    hands_landmarks: Optional[list[Any]],
    *,
    feedback_cooldown_ms: int = 4000,
) -> dict[str, Any]:
    """Advance session step state from one landmark batch. Returns a small debug dict."""
    if session.status != "in_progress":
        return {"skipped": "session_not_active", "hints": [], "angles_debug": {}}

    pose = pose_landmarks if isinstance(pose_landmarks, list) else []

    proc = session.procedure
    if proc is None:
        db.refresh(session, ["procedure"])
        proc = session.procedure
    if proc is None:
        return {"error": "no_procedure", "hints": [], "angles_debug": {}}

    q = (
        select(SessionStep)
        .join(ProcedureStep, SessionStep.step_id == ProcedureStep.id)
        .where(SessionStep.session_id == session.id)
        .order_by(ProcedureStep.step_order)
        .options(selectinload(SessionStep.step).selectinload(ProcedureStep.rules))
    )
    ordered = db.scalars(q).all()
    if not ordered:
        return {"error": "no_session_steps", "hints": [], "angles_debug": {}}

    current: Optional[SessionStep] = None
    for ss in ordered:
        if ss.status in ("pending", "in_progress"):
            current = ss
            break

    hints: list[dict[str, Any]] = []

    if current is None:
        db.refresh(session)
        return {
            "done": True,
            "hints": [],
            "session_status": session.status,
            "overall_score": float(session.overall_score) if session.overall_score is not None else None,
            "competency_level": session.competency_level,
            "angles_debug": debug_pose_angles(pose),
        }

    pstep = current.step
    if pstep is None:
        db.refresh(current, ["step"])
        pstep = current.step

    if current.status == "pending":
        current.status = "in_progress"
        current.started_at = datetime.now(timezone.utc)
        db.add(
            FeedbackEvent(
                session_id=session.id,
                step_id=current.step_id,
                event_type="step_started",
                message=current.step.step_name if current.step else "",
                timestamp_ms=timestamp_ms,
                severity="info",
            )
        )
        hints.append(
            {
                "kind": "step_started",
                "message": (pstep.instruction_text if pstep else "") or "",
                "voice": (pstep.voice_prompt or pstep.step_name) if pstep else "",
                "severity": "info",
            }
        )

    rules = sorted(pstep.rules, key=lambda r: str(r.id)) if pstep else []

    state = _load_state(session.rule_engine_state)
    safety_until = int(state.get("safety_suppress_until_ms") or 0)

    failed: list[tuple[ProcedureRule, str, str, dict[str, Any]]] = []
    all_ok = True
    for rule in rules:
        if not _evaluate_rule(rule, pose, timestamp_ms, state):
            all_ok = False
            cfg = rule.rule_config_json if isinstance(rule.rule_config_json, dict) else {}
            sev = rule.severity or "warning"
            msg = rule.error_message or f"Adjust for rule {rule.rule_type}"
            failed.append((rule, msg, sev, cfg))

    failed.sort(key=lambda x: _severity_rank(x[2]), reverse=True)

    chosen: Optional[tuple[ProcedureRule, str, str, dict[str, Any]]] = None
    for rule, msg, sev, cfg in failed:
        if safety_until > timestamp_ms and _severity_rank(sev) < 3:
            continue
        key = f"{rule.id}:{rule.rule_type}"
        if _can_emit_feedback(state, key, timestamp_ms, feedback_cooldown_ms):
            chosen = (rule, msg, sev, cfg)
            break

    if chosen:
        rule, msg, sev, cfg = chosen
        voice = str(cfg.get("voice_message") or msg)
        db.add(
            FeedbackEvent(
                session_id=session.id,
                step_id=current.step_id,
                event_type="rule_violation",
                message=msg,
                timestamp_ms=timestamp_ms,
                severity=sev,
            )
        )
        current.error_count = int(current.error_count or 0) + 1
        hints.append(
            {
                "kind": "correction",
                "message": msg,
                "voice": voice,
                "severity": sev,
            }
        )
        if _severity_rank(sev) >= 3:
            state["safety_suppress_until_ms"] = timestamp_ms + 4500

    session.rule_engine_state = state

    if all_ok and rules:
        current.status = "completed"
        current.ended_at = datetime.now(timezone.utc)
        w = float(pstep.score_weight) if pstep else 1.0
        current.score = min(100.0, w)
        db.add(
            FeedbackEvent(
                session_id=session.id,
                step_id=current.step_id,
                event_type="step_completed",
                message=pstep.step_name if pstep else "",
                timestamp_ms=timestamp_ms,
                severity="info",
            )
        )
        hints.append(
            {
                "kind": "step_completed",
                "message": f"Step done: {pstep.step_name}" if pstep else "Step done",
                "voice": "Proceed to the next step",
                "severity": "info",
            }
        )
        for ss in ordered:
            if ss.status == "pending":
                break
        else:
            session.status = "completed"
            session.ended_at = datetime.now(timezone.utc)

    db.flush()
    if session.status == "completed" and session.overall_score is None:
        score, label = finalize_session_scores(db, session.id)
        session.overall_score = score
        session.competency_level = label

    db.commit()
    angles_debug = debug_pose_angles(pose)
    return {
        "current_step_id": str(current.step_id),
        "current_step_name": pstep.step_name if pstep else None,
        "instruction_text": pstep.instruction_text if pstep else None,
        "all_rules_ok": all_ok,
        "session_status": session.status,
        "overall_score": float(session.overall_score) if session.overall_score is not None else None,
        "competency_level": session.competency_level,
        "hints": hints,
        "angles_debug": angles_debug,
    }


def attach_procedure_if_needed(db: Session, session: PractiqoSession) -> None:
    if session.procedure is None:
        db.refresh(session, ["procedure"])
