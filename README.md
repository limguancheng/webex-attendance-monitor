# Webex Attendance Monitor

A local Windows and Chrome tool that watches the participant count shown in a Webex meeting and can click Webex's **Leave** or **End meeting** control after the count stays at or below a threshold for a chosen time.

> If you are the host, Webex may show **End meeting**, which can end the meeting for everyone. Test in a meeting you can safely leave.

## How it works

1. The Chrome extension reads the visible participant count and Webex control positions from the active meeting tab.
2. The localhost dashboard lets you set the participant threshold and countdown duration. The default threshold is **60** and the default countdown is **300 seconds**.
3. The PowerShell helper receives the count from the extension. If the count stays at or below the threshold for the full countdown, it sends a Windows mouse click to Webex's visible Leave/End control. It can also click a visible confirmation control.

The countdown resets if the participant count rises above the threshold. The count is the number Webex displays, which may include you.

## Requirements

- Windows 10 or 11
- Google Chrome
- Windows PowerShell
- A Webex meeting open in Chrome

## Setup

### Load the Chrome extension

1. Open `chrome://extensions` in Chrome.
2. Turn on **Developer mode**.
3. Choose **Load unpacked** and select this repository's `webex-extension` folder.

### Start the local helper

Open PowerShell in the repository folder and run:

```powershell
powershell -ExecutionPolicy Bypass -File .\local-helper\LocalMonitor.ps1
```

Keep the helper window open. It opens the dashboard at [http://127.0.0.1:8765](http://127.0.0.1:8765).

## Use

1. On the dashboard, set the threshold and countdown duration in seconds.
2. Leave **Allow real mouse clicks** off for a dry run.
3. To calibrate the main control, choose **Capture Webex X position**, switch to the Webex tab, hover over the red Leave/End button, and press **F8** without clicking.
4. If Webex shows a separate confirmation after leaving, choose **Capture confirmation position**, hover over that confirmation button, and press **F8**.
5. Click **Start monitoring** on the dashboard.
6. On the Webex meeting tab, open the extension and click **Start Webex monitor**. Keep the Webex tab visible and active.
7. Confirm that the dashboard shows the participant count and countdown. In dry-run mode, it reports the click it would make without clicking.
8. For a real click, stop monitoring, check **Allow real mouse clicks**, start the dashboard monitor again, then start the extension monitor on Webex.

Use **Stop** on the dashboard or the extension to stop monitoring. Closing the PowerShell helper also stops it.

## Privacy and limitations

- The extension sends the participant count and control coordinates to the local helper at `127.0.0.1:8765`. The helper does not receive meeting audio or video.
- The tool does not start or stop screen recording.
- Real clicks depend on the Webex tab being visible and active and on the page layout staying stable. Webex interface changes can affect detection or click positions.
- The root `Webex-Attendance-Monitor.ps1` file is a retired prototype notice. Use `local-helper\LocalMonitor.ps1` to start the current version.
