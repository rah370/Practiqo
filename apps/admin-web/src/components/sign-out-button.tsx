export function SignOutButton() {
  return (
    <form action="/auth/signout" method="post">
      <button
        type="submit"
        className="rounded-lg border border-zinc-300 px-3 py-1.5 text-sm dark:border-zinc-600"
      >
        Sign out
      </button>
    </form>
  );
}
