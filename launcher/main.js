const { app, BrowserWindow, ipcMain, dialog, shell } = require("electron");
const fs = require("node:fs");
const path = require("node:path");
const { startBridge } = require("./bridge");

let window;
let bridge;
let connectionStatus = "Not started";

function notify(message) {
    connectionStatus = message;
    if (window && !window.isDestroyed()) window.webContents.send("status", message);
}

function pluginDirectory() {
    return path.join(app.getPath("documents"), "MuseScore4", "Plugins");
}

function startConnection() {
    if (bridge) return;
    try {
        bridge = startBridge(notify);
    } catch (error) {
        notify("Unable to start bridge: " + error.message);
    }
}

function stopConnection() {
    if (bridge) {
        bridge.stop();
        bridge = null;
    }
    notify("Stopped");
}

async function installPlugin(targetDir) {
    const folder = targetDir || pluginDirectory();
    const source = path.join(__dirname, "assets", "MS4RTC.qml");
    const target = path.join(folder, "MS4RTC.qml");
    try {
        fs.mkdirSync(folder, { recursive: true });
        if (fs.existsSync(target)) {
            const existing = fs.readFileSync(target);
            const replacement = fs.readFileSync(source);
            if (!existing.equals(replacement)) {
                fs.copyFileSync(target, target + ".backup-" + Date.now());
            }
        }
        fs.copyFileSync(source, target);
        return { ok: true, message: "Installed plugin to " + target };
    } catch (error) {
        return { ok: false, message: error.message };
    }
}

app.whenReady().then(() => {
    ipcMain.handle("install-plugin", (_event, dir) => installPlugin(dir));
    ipcMain.handle("choose-directory", async () => {
        const result = await dialog.showOpenDialog(window, {
            properties: ["openDirectory", "createDirectory"],
            defaultPath: pluginDirectory()
        });
        return result.canceled ? null : result.filePaths[0];
    });
    ipcMain.handle("start-bridge", () => { startConnection(); return connectionStatus; });
    ipcMain.handle("stop-bridge", () => { stopConnection(); return connectionStatus; });
    ipcMain.handle("get-status", () => ({ status: connectionStatus, directory: pluginDirectory() }));
    ipcMain.handle("open-plugin-folder", () => shell.openPath(pluginDirectory()));

    window = new BrowserWindow({
        width: 570,
        height: 490,
        resizable: false,
        title: "MuseScore RTC",
        webPreferences: {
            preload: path.join(__dirname, "preload.js"),
            contextIsolation: true,
            nodeIntegration: false,
            sandbox: false
        }
    });
    window.setMenuBarVisibility(false);
    window.loadFile("index.html");
    startConnection();
});

app.on("window-all-closed", () => { stopConnection(); app.quit(); });
