const { WebSocket, WebSocketServer } = require("ws");

function startBridge(onStatus, remoteUrl = "wss://musescore-rtc.onrender.com") {
    const port = 8080;
    const localServer = new WebSocketServer({ port });
    const connections = new Set();
    let stopped = false;

    localServer.on("listening", () => onStatus("Bridge running on port " + port));
    localServer.on("error", (error) => onStatus("Bridge error: " + error.message));

    localServer.on("connection", (local) => {
        const remote = new WebSocket(remoteUrl);
        const pending = [];
        connections.add({ local, remote });
        let closed = false;
        const pair = [...connections].find((entry) => entry.local === local);

        function closeBoth() {
            if (closed) return;
            closed = true;
            connections.delete(pair);
            if (local.readyState === WebSocket.OPEN) local.close();
            else local.terminate();
            if (remote.readyState === WebSocket.OPEN) remote.close();
            else remote.terminate();
        }

        local.on("message", (message, binary) => {
            if (remote.readyState === WebSocket.OPEN) {
                remote.send(message, { binary });
            } else if (remote.readyState === WebSocket.CONNECTING) {
                if (pending.length >= 100) return closeBoth();
                pending.push({ message, binary });
            }
        });

        remote.on("open", () => {
            onStatus("Connected to Render");
            for (const item of pending) {
                remote.send(item.message, { binary: item.binary });
            }
            pending.length = 0;
        });
        remote.on("message", (message, binary) => {
            if (local.readyState === WebSocket.OPEN) local.send(message, { binary });
        });
        remote.on("error", (error) => onStatus("Cloud connection: " + error.message));
        local.on("error", (error) => onStatus("MuseScore connection: " + error.message));
        remote.on("close", closeBoth);
        local.on("close", closeBoth);
    });

    return {
        stop() {
            if (stopped) return;
            stopped = true;
            for (const { local, remote } of connections) {
                local.terminate();
                remote.terminate();
            }
            connections.clear();
            localServer.close();
        }
    };
}

module.exports = { startBridge };
