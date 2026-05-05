import Link from "next/link";
import { redirect } from "next/navigation";
import { AdminShell } from "@/components/admin-shell";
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
    <AdminShell
      eyebrow="Template editor"
      title="Edit procedure"
      subtitle={`Procedure ID: ${id}`}
      nav={[
        { href: "/admin/dashboard", label: "Dashboard" },
        { href: "/admin/procedures", label: "Templates", active: true },
        { href: "/admin/audit-events", label: "Audit log" },
      ]}
    >
      <p className="mb-4 text-sm">
        <Link href="/admin/procedures" className="font-semibold text-blue-700 hover:underline dark:text-blue-300">
          ← Back to templates
        </Link>
      </p>
      <ProcedureEditor />
    </AdminShell>
  );
}
