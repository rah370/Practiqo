"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import { useParams } from "next/navigation";
import { createClient } from "@/lib/supabase/client";

const apiBase = () => process.env.NEXT_PUBLIC_API_URL || "http://127.0.0.1:8000";

type ProcedureFull = {
  id: string;
  name: string;
  description: string;
  difficulty: string;
  status: string;
  version: number;
  steps: {
    id: string;
    step_order: number;
    step_name: string;
    instruction_text: string;
    voice_prompt: string | null;
    timeout_seconds: number | null;
    score_weight: number;
    rules: {
      id: string;
      rule_type: string;
      rule_config_json: Record<string, unknown>;
      error_message: string | null;
      severity: string;
    }[];
  }[];
};

export function ProcedureEditor() {
  const params = useParams<{ id: string }>();
  const id = params.id;
  const [proc, setProc] = useState<ProcedureFull | null>(null);
  const [name, setName] = useState("");
  const [status, setStatus] = useState("draft");
  const [version, setVersion] = useState(1);
  const [rulesJson, setRulesJson] = useState("[]");
  const [msg, setMsg] = useState<string | null>(null);
  const [err, setErr] = useState<string | null>(null);

  useEffect(() => {
    let cancelled = false;
    (async () => {
      const supabase = createClient();
      const {
        data: { session },
      } = await supabase.auth.getSession();
      if (!session) {
        setErr("Not signed in");
        return;
      }
      const res = await fetch(`${apiBase()}/admin/procedures/${id}`, {
        headers: { Authorization: `Bearer ${session.access_token}` },
      });
      if (!res.ok) {
        setErr(`Load failed (${res.status})`);
        return;
      }
      const data = (await res.json()) as ProcedureFull;
      if (cancelled) return;
      setProc(data);
      setName(data.name);
      setStatus(data.status);
      setVersion(data.version);
      const stepsPayload = data.steps.map((s) => ({
        step_order: s.step_order,
        rules: s.rules.map((r) => ({
          rule_type: r.rule_type,
          rule_config_json: r.rule_config_json,
          error_message: r.error_message,
          severity: r.severity,
        })),
      }));
      setRulesJson(JSON.stringify(stepsPayload, null, 2));
    })();
    return () => {
      cancelled = true;
    };
  }, [id]);

  async function saveMeta() {
    setMsg(null);
    setErr(null);
    const supabase = createClient();
    const {
      data: { session },
    } = await supabase.auth.getSession();
    if (!session) return;
    const res = await fetch(`${apiBase()}/procedures/${id}`, {
      method: "PUT",
      headers: {
        Authorization: `Bearer ${session.access_token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ name, status, version }),
    });
    if (!res.ok) {
      setErr(await res.text());
      return;
    }
    setMsg("Metadata saved.");
  }

  async function saveRules() {
    setMsg(null);
    setErr(null);
    let steps: { step_order: number; rules: Record<string, unknown>[] }[];
    try {
      steps = JSON.parse(rulesJson) as typeof steps;
    } catch {
      setErr("Rules JSON is invalid.");
      return;
    }
    const supabase = createClient();
    const {
      data: { session },
    } = await supabase.auth.getSession();
    if (!session) return;
    const res = await fetch(`${apiBase()}/admin/procedure/${id}/rules`, {
      method: "PUT",
      headers: {
        Authorization: `Bearer ${session.access_token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ steps }),
    });
    if (!res.ok) {
      setErr(await res.text());
      return;
    }
    setMsg("Rules replaced for listed step orders.");
  }

  if (err && !proc) {
    return <p className="pq-surface p-4 text-sm text-red-600">{err}</p>;
  }
  if (!proc) {
    return <p className="pq-surface p-4 text-sm text-zinc-500">Loading…</p>;
  }

  return (
    <div className="space-y-6">
      <section className="pq-surface p-5">
        <h2 className="text-sm font-bold uppercase tracking-[0.12em] text-zinc-500 dark:text-zinc-400">Metadata</h2>
        <div className="mt-4 grid gap-4 md:grid-cols-3">
          <label className="text-sm font-medium text-zinc-700 dark:text-zinc-200 md:col-span-2">
            Name
            <input
              className="mt-1 w-full rounded-xl border border-zinc-300 bg-white px-3 py-2 dark:border-zinc-700 dark:bg-zinc-950"
              value={name}
              onChange={(e) => setName(e.target.value)}
            />
          </label>
          <label className="text-sm font-medium text-zinc-700 dark:text-zinc-200">
            Version
            <input
              type="number"
              min={1}
              className="mt-1 w-full rounded-xl border border-zinc-300 bg-white px-3 py-2 dark:border-zinc-700 dark:bg-zinc-950"
              value={version}
              onChange={(e) => setVersion(Number(e.target.value))}
            />
          </label>
          <label className="text-sm font-medium text-zinc-700 dark:text-zinc-200 md:col-span-3">
            Status
            <select
              className="mt-1 w-full rounded-xl border border-zinc-300 bg-white px-3 py-2 dark:border-zinc-700 dark:bg-zinc-950"
              value={status}
              onChange={(e) => setStatus(e.target.value)}
            >
              <option value="draft">draft</option>
              <option value="active">active</option>
              <option value="archived">archived</option>
            </select>
          </label>
        </div>
        <button
          type="button"
          className="mt-4 rounded-xl bg-blue-600 px-4 py-2 text-sm font-semibold text-white hover:bg-blue-500"
          onClick={() => void saveMeta()}
        >
          Save metadata
        </button>
      </section>

      <section className="pq-surface p-5">
        <h2 className="text-sm font-bold uppercase tracking-[0.12em] text-zinc-500 dark:text-zinc-400">Rules by step</h2>
        <p className="mt-2 mb-3 text-xs text-zinc-500 dark:text-zinc-300">
          JSON array format:
          {" "}
          <code className="rounded bg-zinc-100 px-1 py-0.5 dark:bg-zinc-800">
            [ {"{"} &quot;step_order&quot;: 1, &quot;rules&quot;: [...] {"}"} ]
          </code>
        </p>
        <textarea
          className="h-96 w-full rounded-xl border border-zinc-300 bg-zinc-50 p-3 font-mono text-xs dark:border-zinc-700 dark:bg-zinc-950"
          value={rulesJson}
          onChange={(e) => setRulesJson(e.target.value)}
        />
        <button
          type="button"
          className="mt-4 rounded-xl bg-zinc-800 px-4 py-2 text-sm font-semibold text-white hover:bg-zinc-700 dark:bg-zinc-200 dark:text-zinc-900"
          onClick={() => void saveRules()}
        >
          Replace rules
        </button>
      </section>

      <section className="pq-surface p-5">
        <h2 className="text-sm font-bold uppercase tracking-[0.12em] text-zinc-500 dark:text-zinc-400">
          Read-only steps and prompts
        </h2>
        <ul className="mt-3 space-y-2 text-sm">
          {proc.steps.map((s) => (
            <li key={s.id} className="rounded-xl border border-zinc-200 bg-zinc-50/70 p-3 dark:border-zinc-800 dark:bg-zinc-900/60">
              <p className="font-semibold text-zinc-900 dark:text-zinc-100">
                {s.step_order}. {s.step_name}
              </p>
              <p className="text-zinc-600 dark:text-zinc-300">{s.instruction_text}</p>
              {s.voice_prompt ? <p className="text-xs text-zinc-500">Voice: {s.voice_prompt}</p> : null}
            </li>
          ))}
        </ul>
      </section>

      {msg ? <p className="rounded-xl bg-emerald-50 p-3 text-sm text-emerald-700 dark:bg-emerald-900/30 dark:text-emerald-300">{msg}</p> : null}
      {err ? <p className="rounded-xl bg-red-50 p-3 text-sm text-red-700 dark:bg-red-900/30 dark:text-red-300">{err}</p> : null}

      <p>
        <Link href="/admin/procedures" className="text-sm font-semibold text-blue-700 hover:underline dark:text-blue-300">
          ← All procedures
        </Link>
      </p>
    </div>
  );
}
