import { redirect } from "next/navigation";
import { SignOutButton } from "@/components/sign-out-button";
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
      })
    : null;

  return (
    <div className="mx-auto max-w-3xl p-8">
      <div className="mb-6 flex items-center justify-between">
        <h1 className="text-2xl font-semibold text-zinc-900 dark:text-zinc-50">Platform analytics</h1>
        <SignOutButton />
      </div>
      {!data ? (
        <p className="text-red-600">Could not load analytics (check API and auth).</p>
      ) : (
        <dl className="grid gap-4 sm:grid-cols-3">
          <div className="rounded-lg border border-zinc-200 p-4 dark:border-zinc-700">
            <dt className="text-sm text-zinc-500">Users</dt>
            <dd className="text-2xl font-semibold">{data.users_total}</dd>
          </div>
          <div className="rounded-lg border border-zinc-200 p-4 dark:border-zinc-700">
            <dt className="text-sm text-zinc-500">Procedures</dt>
            <dd className="text-2xl font-semibold">{data.procedures_total}</dd>
          </div>
          <div className="rounded-lg border border-zinc-200 p-4 dark:border-zinc-700">
            <dt className="text-sm text-zinc-500">Sessions</dt>
            <dd className="text-2xl font-semibold">{data.sessions_total}</dd>
          </div>
        </dl>
      )}
    </div>
  );
}
