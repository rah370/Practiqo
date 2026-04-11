import Link from "next/link";
import { redirect } from "next/navigation";
import { SignOutButton } from "@/components/sign-out-button";
import { getPractiqoRole } from "@/lib/roles";
import { createClient } from "@/lib/supabase/server";
import { ProcedureEditor } from "./procedure-editor";

type Props = { params: Promise<{ id: string }> };

export default async function AdminProcedureEditPage({ params }: Props) {
  const { id } = await params;
  const supabase = await createClient();
  const {
    data: { session },
  } = await supabase.auth.getSession();
  if (!session) redirect("/login");
  if (getPractiqoRole(session.user) !== "admin") redirect("/unauthorized");

  return (
    <div className="mx-auto max-w-3xl p-8">
      <div className="mb-6 flex items-center justify-between">
        <div>
          <Link href="/admin/procedures" className="text-sm text-teal-600 hover:underline dark:text-teal-400">
            ← Procedures
          </Link>
          <h1 className="mt-2 text-2xl font-semibold text-zinc-900 dark:text-zinc-50">Edit procedure</h1>
          <p className="font-mono text-xs text-zinc-500">{id}</p>
        </div>
        <SignOutButton />
      </div>
      <ProcedureEditor />
    </div>
  );
}
