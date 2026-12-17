import Link from "next/link";
import { SiteHeader } from "@/components/classroom/brand";

export default function NotFound() {
  return <><SiteHeader /><main id="main-content" className="entry-page"><section className="entry-panel"><p className="eyebrow">PAGE NOT FOUND</p><h1>Let’s get you back to class.</h1><p>This page isn’t available. Start from home to find your space.</p><Link className="button" href="/">Back to home</Link></section></main></>;
}
