# MuseScore 4 Real-Time Collaboration

**Team:** Fahad, David, Jed, Bennett, Michael

## Prerequisites

- **MuseScore Studio 4** installed.
- **Node.js** installed on your machine.
- An internet connection.

The collaboration server is hosted online. You do **not** need to run `server.js` or have a Firebase service-account key to use the plugin.

## Connection Setup

1. Open a terminal in the project directory and navigate to the server folder:

   ```bash
   cd server
   ```

2. Install the required dependencies:

   ```bash
   npm install
   ```

3. Start the local WebSocket bridge:

   **macOS / Linux:**

   ```bash
   REMOTE_WS_URL=wss://musescore-rtc.onrender.com node bridge.js
   ```

   **Windows PowerShell:**

   ```powershell
   $env:REMOTE_WS_URL="wss://musescore-rtc.onrender.com"
   node bridge.js
   ```

4. Leave the terminal running while using the plugin. The bridge listens on port `8080` and forwards MuseScore messages to the online server.

   The terminal should show:

   ```text
   MuseScore bridge listening on localhost:8080
   Remote server: wss://musescore-rtc.onrender.com
   ```

   `Connected to remote server` appears when MuseScore connects through the bridge.

   **Note:** Don't run `node server.js` at the same time as the bridge, since both use port `8080` locally. If Render's free service has been idle, the first connection may take longer.

## Installing Plugin

1. Copy `MS4RTC.qml` into your MuseScore plugins folder.

   To find it, open MuseScore and check **Edit → Preferences → Folders** for the **Plugins** path.

2. In MuseScore, open **Plugins → Plugin Manager** and enable **MuseScore 4 Real-Time Collab**.
3. Open a score and launch the plugin from the **Plugins** menu.
4. Click **Host** to create a session, or enter an existing session code and click **Join**.

   The host's session code is displayed in the plugin. Share it with collaborators so they can join from their own computers.

   Each collaborator must run their own local bridge and use the same online server address.

## Testing

1. Start the bridge and open MuseScore with a score.
2. Host a session and copy the session code.
3. Open the plugin on another MuseScore instance or computer, start its bridge if needed, and join with that code.
4. Check that the joining score receives the host's notes and that edits synchronize between clients.

### Command-line Test Client

With the bridge running and a session already hosted, open another terminal in the `server` folder and run:

```bash
node test-client.js <ROOM-CODE>
```

## Running the Server Locally (Development Only)

The shared server is already deployed to Render, so most users can skip this section. If you're developing or testing the backend locally, you'll need a Firebase `serviceAccountKey.json` in the `server` folder (or the configured Firebase environment variable).

```bash
cd server
npm install
node server.js
```

Stop the bridge before starting the local server. Never commit `serviceAccountKey.json` to GitHub.
