const { contextBridge, ipcRenderer } = require("electron");

contextBridge.exposeInMainWorld("rtc", {
    install: (directory) => ipcRenderer.invoke("install-plugin", directory),
    chooseDirectory: () => ipcRenderer.invoke("choose-directory"),
    start: () => ipcRenderer.invoke("start-bridge"),
    stop: () => ipcRenderer.invoke("stop-bridge"),
    status: () => ipcRenderer.invoke("get-status"),
    onStatus: (callback) => ipcRenderer.on("status", (_event, value) => callback(value))
});
