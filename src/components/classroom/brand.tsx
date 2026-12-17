import Link from "next/link";

/** Shared public navigation; authentication will be added in its own stage. */
export function Brand() {
  return (
    <Link href="/" className="brand" aria-label="Classroom Live home">
      <span className="brand-mark" aria-hidden="true"><i /><i /><i /></span>
      <span>Classroom<span className="brand-light">Live</span></span>
    </Link>
  );
}

export function SiteHeader() {
  return (
    <header className="site-header">
      <Brand />
      <nav aria-label="Main navigation">
        <Link className="nav-how" href="/#how-it-works">How it works</Link>
        <Link className="nav-login" href="/login">Host sign in</Link>
        <Link className="button button-small" href="/join">Join a session</Link>
      </nav>
    </header>
  );
}
