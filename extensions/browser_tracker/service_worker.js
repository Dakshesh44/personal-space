const ALARM = 'personal-space-checkpoint';
let operationQueue = Promise.resolve();
function enqueue(operation) {
  operationQueue = operationQueue.then(operation).catch(() => {});
  return operationQueue;
}

chrome.runtime.onInstalled.addListener(() => chrome.alarms.create(ALARM, { periodInMinutes: 0.5 }));
chrome.runtime.onStartup.addListener(() => {
  chrome.alarms.create(ALARM, { periodInMinutes: 0.5 });
  return enqueue(reconcile);
});
chrome.tabs.onActivated.addListener(() => void enqueue(reconcile));
chrome.tabs.onUpdated.addListener((_id, change) => { if (change.url || change.status === 'complete') void enqueue(reconcile); });
chrome.windows.onFocusChanged.addListener(() => void enqueue(reconcile));
chrome.idle.onStateChanged.addListener(() => void enqueue(reconcile));
chrome.alarms.onAlarm.addListener((alarm) => { if (alarm.name === ALARM) void enqueue(checkpoint); });
chrome.runtime.onMessage.addListener((message, _sender, sendResponse) => {
  if (message?.type === 'status') {
    chrome.storage.local.get(['config', 'enabled']).then(async ({ config, enabled }) => {
      const globalEnabled = await remoteTrackingEnabled(config);
      sendResponse({ configured: Boolean(config?.apiUrl && config?.profileId && config?.browserToken), enabled: enabled !== false && globalEnabled });
    });
    return true;
  }
  if (message?.type === 'set-enabled') {
    enqueue(async () => {
      await chrome.storage.local.set({ enabled: message.enabled });
      await reconcile();
      sendResponse({ ok: true });
    });
    return true;
  }
});

async function configState() { return chrome.storage.local.get(['config', 'enabled', 'session', 'pending']); }
async function currentTarget(config, enabled) {
  if (!config?.browserToken || enabled === false || !(await remoteTrackingEnabled(config))) return null;
  // Give reading and watching a short pause before classifying the browser as idle.
  const idle = await chrome.idle.queryState(180);
  if (idle !== 'active') return null;
  const focused = await chrome.windows.getLastFocused();
  if (!focused?.focused) return null;
  const [tab] = await chrome.tabs.query({ active: true, windowId: focused.id });
  if (!tab?.url) return null;
  try {
    const url = new URL(tab.url);
    if (!['http:', 'https:'].includes(url.protocol)) return null;
    return { profileId: config.profileId, domain: url.hostname.toLowerCase().replace(/^www\./, '') };
  } catch { return null; }
}
async function reconcile() {
  const { config, enabled, session } = await configState();
  const target = await currentTarget(config, enabled);
  const now = Date.now();
  if (session && (!target || target.domain !== session.domain || target.profileId !== session.profileId)) {
    await saveInterval(session, now);
    await chrome.storage.local.set({ session: null });
  }
  if (target && (!session || target.domain !== session.domain || target.profileId !== session.profileId)) {
    await chrome.storage.local.set({ session: { ...target, checkpointAt: now } });
  }
  await flushPending(config);
}
async function checkpoint() {
  const { config, enabled, session } = await configState();
  await sendHeartbeat(config);
  if (session) {
    const target = await currentTarget(config, enabled);
    if (!target || target.domain !== session.domain || target.profileId !== session.profileId) {
      await saveInterval(session, Date.now());
      await chrome.storage.local.set({ session: null });
    } else {
      await saveInterval(session, Date.now());
    }
  }
  await flushPending(config);
  await reconcile();
}
async function saveInterval(session, now) {
  const start = session.checkpointAt;
  const seconds = Math.floor((now - start) / 1000);
  if (seconds <= 0) return;
  const segment = { id: crypto.randomUUID(), profile_id: session.profileId, domain: session.domain, started_at: new Date(start).toISOString(), duration_seconds: Math.min(seconds, 3600) };
  const { pending } = await chrome.storage.local.get('pending');
  await chrome.storage.local.set({ pending: [...(pending || []), segment], session: { ...session, checkpointAt: now } });
}
async function flushPending(config) {
  if (!config?.apiUrl || !config?.browserToken) return;
  const { pending } = await chrome.storage.local.get('pending');
  if (!pending?.length) return;
  const batch = pending.slice(0, 100);
  try {
    const response = await fetch(`${config.apiUrl}/api/v1/browser-activity/segments`, {
      method: 'POST', headers: { 'Content-Type': 'application/json', 'x-browser-token': config.browserToken },
      body: JSON.stringify({ segments: batch })
    });
    if (!response.ok) return;
    await chrome.storage.local.set({ pending: pending.slice(batch.length) });
  } catch { /* Keep queued locally until the Personal Space service is reachable. */ }
}

async function remoteTrackingEnabled(config) {
  if (!config?.browserToken) return false;
  const { remoteControl } = await chrome.storage.local.get('remoteControl');
  if (remoteControl && Date.now() - remoteControl.checkedAt < 30000) return remoteControl.enabled;
  try {
    const response = await fetch(`${config.apiUrl}/api/v1/browser-activity/tracking-enabled`, {
      headers: { 'x-browser-token': config.browserToken }
    });
    if (!response.ok) return remoteControl?.enabled ?? true;
    const result = await response.json();
    await chrome.storage.local.set({ remoteControl: { enabled: result.enabled === true, checkedAt: Date.now() } });
    return result.enabled === true;
  } catch { return remoteControl?.enabled ?? true; }
}

async function sendHeartbeat(config) {
  if (!config?.browserToken || !config?.profileId) return;
  try {
    await fetch(`${config.apiUrl}/api/v1/browser-activity/profiles/${config.profileId}/heartbeat`, {
      method: 'POST', headers: { 'x-browser-token': config.browserToken }
    });
  } catch { /* The next alarm will retry the local profile heartbeat. */ }
}
