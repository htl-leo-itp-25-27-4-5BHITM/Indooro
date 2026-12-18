import type { Locator, Page } from "@playwright/test";

/** What one confirmation dialog (`admin-ui/src/ConfirmDialog.tsx`) showed. */
export interface ConfirmInfo {
  title: string;
  body: string;
  confirmLabel: string;
  /** Title and body as one run of text, what the former `window.confirm` showed. */
  message: string;
  danger: boolean;
}

export type ConfirmAnswer = "accept" | "dismiss";

export interface ConfirmLog {
  /** `message` of every dialog this handler answered and that has closed again, in order. */
  messages: string[];
  infos: ConfirmInfo[];
  /** Stop answering; a dialog that opens later goes to the next handler or stays open. */
  stop: () => void;
  /** With `times`: resolves once that many dialogs were answered and closed. Await it before the next click on a same-named control. */
  settled: Promise<void>;
}

interface Handler {
  answer: ConfirmAnswer | ((info: ConfirmInfo) => ConfirmAnswer);
  times: number;
  log: ConfirmLog;
  stopped: boolean;
  release: () => void;
}

const handlers = new WeakMap<Page, Handler[]>();
const pumping = new WeakSet<Page>();
const OPEN = "dialog.confirm-dialog[open]";

function active(page: Page): Handler | undefined {
  return handlers.get(page)?.find((handler) => !handler.stopped && handler.log.infos.length < handler.times);
}

async function read(dialog: Locator): Promise<ConfirmInfo> {
  return dialog.evaluate((node): ConfirmInfo => {
    const title = node.querySelector("h2")?.textContent ?? "";
    const body = node.querySelector("p")?.textContent ?? "";
    const buttons = node.querySelectorAll(".confirm-dialog-actions button");
    const confirm = buttons[buttons.length - 1];
    return { title, body, confirmLabel: confirm?.textContent ?? "", message: [title, body].filter(Boolean).join(" "), danger: confirm?.classList.contains("danger-button") ?? false };
  });
}

/** One loop per page hands each opening dialog to the first handler that still has answers left (like queued `page.once` listeners). */
async function pump(page: Page): Promise<void> {
  if (pumping.has(page)) return;
  pumping.add(page);
  const dialog = page.locator(OPEN);
  try {
    while (!page.isClosed() && active(page)) {
      try { await dialog.waitFor({ state: "visible", timeout: 250 }); } catch { continue; }
      const handler = active(page);
      if (!handler) break;
      try {
        const info = await read(dialog);
        const choice = typeof handler.answer === "function" ? handler.answer(info) : handler.answer;
        await dialog.getByRole("button", { name: choice === "accept" ? info.confirmLabel : "Abbrechen", exact: true }).click();
        await dialog.waitFor({ state: "hidden", timeout: 5_000 });
        // Log only after the dialog closed and focus went back, so a test that polls the log cannot press the next
        // key while the modal still holds focus (raced under parallel CI load).
        handler.log.infos.push(info);
        handler.log.messages.push(info.message);
        if (handler.log.infos.length >= handler.times) handler.release();
      } catch { /* the page navigated or closed while the dialog was answered */ }
    }
  } finally {
    pumping.delete(page);
    if (!page.isClosed() && active(page)) void pump(page);
  }
}

/**
 * Answers the in-page confirmation dialogs the way `page.on("dialog")` answered `window.confirm`;
 * `times: 1` is `page.once`. Handlers answer in registration order. The answering runs in the background,
 * so wait for its effect with a web-first assertion or `expect.poll(() => log.messages.length)`.
 */
export function answerConfirms(page: Page, answer: Handler["answer"], options: { times?: number } = {}): ConfirmLog {
  let release = () => {};
  const settled = new Promise<void>((resolve) => { release = resolve; });
  const log: ConfirmLog = { messages: [], infos: [], stop: () => { handler.stopped = true; }, settled };
  const handler: Handler = { answer, times: options.times ?? Number.POSITIVE_INFINITY, log, stopped: false, release };
  handlers.set(page, [...(handlers.get(page) ?? []), handler]);
  void pump(page);
  return log;
}
