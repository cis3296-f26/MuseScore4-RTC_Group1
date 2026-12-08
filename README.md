# MuseScore 4 Real-Time Collaboration

**Team:** Fahad, David, Jed, Bennett, Michael

MuseScore RTC is a plugin for **MuseScore Studio 4** that lets multiple people collaborate on a score over the internet. One person hosts a session and shares a session code; other users can join, receive the host's score, and make changes that synchronize between connected clients.

## Requirements

- MuseScore Studio 4
- Windows or macOS
- An internet connection

**You do not need Node.js, a terminal, or a Firebase service-account key to use the desktop launcher.** The collaboration server is hosted online, and the launcher handles the local WebSocket connection.

## Download and Install

Download the appropriate installer from the [GitHub Releases page](https://github.com/jedkutai/MuseScore4-RTC_Group1/releases). If no release is available yet, the project team must publish the tested installers before end users can download them here.

### Windows

1. Download the Windows `.exe` installer from the release.
2. Run it and follow the installation prompts.
3. Launch **MuseScore RTC**.

Windows may warn about an unrecognized application because the installer is not code-signed. Only proceed if you downloaded it from the project's official release and trust the file.

### macOS

1. Download the macOS Intel `.dmg` from the release.
2. Open the DMG and install **MuseScore RTC** using the instructions shown.
3. Open **MuseScore RTC**.

The currently tested macOS package is an **Intel (x64) build**. On an Apple Silicon (M-series) Mac, it may require **Rosetta 2**. macOS may also display a security warning because the app is not signed/notarized; only open it if you trust the release.

## First-Time Setup

1. Open the **MuseScore RTC** launcher.
2. Click **Install Plugin**. This copies `MS4RTC.qml` into the MuseScore plugins folder.
3. If your MuseScore installation uses a different plugins folder, click **Choose Folder** and select the correct directory. You can find the folder in MuseScore under **Edit → Preferences → Folders → Plugins** (menu wording may vary by OS).
4. In MuseScore Studio 4, open **Plugins → Plugin Manager** and enable **MuseScore 4 Real-Time Collab**.
5. Open a score in MuseScore and launch the plugin from the **Plugins** menu.

The launcher starts the local bridge automatically when opened. If necessary, click **Start Connection**. **Keep the launcher open** while collaborating. You can click **Stop Connection** when finished.

## Hosting and Joining a Session

### Host

1. Open a score in MuseScore Studio 4.
2. Launch **MuseScore 4 Real-Time Collab** from the Plugins menu.
3. Click **Host** to create a session.
4. Share the displayed four-character session code with your collaborators.

### Join

1. Open MuseScore Studio 4 and a score.
2. Make sure the **MuseScore RTC** launcher is open and connected on your computer.
3. Launch the plugin, enter the host's session code, and click **Join**.
4. The joiner's score should receive a snapshot of the host's score. Subsequent supported note edits synchronize between connected clients.

**Important:** Joining can replace the notes in your current score with the host's score. Use a blank score or save a separate copy of anything you want to keep before joining. The host should stay connected for the session to continue.

Each collaborator needs MuseScore Studio 4, the plugin, the launcher, and an internet connection.

## Testing Collaboration

1. On the first computer, open the launcher and host a session in MuseScore.
2. On a second computer, open the launcher and join using the session code.
3. Confirm that the second score receives the host's existing notes and chords.
4. Add or edit notes on the host and verify the changes appear on the other computer.
5. Make changes on the joining computer and verify they appear on the host.
6. Test closing a session and reconnecting if needed.

The launcher starting successfully only confirms that the connection component runs; **test actual score synchronization** to verify collaboration end to end.

## Troubleshooting

- **Plugin does not appear in MuseScore:** Check that `MS4RTC.qml` was installed into MuseScore's active plugins folder, then enable it in Plugin Manager. Restart MuseScore if needed.
- **Plugin cannot connect:** Make sure MuseScore RTC is open and its connection has started. Check your internet connection. The bridge uses local port `8080`; close any old manually started bridge or local server using that port.
- **Joining does not synchronize notes:** Confirm both users are connected to the online server and entered the same session code. Have the host keep the session open.
- **First connection takes longer:** The hosted Render service may need to wake up after inactivity.
- **macOS app will not open:** Confirm whether your Mac is Intel or Apple Silicon. The currently provided macOS build targets Intel; Apple Silicon may require Rosetta 2. macOS security controls may also block unsigned applications.

## How It Works

MuseScore Studio 4 communicates with the local WebSocket bridge managed by the launcher. The bridge forwards messages to the shared WebSocket server hosted on Render. The server routes session messages between collaborators. Firebase/Firestore supports session-related server data; users do not need Firebase credentials.

## Development Setup (Optional)

The following instructions are **for developers only**. Regular users should install the launcher rather than use terminal commands.

### Run the bridge manually

Install [Node.js](https://nodejs.org/) and run:

```bash
cd server
npm install
```

On macOS/Linux:

```bash
REMOTE_WS_URL=wss://musescore-rtc.onrender.com node bridge.js
```

On Windows PowerShell:

```powershell
$env:REMOTE_WS_URL="wss://musescore-rtc.onrender.com"
node bridge.js
```

Keep the terminal open while collaborating. The bridge listens on local port `8080`. Do not start a manual bridge and the desktop launcher's bridge at the same time.

### Command-line test client

With a bridge running and a session already hosted, open another terminal in the `server` folder:

```bash
node test-client.js <ROOM-CODE>
```

### Run the server locally

The shared server is already deployed to Render; local hosting is only necessary for backend development. A Firebase `serviceAccountKey.json` file or configured Firebase credentials are required for local server development.

```bash
cd server
npm install
node server.js
```

Stop the bridge before starting the local server if both use port `8080`. **Never commit `serviceAccountKey.json` or other credentials to GitHub.**
