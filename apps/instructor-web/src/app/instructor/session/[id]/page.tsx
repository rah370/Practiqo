import Link from "next/link";
import { redirect } from "next/navigation";
import { apiFetch } from "@/lib/api";
import { canAccessInstructorWeb, getPractiqoRole } from "@/lib/roles";
import { createClient } from "@/lib/supabase/server";

type Props = { params: Promise<{ id: string }> };

export default async function InstructorSessionPage({ params }: Props) {
  const { id } = await params;
  const supabase = await createClient();
  const {
    data: { session },
  } = await supabase.auth.getSession();
  if (!session) redirect("/login");
  const role = getPractiqoRole(session.user);
  if (!canAccessInstructorWeb(role)) redirect("/unauthorized");

  const res = await apiFetch(`/instructor/sessions/${id}`, session.access_token);
  if (!res.ok) {
    return (
      <div className="mx-auto max-w-3xl p-8">
        <p className="text-red-600">Could not load session ({res.status}).</p>
        <Link href="/instructor/dashboard" className="mt-4 inline-block text-teal-600 hover:underline">
          ← Back
        </Link>
      </div>
    );
  }

  const data = (await res.json()) as {
    summary?: string;
    competency_level?: string | null;
    student?: { name: string; email: string } | null;
    session: {
      id: string;
      status: string;
      overall_score: number | null;
      procedure_id: string;
      procedure_name?: string;
    };
    steps: { step_name: string; status: string; score: number | null; error_count: number }[];
    mistake_timeline?: { message: string; severity: string; timestamp_ms: number }[];
    instructor_notes?: { note: string; created_at: string | null }[];
  };

  return (
    <div className="mx-auto max-w-3xl p-8">
      <Link href="/instructor/dashboard" className="text-sm font-medium text-teal-600 hover:underline dark:text-teal-400">
        ← Overview
      </Link>
      <h1 className="mt-4 text-2xl font-semibold text-zinc-900 dark:text-zinc-50">
        Session review
        {data.session.procedure_name ? (
          <span className="block text-base font-normal text-zinc-600 dark:text-zinc-400">
            {data.session.procedure_name}
          </span>
        ) : null}
      </h1>
      {data.student ? (
        <p className="mt-1 text-sm text-zinc-600 dark:text-zinc-400">
          {data.student.name} · {data.student.email}
        </p>
      ) : null}
      {data.summary ? <p className="mt-4 text-zinc-800 dark:text-zinc-200">{data.summary}</p> : null}
      <p className="mt-2 text-sm text-zinc-600 dark:text-zinc-400">
        Status {data.session.status}
        {data.session.overall_score != null ? ` · Score ${data.session.overall_score}` : ""}
        {data.competency_level ? ` · ${data.competency_level}` : ""}
      </p>

      <h2 className="mt-8 text-sm font-semibold uppercase tracking-wide text-zinc-500">Steps</h2>
      <ul className="mt-2 divide-y divide-zinc-200 rounded-lg border border-zinc-200 dark:divide-zinc-700 dark:border-zinc-700">
        {data.steps.map((s) => (
          <li key={s.step_name + s.status} className="p-3 text-sm">
            <span className="font-medium text-zinc-900 dark:text-zinc-50">{s.step_name}</span> — {s.status}
            {s.score != null ? ` · ${s.score}` : ""} · errors {s.error_count}
          </li>
        ))}
      </ul>

      {data.mistake_timeline && data.mistake_timeline.length > 0 ? (
        <>
          <h2 className="mt-8 text-sm font-semibold uppercase tracking-wide text-zinc-500">Mistakes</h2>
          <ul className="mt-2 space-y-2 text-sm text-zinc-700 dark:text-zinc-300">
            {data.mistake_timeline.slice(0, 40).map((m, i) => (
              <li key={i}>
                <span className="text-zinc-500">{m.severity}</span> — {m.message}
              </li>
            ))}
          </ul>
        </>
      ) : null}

      {data.instructor_notes && data.instructor_notes.length > 0 ? (
        <>
          <h2 className="mt-8 text-sm font-semibold uppercase tracking-wide text-zinc-500">Your notes</h2>
          <ul className="mt-2 space-y-2 text-sm">
            {data.instructor_notes.map((n) => (
              <li key={n.created_at ?? n.note} className="rounded border border-zinc-200 p-2 dark:border-zinc-700">
                {n.note}
                {n.created_at ? (
                  <span className="mt-1 block text-xs text-zinc-500">{n.created_at}</span>
                ) : null}
              </li>
            ))}
          </ul>
        </>
      ) : null}
    </div>
  );
}
