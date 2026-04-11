import Link from "next/link";

export default function UnauthorizedPage() {
  return (
    <div className="flex min-h-full flex-col items-center justify-center gap-4 px-4">
      <h1 className="text-xl font-semibold">Unauthorized</h1>
      <p className="max-w-md text-center text-zinc-600 dark:text-zinc-400">
        Admin access only. Set <code className="rounded bg-zinc-100 px-1 dark:bg-zinc-800">practiqo_role</code>{" "}
        to <code className="rounded bg-zinc-100 px-1 dark:bg-zinc-800">admin</code> in Supabase.
      </p>
      <Link href="/login" className="text-violet-600 hover:underline">
        Back to login
      </Link>
    </div>
  );
}
