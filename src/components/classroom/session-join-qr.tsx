"use client";

import Link from "next/link";
import { QRCodeCanvas } from "qrcode.react";
import { useSyncExternalStore } from "react";

function subscribeToOrigin() {
  return () => {};
}

function getOrigin() {
  return window.location.origin;
}

function getServerOrigin() {
  return "";
}

export function SessionJoinQr({ code }: { code: string }) {
  const origin = useSyncExternalStore(subscribeToOrigin, getOrigin, getServerOrigin);
  const joinPath = `/join?code=${encodeURIComponent(code)}`;

  return <div className="session-join-qr">
    {origin && <QRCodeCanvas value={new URL(joinPath, origin).href} size={224} marginSize={4} title="Scan to join this session" />}
    <Link className="text-link" href={joinPath}>Open student join link</Link>
  </div>;
}
