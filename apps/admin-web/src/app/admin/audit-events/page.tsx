import Link from "next/link";
import { redirect } from "next/navigation";
import { SignOutButton } from "@/components/sign-out-button";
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
    <div className="mx-auto max-w-4xl p-8">
      <div className="mb-6 flex items-center justify-between">
        <div>
          <Link href="/admin/dashboard" className="text-sm text-teal-600 hover:underline dark:text-teal-400">
            ← Dashboard
          </Link>
          <h1 className="mt-2 text-2xl font-semibold text-zinc-900 dark:text-zinc-50">Audit log</h1>
          <p className="text-sm text-zinc-600 dark:text-zinc-400">
            Recent admin, instructor, and student actions. Filter examples:{" "}
            <Link href="/admin/audit-events?prefix=student." className="text-teal-600 hover:underline dark:text-teal-400">
              student.
            </Link>
            {" · "}
            <Link href="/admin/audit-events?prefix=admin." className="text-teal-600 hover:underline dark:text-teal-400">
              admin.
            </Link>
          </p>
        </div>
        <SignOutButton />
      </div>
      {!data ? (
        <p className="text-red-600">Could not load audit events.</p>
      ) : data.items.length === 0 ? (
        <p className="text-zinc-600 dark:text-zinc-400">No events yet.</p>
      ) : (
        <div className="overflow-x-auto rounded-lg border border-zinc-200 dark:border-zinc-700">
          <table className="w-full min-w-[640px] text-left text-sm">
            <thead className="border-b border-zinc-200 bg-zinc-50 dark:border-zinc-700 dark:bg-zinc-900/50">
              <tr>
                <th className="px-3 py-2 font-medium text-zinc-700 dark:text-zinc-300">Time</th>
                <th className="px-3 py-2 font-medium text-zinc-700 dark:text-zinc-300">Action</th>
                <th className="px-3 py-2 font-medium text-zinc-700 dark:text-zinc-300">Actor</th>
                <th className="px-3 py-2 font-medium text-zinc-700 dark:text-zinc-300">Target</th>
                <th className="px-3 py-2 font-medium text-zinc-700 dark:text-zinc-300">Meta</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-zinc-200 dark:divide-zinc-700">
              {data.items.map((row) => (
                <tr key={row.id} className="align-top">
                  <td className="whitespace-nowrap px-3 py-2 font-mono text-xs text-zinc-600 dark:text-zinc-400">
                    {row.created_at ? new Date(row.created_at).toLocaleString() : "—"}
                  </td>
                  <td className="px-3 py-2 text-zinc-900 dark:text-zinc-100">{row.action}</td>
                  <td className="px-3 py-2 font-mono text-xs text-zinc-600 dark:text-zinc-400">
                    {row.actor_user_id ?? "—"}
                  </td>
                  <td className="px-3 py-2 text-xs text-zinc-600 dark:text-zinc-400">
                    {row.target_type && row.target_id ? (
                      <span>
                        {row.target_type} <span className="font-mono">{row.target_id}</span>
                      </span>
                    ) : (
                      "—"
                    )}
                  </td>
                  <td className="max-w-[240px] truncate px-3 py-2 font-mono text-xs text-zinc-500 dark:text-zinc-500">
                    {row.meta_json ? JSON.stringify(row.meta_json) : "—"}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
}
