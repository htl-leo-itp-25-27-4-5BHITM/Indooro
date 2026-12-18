import { useEffect, useId, useRef, useSyncExternalStore } from "react";

/**
 * One accessible confirmation for every destructive or hard-to-undo action.
 * Call sites stay short: `if (!await confirmDialog({ title, body, confirmLabel, danger: true })) return;`
 * `<ConfirmHost />` renders the dialog once in the shell (`main.tsx`); it is a native modal `<dialog>`,
 * so focus moves in, Tab stays inside, Escape cancels, and focus returns to the trigger.
 */
export interface ConfirmOptions {
  /** The question, for example "Beacon B-12 freigeben?". */
  title: string;
  /** Consequences, one short paragraph; line breaks are kept. */
  body?: string;
  /** Names the action ("Löschen", "Archivieren"), never a bare "OK". */
  confirmLabel: string;
  cancelLabel?: string;
  /** Destructive or irreversible: danger style and the cancel button gets the first focus. */
  danger?: boolean;
}

interface Pending { id: number; options: ConfirmOptions; resolve: (confirmed: boolean) => void }

let nextId = 1;
let hosts = 0;
let current: Pending | null = null;
const waiting: Pending[] = [];
const listeners = new Set<() => void>();

function emit() { listeners.forEach((listener) => listener()); }
function subscribe(listener: () => void) { listeners.add(listener); return () => { listeners.delete(listener); }; }
function snapshot() { return current; }

function advance() {
  current = waiting.shift() ?? null;
  emit();
}

/** Resolves true on the confirm button, false on "Abbrechen" or Escape. Calls queue up; without a mounted host nothing is confirmed. */
export function confirmDialog(options: ConfirmOptions): Promise<boolean> {
  if (hosts === 0) return Promise.resolve(false);
  return new Promise<boolean>((resolve) => {
    const pending: Pending = { id: nextId++, options, resolve };
    if (current) { waiting.push(pending); return; }
    current = pending;
    emit();
  });
}

/** Shorthand for a one-sentence message (see `splitConfirmText`): runs `action` only after the operator confirmed; destructive unless `danger` is false. */
export async function confirmThen(message: string, confirmLabel: string, action: () => unknown, danger = true): Promise<void> {
  if (await confirmDialog({ ...splitConfirmText(message), confirmLabel, danger })) await action();
}

function settle(pending: Pending, confirmed: boolean) {
  if (current !== pending) return;
  pending.resolve(confirmed);
  advance();
}

/** Splits a message into question and consequences: the first sentence ending in "?" on the first line, else the whole first line, is the title. */
export function splitConfirmText(text: string): Pick<ConfirmOptions, "title" | "body"> {
  const lines = text.split("\n");
  let title = lines[0];
  let rest = lines.slice(1).join("\n");
  const question = /^(.+?\?) (\S.*)$/.exec(title);
  if (question) { title = question[1]; rest = `${question[2]}${rest ? `\n${rest}` : ""}`; }
  const body = rest.trim();
  return body ? { title, body } : { title };
}

/** Where focus goes back to: the trigger, or the button that opened the row menu the trigger sat in. */
export function focusTarget(previous: Element | null, doc: Document = document): HTMLElement | null {
  if (!(previous instanceof HTMLElement)) return null;
  if (previous.isConnected && !previous.closest("[popover]:not(:popover-open)")) return previous;
  const popover = previous.closest("[popover]");
  const invoker = popover?.id ? doc.querySelector<HTMLElement>(`[popovertarget="${CSS.escape(popover.id)}"]`) : null;
  return invoker ?? (previous.isConnected ? previous : null);
}

export function ConfirmDialogView({ options, onResult }: { options: ConfirmOptions; onResult: (confirmed: boolean) => void }) {
  const id = useId();
  const dialog = useRef<HTMLDialogElement>(null);
  const cancel = useRef<HTMLButtonElement>(null);
  const confirm = useRef<HTMLButtonElement>(null);
  const danger = options.danger === true;

  useEffect(() => {
    const node = dialog.current;
    if (!node) return;
    const previous = document.activeElement;
    if (!node.open) node.showModal();
    (danger ? cancel : confirm).current?.focus();
    return () => {
      if (node.open) node.close();
      focusTarget(previous)?.focus();
    };
  }, [danger]);

  return <dialog ref={dialog} className="confirm-dialog" aria-modal="true" aria-labelledby={`${id}-title`} aria-describedby={options.body ? `${id}-body` : undefined}
    onCancel={(event) => { event.preventDefault(); onResult(false); }}>
    <h2 id={`${id}-title`}>{options.title}</h2>
    {options.body && <p id={`${id}-body`}>{options.body}</p>}
    <div className="confirm-dialog-actions">
      <button ref={cancel} type="button" className="button" onClick={() => onResult(false)}>{options.cancelLabel ?? "Abbrechen"}</button>
      <button ref={confirm} type="button" className={`button ${danger ? "danger-button" : "primary"}`} onClick={() => onResult(true)}>{options.confirmLabel}</button>
    </div>
  </dialog>;
}

export function ConfirmHost() {
  const pending = useSyncExternalStore(subscribe, snapshot);
  useEffect(() => {
    hosts += 1;
    return () => {
      hosts -= 1;
      if (hosts > 0) return;
      // The shell went away: nothing may be confirmed on its behalf.
      const open = [current, ...waiting].filter((entry): entry is Pending => entry !== null);
      current = null; waiting.length = 0;
      open.forEach((entry) => entry.resolve(false));
    };
  }, []);
  return pending ? <ConfirmDialogView key={pending.id} options={pending.options} onResult={(confirmed) => settle(pending, confirmed)} /> : null;
}
