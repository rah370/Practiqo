export type PractiqoRole = "student" | "instructor" | "admin";

export function getPractiqoRole(user: {
  user_metadata?: Record<string, unknown>;
} | null): PractiqoRole {
  const r = user?.user_metadata?.practiqo_role;
  if (r === "instructor" || r === "admin" || r === "student") return r;
  return "student";
}

export function canAccessInstructorWeb(role: PractiqoRole): boolean {
  return role === "instructor" || role === "admin";
}
