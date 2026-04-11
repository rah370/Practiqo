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
    return <p className="text-red-600">{err}</p>;
  }
  if (!proc) {
    return <p className="text-zinc-500">Loading…</p>;
  }

  return (
    <div className="space-y-8">
      <div>
        <h2 className="text-sm font-semibold uppercase tracking-wide text-zinc-500">Metadata</h2>
        <label className="mt-2 block text-sm">
          Name
          <input
            className="mt-1 w-full rounded border border-zinc-300 bg-white px-2 py-1 dark:border-zinc-600 dark:bg-zinc-900"
            value={name}
            onChange={(e) => setName(e.target.value)}
          />
        </label>
        <label className="mt-2 block text-sm">
          Status
          <select
            className="mt-1 w-full rounded border border-zinc-300 bg-white px-2 py-1 dark:border-zinc-600 dark:bg-zinc-900"
            value={status}
            onChange={(e) => setStatus(e.target.value)}
          >
            <option value="draft">draft</option>
            <option value="active">active</option>
            <option value="archived">archived</option>
          </select>
        </label>
        <label className="mt-2 block text-sm">
          Version
          <input
            type="number"
            min={1}
            className="mt-1 w-full rounded border border-zinc-300 bg-white px-2 py-1 dark:border-zinc-600 dark:bg-zinc-900"
            value={version}
            onChange={(e) => setVersion(Number(e.target.value))}
          />
        </label>
        <button
          type="button"
          className="mt-3 rounded bg-teal-600 px-3 py-1.5 text-sm font-medium text-white hover:bg-teal-700"
          onClick={() => void saveMeta()}
        >
          Save metadata
        </button>
      </div>

      <div>
        <h2 className="text-sm font-semibold uppercase tracking-wide text-zinc-500">Rules by step</h2>
        <p className="mb-2 text-xs text-zinc-500">
          JSON array: <code className="rounded bg-zinc-100 px-1 dark:bg-zinc-800">[ {"{"} &quot;step_order&quot;: 1, &quot;rules&quot;: [...] {"}"} ]</code>.
          Use <code className="rounded bg-zinc-100 px-1 dark:bg-zinc-800">rule_config_json</code> for angles, timing, etc.
        </p>
        <textarea
          className="h-80 w-full rounded border border-zinc-300 bg-zinc-50 p-2 font-mono text-xs dark:border-zinc-600 dark:bg-zinc-950"
          value={rulesJson}
          onChange={(e) => setRulesJson(e.target.value)}
        />
        <button
          type="button"
          className="mt-3 rounded bg-zinc-800 px-3 py-1.5 text-sm font-medium text-white hover:bg-zinc-700 dark:bg-zinc-200 dark:text-zinc-900 dark:hover:bg-white"
          onClick={() => void saveRules()}
        >
          Replace rules
        </button>
      </div>

      <div>
        <h2 className="text-sm font-semibold uppercase tracking-wide text-zinc-500">Read-only: steps &amp; prompts</h2>
        <ul className="mt-2 space-y-3 text-sm">
          {proc.steps.map((s) => (
            <li key={s.id} className="rounded border border-zinc-200 p-2 dark:border-zinc-700">
              <p className="font-medium">
                {s.step_order}. {s.step_name}
              </p>
              <p className="text-zinc-600 dark:text-zinc-400">{s.instruction_text}</p>
              {s.voice_prompt ? <p className="text-xs text-zinc-500">Voice: {s.voice_prompt}</p> : null}
            </li>
          ))}
        </ul>
      </div>

      {msg ? <p className="text-sm text-teal-700 dark:text-teal-400">{msg}</p> : null}
      {err ? <p className="text-sm text-red-600">{err}</p> : null}

      <p>
        <Link href="/admin/procedures" className="text-sm text-teal-600 hover:underline dark:text-teal-400">
          ← All procedures
        </Link>
      </p>
    </div>
  );
}
