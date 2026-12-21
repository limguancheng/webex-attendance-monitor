let monitorTimer;
const label = el => [el.innerText, el.getAttribute('aria-label'), el.getAttribute('title'), el.value].filter(Boolean).join(' ').replace(/\s+/g, ' ').trim();
function visibleControls() {
  const roots = [document];
  for (let i = 0; i < roots.length; i++) for (const el of roots[i].querySelectorAll('*')) if (el.shadowRoot) roots.push(el.shadowRoot);
  return roots.flatMap(root => [...root.querySelectorAll('button,[role="button"],input[type="button"],[aria-label],[title]')]).filter(el => el.getClientRects().length && !el.disabled);
}
function point(el) {
  const r = el.getBoundingClientRect();
  // Send Windows logical screen coordinates. The helper's SetCursorPos call is
  // DPI virtualized by Windows, so multiplying by devicePixelRatio here doubles the scale.
  return { x: Math.round(window.screenX + window.outerWidth - window.innerWidth + r.left + r.width / 2), y: Math.round(window.screenY + window.outerHeight - window.innerHeight + r.top + r.height / 2) };
}
function readData() {
  const text = document.body?.innerText || '';
  const match = text.match(/(?:Participants|Attendees)\s*\(\s*(\d{1,4})\s*\)/i) || text.match(/In the meeting\s*\(\s*(\d{1,4})\s*\)/i);
  const controls = visibleControls();
  const end = controls.find(el => /\bend meeting\b/i.test(label(el)));
  const leave = controls.find(el => /^leave( meeting)?$/i.test(label(el)) || /\bleave meeting\b/i.test(label(el)));
  const mains = [end, leave].filter(Boolean).map(point);
  const confirm = controls.find(el => /^(leave( meeting)?|end meeting( for all)?)$/i.test(label(el)) && (() => {
    const p = point(el); return mains.every(m => Math.hypot(m.x-p.x,m.y-p.y) > 35);
  })());
  return { count: match ? Number(match[1]) : null, endPoint: end ? point(end) : null, leavePoint: leave ? point(leave) : null, confirmPoint: confirm ? point(confirm) : null };
}
function poll() {
  try { chrome.runtime.sendMessage({ type: 'COUNT', data: readData() }).catch(() => { clearInterval(monitorTimer); monitorTimer = undefined; }); }
  catch { clearInterval(monitorTimer); monitorTimer = undefined; }
}
chrome.runtime.onMessage.addListener(message => {
  if (message.type === 'MONITOR_START') { clearInterval(monitorTimer); poll(); monitorTimer = setInterval(poll, 1000); }
  if (message.type === 'MONITOR_STOP') { clearInterval(monitorTimer); monitorTimer = undefined; }
});
