type HostIdentity = { id: string; email?: string; is_anonymous?: boolean };

/** Only call with the user verified by Supabase getUser, never submitted metadata. */
export function isPermanentHost(user: HostIdentity | null | undefined): boolean {
  return Boolean(user?.id && user.email && user.is_anonymous === false);
}
