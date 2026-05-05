import { redirect } from "next/navigation";
import Link from "next/link";
import { AdminShell } from "@/components/admin-shell";
import { apiFetch } from "@/lib/api";
import { getPractiqoRole } from "@/lib/roles";
import { createClient } from "@/lib/supabase/server";

export default async function AdminDashboardPage() {
  const supabase = await createClient();
  const {
    data: { session },
  } = await supabase.auth.getSession();
  if (!session) redirect("/login");
  if (getPractiqoRole(session.user) !== "admin") redirect("/unauthorized");

  const res = await apiFetch("/admin/analytics", session.access_token);
  const data = res.ok
    ? ((await res.json()) as {
        users_total: number;
        procedures_total: number;
        sessions_total: number;
        sessions_completed?: number;
        overall_score_avg?: number | null;
        rule_violation_events_total?: number;
      })
    : null;

  return (
    <AdminShell
      eyebrow="Admin Console"
      title="Platform analytics"
      subtitle="Live adoption and quality metrics across institutions."
      nav={[
        { href: "/admin/dashboard", label: "Dashboard", active: true },
        { href: "/admin/procedures", label: "Templates" },
        { href: "/admin/audit-events", label: "Audit log" },
      ]}
    >
      {!data ? (
        <p className="pq-surface p-5 text-sm text-red-600">Could not load analytics (check API and auth).</p>
      ) : (
        <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-3">
          <MetricCard label="Users" value={data.users_total} accent="text-blue-700 dark:text-blue-300" />
          <MetricCard label="Procedures" value={data.procedures_total} accent="text-teal-700 dark:text-teal-300" />
          <MetricCard label="Sessions" value={data.sessions_total} accent="text-indigo-700 dark:text-indigo-300" />
          {data.sessions_completed != null ? (
            <MetricCard label="Completed sessions" value={data.sessions_completed} accent="text-emerald-700 dark:text-emerald-300" />
          ) : null}
          {data.overall_score_avg != null ? (
            <MetricCard label="Avg score" value={data.overall_score_avg} accent="text-violet-700 dark:text-violet-300" />
          ) : null}
          {data.rule_violation_events_total != null ? (
            <MetricCard
              label="Rule violations"
              value={data.rule_violation_events_total}
              accent="text-rose-700 dark:text-rose-300"
            />
          ) : null}
          <div className="pq-surface p-5 md:col-span-2 xl:col-span-3">
            <h2 className="text-sm font-bold uppercase tracking-widest text-zinc-500 dark:text-zinc-400">Quick actions</h2>
            <div className="mt-3 flex flex-wrap gap-3">
              <Link href="/admin/procedures" className="rounded-xl bg-blue-600 px-4 py-2 text-sm font-semibold text-white">
                Open procedure editor
              </Link>
              <Link
                href="/admin/audit-events"
                className="rounded-xl border border-zinc-200 bg-white px-4 py-2 text-sm font-semibold text-zinc-700 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-200"
              >
                Review audit log
              </Link>
            </div>
          </div>
        </div>
      )}
    </AdminShell>
  );
}

function MetricCard({ label, value, accent }: { label: string; value: number; accent: string }) {
  return (
    <article className="pq-surface p-5">
      <p className="text-[11px] font-bold uppercase tracking-[0.12em] text-zinc-500 dark:text-zinc-400">{label}</p>
      <p className={`mt-2 text-3xl font-extrabold tracking-tight ${accent}`}>{value}</p>
    </article>
  );
}
