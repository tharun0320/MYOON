import { createContext, useCallback, useContext, useMemo, useRef, useState, type ReactNode } from 'react';
import { clearDraft, emptyDraft, emptySensitive, loadDraft, sampleDraft, sampleSensitive, storeDraft, type Draft, type Sensitive } from './draft';

export type SaveState = 'idle' | 'dirty' | 'saving' | 'saved' | 'unavailable';

interface PreviewValue {
  draft: Draft;
  sensitive: Sensitive;
  saveState: SaveState;
  update: (patch: Partial<Draft>) => void;
  updateSensitive: (patch: Partial<Sensitive>) => void;
  /** Writes the non-sensitive draft to this tab's sessionStorage, after a short visible "Saving" state. */
  save: (patch?: Partial<Draft>) => Promise<void>;
  fillSample: (submitted?: boolean) => void;
  restart: () => void;
}

const Ctx = createContext<PreviewValue | null>(null);

function initialState(): { draft: Draft; sensitive: Sensitive; saveState: SaveState } {
  // `?demo=1` on any step link opens the prototype with the synthetic sample filled in,
  // so each screen can be reviewed or captured directly.
  const hash = window.location.hash;
  if (/[?&]demo=1/.test(hash)) {
    const submitted = /step\/7/.test(hash);
    return { draft: { ...sampleDraft(), submitted, furthest: submitted ? 7 : 6 }, sensitive: sampleSensitive(), saveState: 'idle' };
  }
  const stored = loadDraft();
  return stored ? { draft: stored, sensitive: emptySensitive(), saveState: 'saved' } : { draft: emptyDraft(), sensitive: emptySensitive(), saveState: 'idle' };
}

export function PreviewProvider({ children }: { children: ReactNode }) {
  const [init] = useState(initialState);
  const [draft, setDraft] = useState<Draft>(init.draft);
  const [sensitive, setSensitive] = useState<Sensitive>(init.sensitive);
  const [saveState, setSaveState] = useState<SaveState>(init.saveState);
  const latest = useRef(draft);
  latest.current = draft;

  const update = useCallback((patch: Partial<Draft>) => {
    setDraft((d) => ({ ...d, ...patch }));
    setSaveState('dirty');
  }, []);
  const updateSensitive = useCallback((patch: Partial<Sensitive>) => setSensitive((s) => ({ ...s, ...patch })), []);

  const save = useCallback(
    (patch?: Partial<Draft>) =>
      new Promise<void>((resolve) => {
        setSaveState('saving');
        window.setTimeout(() => {
          const next: Draft = { ...latest.current, ...patch, savedAt: new Date().toISOString() };
          latest.current = next;
          setDraft(next);
          setSaveState(storeDraft(next) ? 'saved' : 'unavailable');
          resolve();
        }, 520);
      }),
    [],
  );

  const fillSample = useCallback((submitted = false) => {
    setDraft({ ...sampleDraft(), submitted, furthest: submitted ? 7 : 6 });
    setSensitive(sampleSensitive());
    setSaveState('dirty');
  }, []);

  const restart = useCallback(() => {
    clearDraft();
    setDraft(emptyDraft());
    setSensitive(emptySensitive());
    setSaveState('idle');
  }, []);

  const value = useMemo(
    () => ({ draft, sensitive, saveState, update, updateSensitive, save, fillSample, restart }),
    [draft, sensitive, saveState, update, updateSensitive, save, fillSample, restart],
  );
  return <Ctx.Provider value={value}>{children}</Ctx.Provider>;
}

export function usePreview(): PreviewValue {
  const v = useContext(Ctx);
  if (!v) throw new Error('usePreview must be used inside PreviewProvider');
  return v;
}
