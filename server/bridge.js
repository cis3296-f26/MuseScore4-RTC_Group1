const { WebSocket, WebSocketServer } = require("ws");

const remoteUrl = process.env.REMOTE_WS_URL || "wss://musescore-rtc.onrender.com";
const port = Number(process.env.LOCAL_PORT) || 8080;

if (!/^wss?:\/\//.test(remoteUrl)) {
    console.error("Set REMOTE_WS_URL to your server's ws:// or wss:// address.");
    process.exit(1);
}

const localServer = new WebSocketServer({ port });

localServer.on("connection", (local) => {
    const remote = new WebSocket(remoteUrl);
    const pending = [];
    let closed = false;

    function closeBoth() {
        if (closed) return;
        closed = true;
        local.close();
        remote.close();
    }

    local.on("message", (message, binary) => {
        if (remote.readyState === WebSocket.OPEN) {
            remote.send(message, { binary });
        } else if (remote.readyState === WebSocket.CONNECTING) {
            if (pending.length >= 100) {
                closeBoth();
                return;
            }
            pending.push({ message, binary });
        }
    });

    remote.on("open", () => {
        console.log("Connected to remote server");
        for (const item of pending) {
            remote.send(item.message, { binary: item.binary });
        }
        pending.length = 0;
    });

    remote.on("message", (message, binary) => {
        if (local.readyState === WebSocket.OPEN) {
            local.send(message, { binary });
        }
    });

    remote.on("error", (error) => console.error("Remote connection:", error.message));
    local.on("error", (error) => console.error("Local connection:", error.message));
    remote.on("close", closeBoth);
    local.on("close", closeBoth);
});

localServer.on("error", (error) => {
    console.error("Local bridge:", error.message);
    process.exitCode = 1;
});

console.log("MuseScore bridge listening on localhost:" + port);
console.log("Remote server: " + remoteUrl);
