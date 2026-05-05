import Link from "next/link";
import { SignOutButton } from "@/components/sign-out-button";

type NavItem = {
  href: string;
  label: string;
  active?: boolean;
};

type Props = {
  eyebrow?: string;
  title: string;
  subtitle?: string;
  nav?: NavItem[];
  children: React.ReactNode;
};

export function AdminShell({ eyebrow, title, subtitle, nav = [], children }: Props) {
  return (
    <div className="mx-auto w-full max-w-6xl px-4 py-8 md:px-8">
      <header className="mb-8">
        <div className="pq-surface px-5 py-4 md:px-6">
          <div className="mb-5 flex flex-wrap items-start justify-between gap-4">
            <div>
              {eyebrow ? (
                <p className="mb-1 text-[11px] font-bold uppercase tracking-[0.12em] text-blue-700 dark:text-blue-300">
                  {eyebrow}
                </p>
              ) : null}
              <h1 className="text-2xl font-extrabold tracking-tight text-zinc-900 dark:text-zinc-50 md:text-3xl">
                {title}
              </h1>
              {subtitle ? <p className="mt-1 text-sm text-zinc-600 dark:text-zinc-300">{subtitle}</p> : null}
            </div>
            <SignOutButton />
          </div>
          {nav.length > 0 ? (
            <nav className="flex flex-wrap items-center gap-2">
              {nav.map((item) => (
                <Link
                  key={item.href}
                  href={item.href}
                  className={
                    item.active
                      ? "rounded-full bg-blue-600 px-3 py-1.5 text-xs font-bold uppercase tracking-wide text-white"
                      : "rounded-full bg-zinc-100 px-3 py-1.5 text-xs font-semibold text-zinc-600 hover:bg-zinc-200 dark:bg-zinc-800 dark:text-zinc-300 dark:hover:bg-zinc-700"
                  }
                >
                  {item.label}
                </Link>
              ))}
            </nav>
          ) : null}
        </div>
      </header>
      {children}
    </div>
  );
}
