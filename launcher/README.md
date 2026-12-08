# MuseScore RTC launcher (release candidate)

This is a desktop launcher for the existing MuseScore 4 RTC plugin. It packages the WebSocket bridge inside an Electron app so an end user does **not** need to install Node.js or open Terminal. The Node.js server remains hosted on Render.

## For users

1. Install MuseScore Studio 4 separately.
2. Install and open the MuseScore RTC launcher.
3. Click **Install Plugin**. If MuseScore uses a nonstandard plugin directory, click **Choose Folder** and select the directory shown in MuseScore's Preferences > Folders.
4. Restart MuseScore, enable the plugin in **Plugin Manager**, and open a score.
5. Keep the launcher open while using the plugin; the bridge starts automatically.
6. In MuseScore's plugin, click **Host** and share the session code, or enter a code and **Join**.

MuseScore usually keeps plugins under `Documents/MuseScore4/Plugins`. Windows users with OneDrive redirection or people who configured a custom MuseScore plugin folder should use **Choose Folder**.

## For developers

Place the directory in your repository as `launcher/` (alongside `server/` and `MS4RTC.qml`).

```bash
cd launcher
npm install
npm start
```

To build on a Mac: `npm run dist:mac`. To build on Windows: `npm run dist:win`.

The included `.github/workflows/build-installers.yml` expects the launcher files under `launcher/`. Copy this workflow to your repository's root `.github/workflows/` directory, not under `launcher/`. Use the **Actions** tab to run it manually. Download the resulting build artifacts, test them on a fresh macOS/Windows machine, then attach the tested `.dmg`/`.exe` to a GitHub Release.

These are **unsigned** builds. They may produce Gatekeeper/SmartScreen warnings. The macOS DMG and Windows installer still need real-device validation before your final submission; they have not been built or executed in this environment.

## Notes

- The launcher connects to `wss://musescore-rtc.onrender.com`. The hosted service must remain available during grading.
- The launcher owns port 8080. Do not run `server.js` or `bridge.js` separately on the same computer.
- Closing the launcher stops collaboration connections. MuseScore remains usable locally.
- No Firebase credentials are required on end-user devices.
- The launcher bundles the current plugin from `MuseScore4-RTC_Group1(9).zip` and mirrors its local/remote WebSocket forwarding behavior. It does not modify MuseScore note synchronization.
- This is a release candidate, not a verified final release. Run the installer on machines outside your development environment before submitting.
