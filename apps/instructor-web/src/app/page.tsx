import { redirect } from "next/navigation";
import { canAccessInstructorWeb, getPractiqoRole } from "@/lib/roles";
import { createClient } from "@/lib/supabase/server";

export default async function Home() {
  const supabase = await createClient();
  const {
    data: { session },
  } = await supabase.auth.getSession();
  if (!session) redirect("/login");
  const role = getPractiqoRole(session.user);
  if (!canAccessInstructorWeb(role)) redirect("/unauthorized");
  redirect("/instructor/dashboard");
}
