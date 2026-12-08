/**
 * Tap example-app controls inside Capacitor WebView via Chrome DevTools (debug APK).
 */
import { setTimeout as sleep } from 'node:timers/promises';

const MODE = process.argv[2];
if (MODE !== 'inline' && MODE !== 'legacy') {
  console.error('Usage: issue-95-webview-automation.mjs <inline|legacy>');
  process.exit(2);
}

const DEVTOOLS_HOST = process.env.CDP_HOST ?? '127.0.0.1';
const DEVTOOLS_PORT = process.env.CDP_PORT ?? '9222';

let msgId = 0;
/** @type {WebSocket | null} */
let socket = null;
/** @type {Map<number, { resolve: (v: unknown) => void, reject: (e: Error) => void }>} */
const pending = new Map();

const send = (method, params = {}) =>
  new Promise((resolve, reject) => {
    const id = ++msgId;
    pending.set(id, { resolve, reject });
    socket?.send(JSON.stringify({ id, method, params }));
  });

const evalInPage = async (expression) => {
  const result = await send('Runtime.evaluate', {
    expression,
    awaitPromise: true,
    returnByValue: true,
  });
  const payload = /** @type {{ result?: { value?: unknown, description?: string }, exceptionDetails?: unknown }} */ (result);
  if (payload.exceptionDetails) {
    throw new Error(`CDP evaluate failed: ${JSON.stringify(payload.exceptionDetails)}`);
  }
  return payload.result?.value;
};

const waitForDevtools = async (deadlineMs = 120_000) => {
  const deadline = Date.now() + deadlineMs;
  while (Date.now() < deadline) {
    try {
      const res = await fetch(`http://${DEVTOOLS_HOST}:${DEVTOOLS_PORT}/json/list`);
      if (res.ok) {
        const list = await res.json();
        const page = list.find(
          (t) => t.type === 'page' && typeof t.webSocketDebuggerUrl === 'string' && !t.url.startsWith('chrome-error'),
        );
        if (page) return page;
      }
    } catch {
      // Emulator WebView debugging not ready yet.
    }
    await sleep(1_000);
  }
  throw new Error('Timed out waiting for WebView Chrome DevTools endpoint');
};

const connect = async (webSocketDebuggerUrl) => {
  socket = new WebSocket(webSocketDebuggerUrl);
  await new Promise((resolve, reject) => {
    socket?.addEventListener('open', resolve, { once: true });
    socket?.addEventListener('error', reject, { once: true });
  });
  socket.addEventListener('message', (event) => {
    const data = JSON.parse(String(event.data));
    if (data.id && pending.has(data.id)) {
      const { resolve, reject } = pending.get(data.id);
      pending.delete(data.id);
      if (data.error) {
        reject(new Error(data.error.message ?? JSON.stringify(data.error)));
      } else {
        resolve(data.result);
      }
    }
  });
  await send('Runtime.enable');
  await send('DOM.enable');
};

const waitForInitButton = async () => {
  const deadline = Date.now() + 120_000;
  while (Date.now() < deadline) {
    const ready = await evalInPage(
      "Boolean(document.getElementById('initButton') && document.getElementById('initButton').offsetParent !== null)",
    );
    if (ready === true) return;
    await sleep(500);
  }
  throw new Error('initButton not ready in WebView');
};

const runFlow = async () => {
  await waitForInitButton();
  if (MODE === 'legacy') {
    await evalInPage(`
      (function () {
        const select = document.getElementById('displayMode');
        if (!select) throw new Error('displayMode missing');
        select.value = 'fullscreen';
        select.dispatchEvent(new Event('change', { bubbles: true }));
        return select.value;
      })()
    `);
  }
  await evalInPage(`document.getElementById('initButton').click(); true;`);
  if (MODE === 'inline') {
    const deadline = Date.now() + 120_000;
    while (Date.now() < deadline) {
      const status = await evalInPage(`document.getElementById('statusText')?.textContent ?? ''`);
      const text = String(status ?? '');
      if (text.includes('ready')) return;
      if (text.includes('error') || text.includes('failed')) {
        throw new Error(`inline player status: ${text}`);
      }
      await sleep(1_000);
    }
    throw new Error('inline player status never reached ready');
  }
};

const page = await waitForDevtools();
await connect(page.webSocketDebuggerUrl);
await runFlow();
console.log(`WebView automation finished (${MODE}).`);