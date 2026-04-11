import Link from "next/link";
import { redirect } from "next/navigation";
import { SignOutButton } from "@/components/sign-out-button";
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
    <div className="mx-auto max-w-3xl p-8">
      <div className="mb-6 flex items-center justify-between">
        <div>
          <Link href="/admin/dashboard" className="text-sm text-teal-600 hover:underline dark:text-teal-400">
            ← Dashboard
          </Link>
          <h1 className="mt-2 text-2xl font-semibold text-zinc-900 dark:text-zinc-50">Procedures</h1>
          <p className="text-sm text-zinc-600 dark:text-zinc-400">Edit metadata, prompts, and rule JSON.</p>
        </div>
        <SignOutButton />
      </div>
      {!data ? (
        <p className="text-red-600">Could not load procedures.</p>
      ) : (
        <ul className="divide-y divide-zinc-200 rounded-lg border border-zinc-200 dark:divide-zinc-700 dark:border-zinc-700">
          {data.items.map((p) => (
            <li key={p.id} className="flex items-center justify-between p-4">
              <div>
                <p className="font-medium text-zinc-900 dark:text-zinc-50">{p.name}</p>
                <p className="text-xs text-zinc-500">
                  {p.status} · v{p.version} · {p.difficulty}
                </p>
              </div>
              <Link
                href={`/admin/procedures/${p.id}`}
                className="text-sm font-medium text-teal-600 hover:underline dark:text-teal-400"
              >
                Edit
              </Link>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
