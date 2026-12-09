chrome.runtime.sendMessage({ type: 'status' }, (status) => {
  document.getElementById('state').textContent = status?.configured ? 'Profile connected to your local Personal Space service.' : 'Set up this browser profile to begin.';
  const toggle = document.getElementById('enabled'); toggle.checked = Boolean(status?.enabled);
  toggle.addEventListener('change', () => chrome.runtime.sendMessage({ type: 'set-enabled', enabled: toggle.checked }));
});
