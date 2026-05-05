import Link from "next/link";
import { redirect } from "next/navigation";
import { AdminShell } from "@/components/admin-shell";
import { apiFetch } from "@/lib/api";
import { getPractiqoRole } from "@/lib/roles";
import { createClient } from "@/lib/supabase/server";

type AuditItem = {
  id: string;
  actor_user_id: string | null;
  action: string;
  target_type: string | null;
  target_id: string | null;
  meta_json: Record<string, unknown> | null;
  created_at: string | null;
};

type PageProps = { searchParams?: Promise<{ prefix?: string }> };

export default async function AdminAuditEventsPage({ searchParams }: PageProps) {
  const supabase = await createClient();
  const {
    data: { session },
  } = await supabase.auth.getSession();
  if (!session) redirect("/login");
  if (getPractiqoRole(session.user) !== "admin") redirect("/unauthorized");

  const sp = (await searchParams) ?? {};
  const filter =
    sp.prefix && sp.prefix.trim().length > 0
      ? `&action_prefix=${encodeURIComponent(sp.prefix.trim())}`
      : "";
  const res = await apiFetch(`/admin/audit-events?limit=100${filter}`, session.access_token);
  const data = res.ok ? ((await res.json()) as { items: AuditItem[] }) : null;

  return (
    <AdminShell
      eyebrow="Compliance"
      title="Audit log"
      subtitle="Trace actions across admin, instructor, and student flows."
      nav={[
        { href: "/admin/dashboard", label: "Dashboard" },
        { href: "/admin/procedures", label: "Templates" },
        { href: "/admin/audit-events", label: "Audit log", active: true },
      ]}
    >
      <div className="mb-4 flex flex-wrap items-center gap-2 text-xs text-zinc-600 dark:text-zinc-300">
        <span>Quick filters:</span>
        <Link href="/admin/audit-events?prefix=student." className="rounded-full bg-zinc-100 px-2 py-1 dark:bg-zinc-800">
          student.
        </Link>
        <Link href="/admin/audit-events?prefix=admin." className="rounded-full bg-zinc-100 px-2 py-1 dark:bg-zinc-800">
          admin.
        </Link>
        <Link href="/admin/audit-events?prefix=instructor." className="rounded-full bg-zinc-100 px-2 py-1 dark:bg-zinc-800">
          instructor.
        </Link>
      </div>
      {!data ? (
        <p className="pq-surface p-5 text-sm text-red-600">Could not load audit events.</p>
      ) : data.items.length === 0 ? (
        <p className="pq-surface p-5 text-sm text-zinc-600 dark:text-zinc-300">No events yet.</p>
      ) : (
        <div className="pq-surface overflow-x-auto">
          <table className="w-full min-w-[760px] text-left text-sm">
            <thead className="border-b border-zinc-200/80 bg-zinc-50/70 dark:border-zinc-700 dark:bg-zinc-900/50">
              <tr>
                <th className="px-4 py-3 font-semibold text-zinc-700 dark:text-zinc-300">Time</th>
                <th className="px-4 py-3 font-semibold text-zinc-700 dark:text-zinc-300">Action</th>
                <th className="px-4 py-3 font-semibold text-zinc-700 dark:text-zinc-300">Actor</th>
                <th className="px-4 py-3 font-semibold text-zinc-700 dark:text-zinc-300">Target</th>
                <th className="px-4 py-3 font-semibold text-zinc-700 dark:text-zinc-300">Meta</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-zinc-200/80 dark:divide-zinc-800">
              {data.items.map((row) => (
                <tr key={row.id} className="align-top">
                  <td className="whitespace-nowrap px-4 py-3 font-mono text-xs text-zinc-600 dark:text-zinc-300">
                    {row.created_at ? new Date(row.created_at).toLocaleString() : "—"}
                  </td>
                  <td className="px-4 py-3">
                    <span className="rounded-md bg-blue-50 px-2 py-1 font-mono text-xs text-blue-700 dark:bg-blue-900/30 dark:text-blue-300">
                      {row.action}
                    </span>
                  </td>
                  <td className="px-4 py-3 font-mono text-xs text-zinc-600 dark:text-zinc-300">{row.actor_user_id ?? "—"}</td>
                  <td className="px-4 py-3 text-xs text-zinc-600 dark:text-zinc-300">
                    {row.target_type && row.target_id ? (
                      <span>
                        {row.target_type} <span className="font-mono">{row.target_id}</span>
                      </span>
                    ) : (
                      "—"
                    )}
                  </td>
                  <td className="max-w-[320px] truncate px-4 py-3 font-mono text-xs text-zinc-500 dark:text-zinc-400">
                    {row.meta_json ? JSON.stringify(row.meta_json) : "—"}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </AdminShell>
  );
}
