/** Domain types aligned with the Practiqo data model (MVP). */

export type UserRole = "student" | "instructor" | "admin";

export interface User {
  id: string;
  name: string;
  email: string;
  role: UserRole;
  institution_id: string | null;
  created_at: string;
}

export interface Institution {
  id: string;
  name: string;
  type: string;
}

export interface ProcedureSummary {
  id: string;
  name: string;
  description: string;
  difficulty: string;
  status: string;
  version: number;
  created_at?: string;
}

export type SessionStatus =
  | "idle"
  | "ready"
  | "in_progress"
  | "completed"
  | "aborted";

export interface Session {
  id: string;
  user_id: string | null;
  procedure_id: string;
  status: SessionStatus;
  started_at: string;
  ended_at: string | null;
  video_url?: string | null;
  overall_score?: number | null;
}

export type FeedbackSeverity = "info" | "warning" | "safety";

export interface FeedbackEvent {
  id: string;
  session_id: string;
  step_id: string | null;
  event_type: string;
  message: string;
  timestamp_ms: number;
  severity: FeedbackSeverity;
}
