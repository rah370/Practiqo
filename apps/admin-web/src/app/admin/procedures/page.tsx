import Link from "next/link";
import { redirect } from "next/navigation";
import { AdminShell } from "@/components/admin-shell";
import { apiFetch } from "@/lib/api";
import { getPractiqoRole } from "@/lib/roles";
import { createClient } from "@/lib/supabase/server";

export default async function AdminProceduresPage() {
  const supabase = await createClient();
  const {
    data: { session },
  } = await supabase.auth.getSession();
  if (!session) redirect("/login");
  if (getPractiqoRole(session.user) !== "admin") redirect("/unauthorized");

  const res = await apiFetch("/admin/procedures", session.access_token);
  const data = res.ok
    ? ((await res.json()) as {
        items: { id: string; name: string; status: string; version: number; difficulty: string }[];
      })
    : null;

  return (
    <AdminShell
      eyebrow="Procedure Templates"
      title="Clinical procedure templates"
      subtitle="Manage simulation protocols, metadata, and rule definitions."
      nav={[
        { href: "/admin/dashboard", label: "Dashboard" },
        { href: "/admin/procedures", label: "Templates", active: true },
        { href: "/admin/audit-events", label: "Audit log" },
      ]}
    >
      {!data ? (
        <p className="pq-surface p-5 text-sm text-red-600">Could not load procedures.</p>
      ) : (
        <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-3">
          {data.items.map((p) => (
            <article key={p.id} className="pq-surface flex flex-col p-5">
              <div className="mb-4 flex items-start justify-between gap-3">
                <h2 className="text-lg font-bold text-zinc-900 dark:text-zinc-50">{p.name}</h2>
                <span
                  className={
                    p.status === "active"
                      ? "rounded-full bg-emerald-100 px-2 py-1 text-[10px] font-bold uppercase tracking-wide text-emerald-700 dark:bg-emerald-900/40 dark:text-emerald-300"
                      : p.status === "archived"
                        ? "rounded-full bg-zinc-200 px-2 py-1 text-[10px] font-bold uppercase tracking-wide text-zinc-700 dark:bg-zinc-800 dark:text-zinc-300"
                        : "rounded-full bg-amber-100 px-2 py-1 text-[10px] font-bold uppercase tracking-wide text-amber-700 dark:bg-amber-900/40 dark:text-amber-300"
                  }
                >
                  {p.status}
                </span>
              </div>
              <p className="mb-5 text-xs text-zinc-500">
                Version {p.version} · {p.difficulty}
              </p>
              <div className="mt-auto">
                <Link
                  href={`/admin/procedures/${p.id}`}
                  className="inline-flex items-center rounded-xl bg-blue-600 px-3 py-2 text-sm font-semibold text-white hover:bg-blue-500"
                >
                  Edit template
                </Link>
              </div>
            </article>
          ))}
        </div>
      )}
    </AdminShell>
  );
}
