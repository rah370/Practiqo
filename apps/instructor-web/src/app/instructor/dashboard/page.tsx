import Link from "next/link";
import { redirect } from "next/navigation";
import { SignOutButton } from "@/components/sign-out-button";
import { apiFetch } from "@/lib/api";
import { canAccessInstructorWeb, getPractiqoRole } from "@/lib/roles";
import { createClient } from "@/lib/supabase/server";

type Metrics = {
  session_count: number;
  completed_count: number;
  avg_overall_score: number | null;
  score_trend: { session_id: string; ended_at: string; score: number }[];
  common_errors: { message: string; count: number }[];
};

export default async function InstructorDashboardPage() {
  const supabase = await createClient();
  const {
    data: { session },
  } = await supabase.auth.getSession();
  if (!session) redirect("/login");

  const role = getPractiqoRole(session.user);
  if (!canAccessInstructorWeb(role)) redirect("/unauthorized");

  const [studentsRes, metricsRes] = await Promise.all([
    apiFetch("/instructor/students", session.access_token),
    apiFetch("/instructor/metrics", session.access_token),
  ]);

  if (!studentsRes.ok) {
    return (
      <div className="p-8">
        <p className="text-red-600">
          API error {studentsRes.status}. Is the backend running at{" "}
          {process.env.NEXT_PUBLIC_API_URL || "http://127.0.0.1:8000"}? For local dev, set{" "}
          <code className="rounded bg-zinc-100 px-1">DEV_AUTH_BYPASS=true</code> on the API and use
          matching Supabase JWT or bypass.
        </p>
      </div>
    );
  }

  const data = (await studentsRes.json()) as {
    items: { id: string; name: string; email: string }[];
  };
  const metrics: Metrics | null = metricsRes.ok ? ((await metricsRes.json()) as Metrics) : null;

  return (
    <div className="mx-auto max-w-3xl p-8">
      <div className="mb-6 flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-semibold text-zinc-900 dark:text-zinc-50">Instructor overview</h1>
          <p className="text-sm text-zinc-600 dark:text-zinc-400">
            Signed in as {session.user.email} ({role})
          </p>
        </div>
        <SignOutButton />
      </div>

      {metrics ? (
        <section className="mb-8 rounded-lg border border-zinc-200 p-4 dark:border-zinc-700">
          <h2 className="mb-3 text-sm font-semibold uppercase tracking-wide text-zinc-500">Cohort metrics</h2>
          <dl className="grid gap-3 sm:grid-cols-3">
            <div>
              <dt className="text-xs text-zinc-500">Sessions</dt>
              <dd className="text-xl font-semibold text-zinc-900 dark:text-zinc-50">{metrics.session_count}</dd>
            </div>
            <div>
              <dt className="text-xs text-zinc-500">Completed</dt>
              <dd className="text-xl font-semibold text-zinc-900 dark:text-zinc-50">{metrics.completed_count}</dd>
            </div>
            <div>
              <dt className="text-xs text-zinc-500">Avg score</dt>
              <dd className="text-xl font-semibold text-zinc-900 dark:text-zinc-50">
                {metrics.avg_overall_score ?? "—"}
              </dd>
            </div>
          </dl>
          {metrics.common_errors.length > 0 ? (
            <div className="mt-4 border-t border-zinc-200 pt-4 dark:border-zinc-700">
              <p className="mb-2 text-xs font-semibold uppercase tracking-wide text-zinc-500">Common corrections</p>
              <ul className="space-y-1 text-sm text-zinc-700 dark:text-zinc-300">
                {metrics.common_errors.map((e) => (
                  <li key={e.message}>
                    <span className="font-mono text-zinc-500">{e.count}×</span> {e.message}
                  </li>
                ))}
              </ul>
            </div>
          ) : null}
          {metrics.score_trend.length > 0 ? (
            <div className="mt-4 border-t border-zinc-200 pt-4 dark:border-zinc-700">
              <p className="mb-2 text-xs font-semibold uppercase tracking-wide text-zinc-500">Recent scores</p>
              <ul className="max-h-40 space-y-1 overflow-y-auto font-mono text-xs text-zinc-600 dark:text-zinc-400">
                {metrics.score_trend.slice(0, 15).map((t) => (
                  <li key={t.session_id}>
                    {t.ended_at?.slice(0, 10)} — {t.score.toFixed(1)}{" "}
                    <Link
                      href={`/instructor/session/${t.session_id}`}
                      className="text-teal-600 hover:underline dark:text-teal-400"
                    >
                      view
                    </Link>
                  </li>
                ))}
              </ul>
            </div>
          ) : null}
        </section>
      ) : (
        <p className="mb-6 text-sm text-amber-700 dark:text-amber-400">Could not load cohort metrics.</p>
      )}

      <h2 className="mb-2 text-lg font-medium text-zinc-900 dark:text-zinc-50">Students</h2>
      <ul className="divide-y divide-zinc-200 rounded-lg border border-zinc-200 dark:divide-zinc-700 dark:border-zinc-700">
        {data.items.length === 0 ? (
          <li className="p-4 text-zinc-500">No students yet.</li>
        ) : (
          data.items.map((s) => (
            <li key={s.id} className="flex items-center justify-between p-4">
              <div>
                <p className="font-medium text-zinc-900 dark:text-zinc-50">{s.name}</p>
                <p className="text-sm text-zinc-600 dark:text-zinc-400">{s.email}</p>
              </div>
              <Link
                href={`/instructor/student/${s.id}`}
                className="text-sm font-medium text-teal-600 hover:underline dark:text-teal-400"
              >
                Attempts
              </Link>
            </li>
          ))
        )}
      </ul>
    </div>
  );
}
