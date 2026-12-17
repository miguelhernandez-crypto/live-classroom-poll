/** Discard slow snapshots after newer requests or newer session revisions. */
export function createSnapshotLoader<T extends { session: { revision: number } }>(
  load: () => Promise<T>, apply: (snapshot: T) => void,
  status: (ready: boolean, error?: string) => void,
) {
  let generation = 0;
  let minimumRevision = -1;
  let active = true;
  return {
    async refresh(observedRevision = -1) {
      const request = ++generation;
      minimumRevision = Math.max(minimumRevision, observedRevision);
      status(false);
      try {
        const snapshot = await load();
        if (!active || request !== generation) return;
        if (snapshot.session.revision < minimumRevision) throw new Error("Catching up with the host. Reconnect to try again.");
        minimumRevision = snapshot.session.revision;
        apply(snapshot);
        status(true);
      } catch (error) {
        if (active && request === generation) status(false, error instanceof Error ? error.message : "Unable to load the session.");
      }
    },
    invalidate() { ++generation; if (active) status(false); },
    dispose() { active = false; ++generation; },
  };
}
