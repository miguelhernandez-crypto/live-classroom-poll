"use client";

import { useActionState } from "react";
import { logout } from "@/actions/auth";

export function LogoutButton() {
  const [state, action, pending] = useActionState(logout, { message: "" });
  return (
    <form action={action}>
      <button type="submit" disabled={pending} className="rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold hover:bg-slate-100 focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-indigo-600 disabled:opacity-50">
        {pending ? "Logging out…" : "Log out"}
      </button>
      {state.message && <p role="alert" className="mt-2 text-sm text-red-700">{state.message}</p>}
    </form>
  );
}
