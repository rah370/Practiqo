import Link from "next/link";
import { redirect } from "next/navigation";
import { apiFetch } from "@/lib/api";
import { canAccessInstructorWeb, getPractiqoRole } from "@/lib/roles";
import { createClient } from "@/lib/supabase/server";

type Props = { params: Promise<{ id: string }> };

export default async function StudentAttemptsPage({ params }: Props) {
  const { id } = await params;
  const supabase = await createClient();
  const {
    data: { session },
  } = await supabase.auth.getSession();
  if (!session) redirect("/login");
  const role = getPractiqoRole(session.user);
  if (!canAccessInstructorWeb(role)) redirect("/unauthorized");

  const res = await apiFetch(`/instructor/student/${id}/attempts`, session.access_token);
  const data = (await res.json()) as {
    items: {
      id: string;
      procedure_id: string;
      status: string;
      started_at: string | null;
      overall_score: number | null;
    }[];
  };

  return (
    <div className="mx-auto max-w-3xl p-8">
      <Link
        href="/instructor/dashboard"
        className="text-sm font-medium text-teal-600 hover:underline dark:text-teal-400"
      >
        ← Students
      </Link>
      <h1 className="mt-4 text-2xl font-semibold text-zinc-900 dark:text-zinc-50">Attempts</h1>
      <ul className="mt-4 divide-y divide-zinc-200 rounded-lg border border-zinc-200 dark:divide-zinc-700 dark:border-zinc-700">
        {data.items.length === 0 ? (
          <li className="p-4 text-zinc-500">No attempts.</li>
        ) : (
          data.items.map((a) => (
            <li key={a.id} className="flex flex-wrap items-center justify-between gap-2 p-4 text-sm">
              <div>
                <span className="font-mono text-zinc-500">{a.id.slice(0, 8)}…</span>
                <span className="ml-2 text-zinc-700 dark:text-zinc-300">{a.status}</span>
                {a.overall_score != null ? (
                  <span className="ml-2">Score: {a.overall_score}</span>
                ) : null}
              </div>
              <Link
                href={`/instructor/session/${a.id}`}
                className="font-medium text-teal-600 hover:underline dark:text-teal-400"
              >
                Open session
              </Link>
            </li>
          ))
        )}
      </ul>
    </div>
  );
}
