const { WebSocket, WebSocketServer } = require("ws");
const { spawn } = require("child_process");

const cloudPort = 19181;
const localPort = 19182;
const remote = new WebSocketServer({ host: "127.0.0.1", port: cloudPort });
let bridge;
let client;
let finished = false;

function finish(error) {
    if (finished) return;
    finished = true;
    if (error) console.error(error.message || error);
    else console.log("Bridge test passed: local and remote messages were forwarded.");
    if (client) client.terminate();
    if (bridge) bridge.kill();
    remote.close();
    process.exitCode = error ? 1 : 0;
}

const timeout = setTimeout(() => finish(new Error("Bridge test timed out")), 5000);
remote.on("connection", (socket) => {
    socket.send(JSON.stringify({ type: "Connected" }));
    socket.on("message", (data) => {
        const message = JSON.parse(data.toString());
        if (message.type === "HostSession") socket.send(JSON.stringify({ type: "SessionCreated", sessionCode: "TEST" }));
    });
});
remote.on("listening", () => {
    bridge = spawn(process.execPath, ["bridge.js"], {
        cwd: __dirname,
        env: { ...process.env, REMOTE_WS_URL: `ws://127.0.0.1:${cloudPort}`, LOCAL_PORT: String(localPort) },
        stdio: ["ignore", "pipe", "pipe"]
    });
    bridge.stderr.on("data", (data) => console.error(data.toString()));
    bridge.stdout.on("data", (data) => {
        if (data.toString().includes("bridge listening")) {
            client = new WebSocket(`ws://127.0.0.1:${localPort}`);
            client.on("message", (data) => {
                const message = JSON.parse(data.toString());
                if (message.type === "Connected") client.send(JSON.stringify({ type: "HostSession" }));
                if (message.type === "SessionCreated" && message.sessionCode === "TEST") {
                    clearTimeout(timeout);
                    finish();
                }
            });
            client.on("error", finish);
        }
    });
    bridge.on("error", finish);
});
