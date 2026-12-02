import { execFile } from "node:child_process";
import { randomBytes } from "node:crypto";
import { readFile } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";

const storePath = fileURLToPath(new URL("./store.ps1", import.meta.url));
const panelPath = new URL("./panel.js", import.meta.url);
const powershellPath = path.join(process.env.SystemRoot || "C:\\Windows", "System32", "WindowsPowerShell", "v1.0", "powershell.exe");
const maxMessageBytes = 14_000_000;
const storeTimeoutMs = 40_000;
const actions = new Set(["list", "details", "apply", "save"]);
const busyStateRoots = new Set();

function runStore(stateRoot, input) {
  return new Promise((resolve, reject) => {
    const child = execFile(powershellPath, [
      "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "RemoteSigned",
      "-File", storePath, "-StateRoot", stateRoot,
    ], {
      shell: false,
      windowsHide: true,
      encoding: "utf8",
      maxBuffer: maxMessageBytes,
      timeout: storeTimeoutMs,
    }, (error, stdout) => {
      if (error) {
        reject(new Error(error.killed ? "The wallpaper operation was stopped." : "The wallpaper store could not complete the request."));
        return;
      }
      try {
        const response = JSON.parse(stdout);
        if (response?.ok === true && Object.hasOwn(response, "value")) {
          resolve({ ok: true, value: response.value });
        } else if (response?.ok === false && typeof response.error === "string") {
          resolve({ ok: false, error: response.error.slice(0, 500) });
        } else {
          throw new Error("Invalid wallpaper store response");
        }
      } catch {
        reject(new Error("The wallpaper store returned an invalid response."));
      }
    });
    // A failed or timed-out child can close the pipe before all input is sent.
    child.stdin.on("error", () => {});
    child.stdin.end(input + "\n", "utf8");
  });
}

// This function runs in Chromium's isolated world and shares only the DOM with the app.
function installPanel(options, token, mount) {
  const initialRoute = new URLSearchParams(location.search).get("initialRoute") || "";
  if (window !== window.top || location.protocol !== "app:" || location.host !== options.host ||
      location.pathname.endsWith("/avatar-overlay-composition-surface.html") ||
      initialRoute === "/avatar-overlay" || initialRoute.startsWith("/avatar-overlay/")) return;

  const { bindingName, slot, maxBytes, timeoutMs } = options;
  if (globalThis[slot]) return;
  const send = globalThis[bindingName];
  if (typeof send !== "function") throw new Error("Wallpaper Studio binding is unavailable.");

  const pending = new Map();
  let sequence = 0;
  let disposed = false;
  let cleanupPanel;

  function complete(id, response) {
    const request = pending.get(id);
    if (!request) return;
    pending.delete(id);
    clearTimeout(request.timer);
    if (response.ok) request.resolve(response.value);
    else request.reject(new Error(response.error));
  }

  const bridge = {
    reply: complete,
    dispose() {
      disposed = true;
      delete globalThis[slot];
      for (const id of pending.keys()) complete(id, { error: "Wallpaper Studio was closed." });
      cleanupPanel?.();
    },
  };
  globalThis[slot] = bridge;

  function request(action, args = {}) {
    return new Promise((resolve, reject) => {
      if (disposed) throw new Error("Wallpaper Studio was closed.");
      const id = ++sequence;
      const payload = JSON.stringify({ token, id, action, args });
      if (new TextEncoder().encode(payload).length > maxBytes) {
        throw new Error("The wallpaper request is too large.");
      }
      const timer = setTimeout(() => complete(id, { error: "The wallpaper operation timed out." }), timeoutMs);
      pending.set(id, { resolve, reject, timer });
      try {
        send(payload);
      } catch {
        complete(id, { error: "Wallpaper Studio could not reach the wallpaper store." });
      }
    });
  }

  try {
    cleanupPanel = mount(request);
  } catch (error) {
    bridge.dispose();
    throw error;
  }
}

export async function attachWallpaperStudio(session, stateRoot) {
  if (!path.isAbsolute(stateRoot)) throw new Error("Wallpaper Studio requires an absolute state path.");
  const absoluteStateRoot = path.resolve(stateRoot);
  const stateKey = absoluteStateRoot.toLowerCase();
  const panel = (await readFile(panelPath, "utf8")).trim().replace(/;$/, "");
  const { frameTree: { frame } } = await session.send("Page.getFrameTree");
  const origin = new URL(frame.url);
  if (origin.protocol !== "app:" || !origin.host) throw new Error("Wallpaper Studio requires a Codex app window.");

  const nonce = randomBytes(16).toString("hex");
  const token = randomBytes(24).toString("hex");
  const worldName = `dream-skin-wallpaper-${nonce}`;
  const bindingName = `__dreamSkinWallpaperRequest_${nonce}`;
  const slot = `__dreamSkinWallpaperStudio_${nonce}`;
  const slotReference = `globalThis[${JSON.stringify(slot)}]`;
  const options = { host: origin.host, bindingName, slot, maxBytes: maxMessageBytes, timeoutMs: 50_000 };
  const source = `(() => {
    const bridgeToken = ${JSON.stringify(token)};
    (${installPanel.toString()})(${JSON.stringify(options)}, bridgeToken, (${panel}));
  })()`;

  let active = true;
  let trackingContexts = true;
  let scriptId;
  let bindingAdded = false;
  let mainFrameId = frame.id;
  let detaching;
  const contexts = new Map();

  const evalInWorld = (context, expression) => session.send("Runtime.evaluate", {
    expression,
    ...(context.uniqueId ? { uniqueContextId: context.uniqueId } : { contextId: context.id }),
    returnByValue: true,
  });

  session.on("Page.frameNavigated", ({ frame: current }) => {
    if (active && current?.id && !current.parentId) mainFrameId = current.id;
  });
  session.on("Runtime.executionContextCreated", ({ context }) => {
    if (trackingContexts && context?.name === worldName && context.auxData?.frameId) {
      contexts.set(context.id, { ...context, lastRequestId: 0 });
    }
  });
  session.on("Runtime.executionContextDestroyed", ({ executionContextId, executionContextUniqueId }) => {
    const context = contexts.get(executionContextId);
    if (context && (!executionContextUniqueId || !context.uniqueId || context.uniqueId === executionContextUniqueId)) {
      contexts.delete(executionContextId);
    }
  });
  session.on("Runtime.executionContextsCleared", () => contexts.clear());
  session.on("Runtime.bindingCalled", (event) => {
    if (!active || session.closed || event.name !== bindingName || typeof event.payload !== "string" ||
        Buffer.byteLength(event.payload, "utf8") > maxMessageBytes) return;
    const context = contexts.get(event.executionContextId);
    if (!context || context.auxData.frameId !== mainFrameId) return;
    let request;
    try {
      request = JSON.parse(event.payload);
    } catch {
      return;
    }
    if (request?.token !== token || !Number.isSafeInteger(request.id) || request.id <= context.lastRequestId) return;
    context.lastRequestId = request.id;
    void handleRequest(context, request);
  });

  async function handleRequest(context, { id, action, args }) {
    let response;
    if (!actions.has(action) || !args || typeof args !== "object" || Array.isArray(args)) {
      response = { ok: false, error: "Invalid wallpaper request." };
    } else if (busyStateRoots.has(stateKey)) {
      response = { ok: false, error: "A wallpaper operation is already running." };
    } else {
      busyStateRoots.add(stateKey);
      try {
        response = await runStore(absoluteStateRoot, JSON.stringify({ action, args }));
      } catch (error) {
        response = { ok: false, error: error.message };
      } finally {
        busyStateRoots.delete(stateKey);
      }
    }
    if (!active || session.closed || contexts.get(context.id) !== context) return;
    const encoded = JSON.stringify(JSON.stringify(response));
    await evalInWorld(context, `${slotReference}?.reply(${id}, JSON.parse(${encoded}))`).catch(() => {});
  }

  function detach() {
    if (detaching) return detaching;
    active = false;
    detaching = (async () => {
      // Keep tracking worlds until Chromium confirms the startup script is gone.
      if (!session.closed && scriptId) {
        await session.send("Page.removeScriptToEvaluateOnNewDocument", { identifier: scriptId }).catch(() => {});
      }
      trackingContexts = false;
      const worlds = [...contexts.values()];
      contexts.clear();
      if (session.closed) return;
      const dispose = `try { ${slotReference}?.dispose() } finally { delete globalThis[${JSON.stringify(bindingName)}] }`;
      await Promise.allSettled([
        ...worlds.map((context) => evalInWorld(context, dispose)),
        ...(bindingAdded ? [session.send("Runtime.removeBinding", { name: bindingName })] : []),
      ]);
    })();
    return detaching;
  }

  try {
    await session.send("Runtime.addBinding", { name: bindingName, executionContextName: worldName });
    bindingAdded = true;
    ({ identifier: scriptId } = await session.send("Page.addScriptToEvaluateOnNewDocument", { source, worldName }));
    if (!scriptId) throw new Error("Wallpaper Studio could not register its startup script.");
    const { executionContextId } = await session.send("Page.createIsolatedWorld", { frameId: mainFrameId, worldName });
    const result = await session.send("Runtime.evaluate", {
      expression: source,
      contextId: executionContextId,
      returnByValue: true,
    });
    if (result.exceptionDetails) {
      throw new Error(`Wallpaper Studio could not start: ${result.exceptionDetails.exception?.description ?? result.exceptionDetails.text}`);
    }
    return detach;
  } catch (error) {
    await detach();
    throw error;
  }
}
