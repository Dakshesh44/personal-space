const $ = (id) => document.getElementById(id);
(async () => {
  const { config } = await chrome.storage.local.get('config');
  if (config) { $('browser').value = config.browser; $('label').value = config.label || ''; $('apiUrl').value = config.apiUrl || 'http://127.0.0.1:8000'; $('apiKey').value = config.apiKey || ''; }
  else if (navigator.brave?.isBrave) $('browser').value = 'brave';
  else if (/Edg\//.test(navigator.userAgent)) $('browser').value = 'edge';
})();
$('save').addEventListener('click', async () => {
  const result = $('result'); result.textContent = 'Connecting…';
  const { config: old } = await chrome.storage.local.get('config');
  const config = { browser: $('browser').value, label: $('label').value.trim(), apiUrl: $('apiUrl').value.trim().replace(/\/$/, ''), apiKey: $('apiKey').value.trim(), profileId: old?.profileId || crypto.randomUUID() };
  if (!config.label || !config.apiKey || !/^http:\/\/(127\.0\.0\.1|localhost)(:\d+)?$/.test(config.apiUrl)) { result.textContent = 'Enter a profile label, API key, and local API address.'; return; }
  try {
    const response = await fetch(`${config.apiUrl}/api/v1/browser-activity/profiles/${config.profileId}`, { method: 'PUT', headers: { 'Content-Type': 'application/json', 'x-api-key': config.apiKey }, body: JSON.stringify({ id: config.profileId, browser: config.browser, label: config.label }) });
    if (!response.ok) {
      let detail = '';
      try { detail = (await response.json()).detail || ''; } catch {}
      throw new Error(detail || `Personal Space returned HTTP ${response.status}. Check the API key and service.`);
    }
    const registration = await response.json();
    if (!registration.browser_token) throw new Error('Personal Space did not return a profile token. Update the backend and try again.');
    config.browserToken = registration.browser_token;
    delete config.apiKey;
    await chrome.storage.local.set({ config, enabled: true, remoteControl: null });
    $('apiKey').value = '';
    result.textContent = 'Connected. Active website time will now be recorded locally.';
  } catch (error) { result.textContent = error.message || 'Could not reach Personal Space. Check that its local service is running.'; }
});
