"use client";

import Link from "next/link";
import { useActionState } from "react";
import { login, register } from "@/actions/auth";
import type { AuthState } from "@/lib/validation/auth";

const initialState: AuthState = { message: "" };

export function AuthForm({ mode }: { mode: "login" | "register" }) {
  const signingUp = mode === "register";
  const [state, action, pending] = useActionState(signingUp ? register : login, initialState);

  return (
    <>
      <h1 className="text-3xl font-bold tracking-tight">{signingUp ? "Create your account" : "Welcome back"}</h1>
      <p className="mt-3 text-slate-600">{signingUp ? "Create your classroom host account." : "Use your existing account to enter your classroom."}</p>
      <form action={action} className="mt-8 space-y-5" aria-describedby={state.message ? "auth-message" : undefined}>
        {state.message && <p id="auth-message" role="alert" className="rounded-lg bg-red-50 p-4 text-sm text-red-800">{state.message}</p>}
        {signingUp && (
          <div>
            <label className="form-label" htmlFor="name">Name</label>
            <input className="form-input" id="name" name="name" autoComplete="name" required maxLength={100} defaultValue={state.values?.name} />
          </div>
        )}
        <div>
          <label className="form-label" htmlFor="email">Email</label>
          <input className="form-input" id="email" name="email" type="email" autoComplete="email" required maxLength={320} defaultValue={state.values?.email} />
        </div>
        <div>
          <label className="form-label" htmlFor="password">Password</label>
          <input className="form-input" id="password" name="password" type="password" autoComplete={signingUp ? "new-password" : "current-password"} required minLength={signingUp ? 6 : 1} aria-describedby={signingUp ? "password-help" : undefined} />
          {signingUp && <p id="password-help" className="mt-2 text-sm text-slate-500">At least 6 characters.</p>}
        </div>
        {signingUp && (
          <div>
            <label className="form-label" htmlFor="confirmPassword">Confirm password</label>
            <input className="form-input" id="confirmPassword" name="confirmPassword" type="password" autoComplete="new-password" required minLength={6} />
          </div>
        )}
        <button className="primary-button w-full" type="submit" disabled={pending}>
          {pending ? "Please wait…" : signingUp ? "Create account" : "Log in"}
        </button>
      </form>
      <p className="mt-6 text-center text-sm text-slate-600">
        {signingUp ? "Already have an account? " : "New here? "}
        <Link className="font-semibold text-indigo-700 underline underline-offset-4" href={signingUp ? "/login" : "/register"}>
          {signingUp ? "Log in" : "Create an account"}
        </Link>
      </p>
    </>
  );
}
