import Link from "next/link";
import { redirect } from "next/navigation";
import { SignOutButton } from "@/components/sign-out-button";
import { apiFetch } from "@/lib/api";
import { canAccessInstructorWeb, getPractiqoRole } from "@/lib/roles";
import { createClient } from "@/lib/supabase/server";

export default async function InstructorDashboardPage() {
  const supabase = await createClient();
  const {
    data: { session },
  } = await supabase.auth.getSession();
  if (!session) redirect("/login");

  const role = getPractiqoRole(session.user);
  if (!canAccessInstructorWeb(role)) redirect("/unauthorized");

  const res = await apiFetch("/instructor/students", session.access_token);
  if (!res.ok) {
    return (
      <div className="p-8">
        <p className="text-red-600">
          API error {res.status}. Is the backend running at{" "}
          {process.env.NEXT_PUBLIC_API_URL || "http://127.0.0.1:8000"}? For local dev, set{" "}
          <code className="rounded bg-zinc-100 px-1">DEV_AUTH_BYPASS=true</code> on the API and use
          matching Supabase JWT or bypass.
        </p>
      </div>
    );
  }
  const data = (await res.json()) as {
    items: { id: string; name: string; email: string }[];
  };

  return (
    <div className="mx-auto max-w-3xl p-8">
      <div className="mb-6 flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-semibold text-zinc-900 dark:text-zinc-50">Students</h1>
          <p className="text-sm text-zinc-600 dark:text-zinc-400">
            Signed in as {session.user.email} ({role})
          </p>
        </div>
        <SignOutButton />
      </div>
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
