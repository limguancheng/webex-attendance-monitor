const LOCAL = 'http://127.0.0.1:8765';
async function local(path, body) {
  const response = await fetch(`${LOCAL}${path}`, body === undefined ? {} : {
    method: 'POST', headers: { 'Content-Type': 'text/plain' }, body: JSON.stringify(body)
  });
  if (!response.ok) throw new Error(`Local helper returned ${response.status}`);
  return response.json();
}
async function tellTab(tabId, type) {
  try { await chrome.tabs.sendMessage(tabId, { type }); } catch {}
}
chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
  (async () => {
    const tabId = message.tabId ?? sender.tab?.id;
    if (message.type === 'START') {
      try {
        const state = await local('/api/state');
        if (!state.enabled) { sendResponse({ message: 'Open the localhost dashboard and click Start monitoring first.' }); return; }
        await chrome.scripting.executeScript({ target: { tabId }, files: ['content.js'] });
        await tellTab(tabId, 'MONITOR_START');
        sendResponse({ message: 'Extension connected to local helper and monitoring Webex.' });
      } catch (error) { sendResponse({ message: `Start LocalMonitor.ps1 and click Start monitoring on localhost first. ${error.message}` }); }
      return;
    }
    if (message.type === 'STOP') {
      await tellTab(tabId, 'MONITOR_STOP');
      try { await local('/api/config', { enabled: false }); } catch {}
      sendResponse({ message: 'Monitoring stopped.' }); return;
    }
    if (message.type === 'GET_STATE') {
      try { sendResponse(await local('/api/state')); }
      catch { sendResponse({ message: 'Local helper is not running. Start LocalMonitor.ps1.' }); }
      return;
    }
    if (message.type === 'COUNT') {
      try { sendResponse(await local('/api/count', message.data)); }
      catch (error) { sendResponse({ message: `Local helper connection failed: ${error.message}` }); }
      return;
    }
  })().catch(error => sendResponse({ message: error.message }));
  return true;
});
chrome.tabs.onRemoved.addListener(tabId => tellTab(tabId, 'MONITOR_STOP'));
