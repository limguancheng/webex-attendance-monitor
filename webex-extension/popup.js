const status = document.getElementById('status');
const timerLabel = document.getElementById('timerLabel');
const timerValue = document.getElementById('timerValue');
async function activeTab() { const [tab] = await chrome.tabs.query({ active: true, currentWindow: true }); return tab; }
async function refresh() {
  try {
    const state = await chrome.runtime.sendMessage({ type: 'GET_STATE' });
    status.textContent = state.message || `Count: ${state.count ?? 'not detected'}; ${state.phaseText || ''}`;
    timerLabel.textContent = state.phaseText || 'Helper status';
    const n = state.remainingSeconds || 0;
    timerValue.textContent = `${Math.floor(n / 60)}:${String(n % 60).padStart(2, '0')}`;
  } catch { status.textContent = 'Local helper unavailable.'; }
}
document.getElementById('start').onclick = async () => {
  const tab = await activeTab();
  if (!tab?.id || !tab.url?.includes('webex.com')) { status.textContent = 'Switch to the Webex meeting tab first.'; return; }
  const result = await chrome.runtime.sendMessage({ type: 'START', tabId: tab.id });
  status.textContent = result?.message || 'Starting monitor.';
};
document.getElementById('stop').onclick = async () => {
  const result = await chrome.runtime.sendMessage({ type: 'STOP' });
  status.textContent = result?.message || 'Stopped.';
};
refresh(); setInterval(refresh, 500);
