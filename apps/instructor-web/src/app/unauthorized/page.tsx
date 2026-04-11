import Link from "next/link";

export default function UnauthorizedPage() {
  return (
    <div className="flex min-h-full flex-col items-center justify-center gap-4 px-4">
      <h1 className="text-xl font-semibold text-zinc-900 dark:text-zinc-50">Unauthorized</h1>
      <p className="max-w-md text-center text-zinc-600 dark:text-zinc-400">
        Your account does not have instructor or admin access. Ask an administrator to set{" "}
        <code className="rounded bg-zinc-100 px-1 dark:bg-zinc-800">practiqo_role</code> to{" "}
        <code className="rounded bg-zinc-100 px-1 dark:bg-zinc-800">instructor</code> or{" "}
        <code className="rounded bg-zinc-100 px-1 dark:bg-zinc-800">admin</code> in Supabase user
        metadata.
      </p>
      <Link href="/login" className="text-teal-600 hover:underline dark:text-teal-400">
        Back to login
      </Link>
    </div>
  );
}
