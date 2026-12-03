import MuseScore 3.0
import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15
import FileIO 3.0

MuseScore {
    id: root
    title: "MuseScore 4 Real-Time Collab"
    description: "This plugin allows for collaboration in MuseScore 4."
    requiresScore: true
    version: "4.0"
    pluginType: "dialog"
    width: 400
    height: 350
    property int nodeSocketID: -1
    property string activeSessionCode: ""
    property int lastNoteCount: -1
    property var lastScoreSnapshot: ({})
    property bool waitingForHostSnapshot: false
    property bool isHostSession: false
    property int lastTick: -1
    property int lastPitch: -1
    property bool isRemoteUpdate: false
    property string lastCursorPositionKey: ""
    property string lastSyncError: "Unknown error"
    property string scoreWarning: ""

    property var tickSizes: [1920, 960, 480, 240, 120, 60, 30]
    property var denoms: [1, 2, 4, 8, 16, 32, 64]
    /*
    tickSizes and denoms key: 1920/1: Whole Note/Rest. 960/2: Half Note/Rest.
    480/4: Quarter Note/Rest. 240/8: Eighth Note/Rest. 120/16: 16th Note/Rest.
    60/32: 32nd Note/Rest. 30/64: 64th Note/Rest
    */
    //GUI for determining hosting/joining score
    Dialog {
        id: mainDialog
        width: 400
        height: 350
        visible: true

        background: Rectangle {
            color: "#323c4d"
            radius: 0
        }
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 10

            Label {
                text: "Host or Join a Score"
                font.family: "Corbel"
                color: "white"
                font.pixelSize: 32
                Layout.alignment: Qt.AlignHCenter
            }

            Label {
                text: "Session: " + root.activeSessionCode + (root.isHostSession ? " (Host)" : " (Joined)")
                visible: root.activeSessionCode.length > 0
                color: "#a9d8ff"
                font.bold: true
                font.pixelSize: 17
                Layout.alignment: Qt.AlignHCenter
            }

            Label {
                text: root.scoreWarning
                visible: root.scoreWarning.length > 0
                color: "#ffd27f"
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }

            Button {
                text: "Host"
                Layout.alignment: Qt.AlignHCenter
                onClicked: {
                    if (root.nodeSocketID === -1) {
                        sessionStatus.text = "Not connected to server.";
                        return;
                    }

                    api.websocket.send(root.nodeSocketID, JSON.stringify({
                        type: "HostSession"
                    }));
                }
            }
            Button {
                id: joinButton
                text: "Join"
                Layout.alignment: Qt.AlignHCenter
                onClicked: {
                    if (root.nodeSocketID === -1) {
                        sessionStatus.text = "Not connected to server.";
                        return;
                    }

                    var code = joinCode.text.trim().toUpperCase();

                    if (!/^[A-Z0-9]{4}$/.test(code)) {
                        sessionStatus.text = "Enter a valid 4-character code.";
                        return;
                    }

                    api.websocket.send(root.nodeSocketID, JSON.stringify({
                        type: "JoinSession",
                        sessionCode: code
                    }));
                }
            }
            TextArea {
                id: joinCode
                Layout.fillWidth: true
                Layout.fillHeight: true
                wrapMode: Text.Wrap
                font.pixelSize: 14
                color: "white"
                background: Rectangle {
                    color: "black"
                    radius: 5
                }
                onTextChanged: {
                    cursorPosition = length;
                    joinButton.text = "Join " + joinCode.text;
                }
            }
            Label {
                id: remoteCursorStatus
                text: "Other collaborator: no selection reported"
                color: "#a9d8ff"
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            Label {
                id: sessionStatus
                text: "Connecting to server (Can take up to one minute)..."
                color: "white"
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
        }
    }
    
    function scoreSettings() {
        var info = { staffCount: curScore ? curScore.nstaves : 0, keys: [], timeSignature: "" };
        if (!curScore) return info;

        for (var i = 0; i < curScore.nstaves; i++) {
            var cursor = curScore.newCursor();
            cursor.track = i * 4;
            cursor.rewind(0);
            info.keys.push(cursor.segment ? cursor.keySignature : null);
        }

        var measure = curScore.firstMeasure;
        if (measure && measure.timesigActual !== undefined && measure.timesigActual !== null) {
            var timeSig = measure.timesigActual;
            if (timeSig.numerator !== undefined && timeSig.denominator !== undefined) {
                info.timeSignature = String(timeSig.numerator) + "/" + String(timeSig.denominator);
            } else {
                var value = String(timeSig);
                if (/^[0-9]+\s*\/\s*[0-9]+$/.test(value)) {
                    info.timeSignature = value.replace(/\s/g, "");
                }
            }
        }
        return info;
    }

    function compareScoreSettings(host) {
        if (!host || !curScore) return "";
        var local = root.scoreSettings();
        var differences = [];

        if (host.staffCount !== local.staffCount) {
            differences.push("staff count");
        }
        if (host.timeSignature && local.timeSignature &&
            host.timeSignature !== local.timeSignature) {
            differences.push("time signature");
        }
        if (host.keys && local.keys) {
            for (var i = 0; i < Math.min(host.keys.length, local.keys.length); i++) {
                if (host.keys[i] !== null && local.keys[i] !== null &&
                    host.keys[i] !== local.keys[i]) {
                    differences.push("key signature (staff " + (i + 1) + ")");
                }
            }
        }
        return differences.length ? "Warning: Different " + differences.join(", ") + ". Clefs are not checked." :
            "Clefs and instruments are not checked for differences.";
    }
    
    function abortFailedSync(reason) {
        root.activeSessionCode = "";
        root.isHostSession = false;
        root.waitingForHostSnapshot = false;
        scoreTimer.stop();
        remoteCursorStatus.text = "Other collaborator: no selection reported"
        root.lastCursorPositionKey = "";
        sessionStatus.text = reason + " Fix your score and click Join again.";
        
        if (root.nodeSocketID !== -1) {
            api.websocket.send(root.nodeSocketID, JSON.stringify({ type: "LeaveSession" }));
        }
    }
    
    function fillRestGap(cursor, targetTick){
        var failSafe = 0;
        while (cursor.segment && cursor.tick < targetTick && failSafe < 256) {
            var gap = targetTick - cursor.tick;
            var restAdded = false;
            var prevTick = cursor.tick;
            
            for (var i = 0; i < root.tickSizes.length; i++){
                if (gap >= root.tickSizes[i]) {
                    cursor.setDuration(1, root.denoms[i]);
                    cursor.addRest();
                    restAdded = true;
                    break;
                }
            }
            if (!restAdded || cursor.tick <= prevTick) {
                return false;
            }
            failSafe++;
        }
        return cursor.tick === targetTick;
    }
    
    function ensureTupletAndSeek(cursor, chordData){
        var t = chordData.tuplet;
        if (t) {
            cursor.rewindToTick(t.startTick);
            if (cursor.tick < t.startTick && !root.fillRestGap(cursor, t.startTick)) {
                return false;
            }
            
            var existing = cursor.element ? cursor.element.tuplet : null;
            var matches = existing && existing.duration &&
                existing.actualNotes === t.actualNotes &&
                existing.normalNotes === t.normalNotes &&
                existing.duration.ticks === t.durationTicks;
            
            if (!matches){
                cursor.addTuplet(
                    fraction(t.actualNotes, t.normalNotes),
                    fraction(t.durationNum, t.durationDen)
                );
            }
            cursor.rewindToTick(chordData.tick);
            return cursor.tick === chordData.tick;
        }
        
        cursor.rewindToTick(chordData.tick);
        if(cursor.tick < chordData.tick) {
            return root.fillRestGap(cursor, chordData.tick);
        }
        return cursor.tick === chordData.tick;
    }

    function onMessageFromServer(msg) {
        var parsedMsg = JSON.parse(msg);
        if (parsedMsg.type === "Connected") {
            sessionStatus.text = "Connected to server.";
            return;
        }
        
        if (parsedMsg.type === "SessionLeft") {
            return
        }
        
        if (parsedMsg.type === "SessionCreated" || parsedMsg.type === "SessionJoined") {
            root.activeSessionCode = parsedMsg.sessionCode;
            root.scoreWarning = "";

            root.lastScoreSnapshot = root.takeScoreSnapshot();
            root.lastCursorPositionKey = "";
            if (parsedMsg.type === "SessionCreated") {
                root.isHostSession = true;
                root.waitingForHostSnapshot = false;
                sessionStatus.text = "Hosting: " + parsedMsg.sessionCode;
                root.pollCursorPosition();
                scoreTimer.start();
            } else {
                root.isHostSession = false;
                // Don't broadcast the joiner's existing score before initial sync.
                root.waitingForHostSnapshot = true;
                scoreTimer.stop();
                sessionStatus.text = "Joined: " + parsedMsg.sessionCode + " (waiting for host score)";
            }
            return;
        }

        if (parsedMsg.type === "RequestScoreSnapshot") {
            if (!curScore ||!root.isHostSession || !root.activeSessionCode || root.nodeSocketID === -1 ||
                !parsedMsg.targetClientId)
                return;
            var hostSnapshot = root.takeScoreSnapshot();
            // Send any local edits not yet detected by the timer.
            // They will be queued before the snapshot message.
            root.compareScoreSnapshots(root.lastScoreSnapshot, hostSnapshot);
            root.lastScoreSnapshot = hostSnapshot;
            
            api.websocket.send(root.nodeSocketID, JSON.stringify({
                type: "ScoreSnapshot",
                targetClientId: parsedMsg.targetClientId,
                snapshot: hostSnapshot,
                staffCount: curScore.nstaves,
                measureCount: curScore.nmeasures,
                scoreSettings: root.scoreSettings()
            }));
            console.log("Sent host score snapshot with " + Object.keys(hostSnapshot).length + " chord positions.");
            return;
        }

        if (parsedMsg.type === "ScoreSnapshot") {
            console.log("ScoreSnapshot received!");

            if (!root.waitingForHostSnapshot) {
                console.log("Ignoring snapshot: not waiting for host.");
                return;
            }

            if (!parsedMsg.snapshot || typeof parsedMsg.snapshot !== "object") {
                console.log("Invalid snapshot data.");
                root.abortFailedSync("Invalid snapshot data.")
                return;
            }

            root.scoreWarning = root.compareScoreSettings(parsedMsg.scoreSettings);
            var chordPositions = Object.keys(parsedMsg.snapshot).length;

            console.log("Host snapshot contains " + chordPositions + " chord positions.");
            console.log("Host staff count:", parsedMsg.staffCount);
            console.log("Client staff count:", curScore ? curScore.nstaves : "No score");

            if (!curScore || parsedMsg.staffCount !== curScore.nstaves) {
                console.log("Staff count mismatch or no score open.");
                root.abortFailedSync("Cannot sync: staff count mismatch.")
                return;
            }

            console.log("Starting applyHostSnapshot()...");

            root.lastSyncError = "Unknown error";

            var success = root.applyHostSnapshot(parsedMsg.snapshot, parsedMsg.measureCount);

            console.log("applyHostSnapshot result:", success);

            if (!success) {
                root.abortFailedSync("Initial sync failed: " + root.lastSyncError + ".");
                return;
            }

            root.lastScoreSnapshot = root.takeScoreSnapshot();
            root.waitingForHostSnapshot = false;

            // Keep the timer stopped until queued edits are replayed.
            sessionStatus.text = "Host notes synchronized (" + chordPositions + " chord positions).";

            api.websocket.send(root.nodeSocketID, JSON.stringify({
                type: "InitialSnapshotApplied"
            }));

            console.log("Initial score synchronization completed.");
            return;
        }
        
        if (parsedMsg.type === "InitialSyncComplete") {
            root.lastScoreSnapshot = root.takeScoreSnapshot();
            root.pollCursorPosition();
            scoreTimer.start();

            sessionStatus.text = "Score synchronized. Ready to collaborate.";
            return;
        }

        if (parsedMsg.type === "InitialSyncFailed") {
            root.activeSessionCode = "";
            root.scoreWarning = "";
            root.isHostSession = false;
            root.waitingForHostSnapshot = false;
            scoreTimer.stop();
            remoteCursorStatus.text = "Other collaborator: no selection reported";
            root.lastCursorPositionKey = "";

            sessionStatus.text = parsedMsg.message || "Initial synchronization failed.";
            return;
        }

        if (parsedMsg.type === "Error") {
            sessionStatus.text = parsedMsg.message || "An error occurred.";
            return;
        }

        if (parsedMsg.type === "SessionClosed") {
            root.activeSessionCode = "";
            root.scoreWarning = "";
            root.isHostSession = false;
            root.waitingForHostSnapshot = false;
            scoreTimer.stop();
            remoteCursorStatus.text = "Other collaborator: no selection reported";
            root.lastCursorPositionKey = "";
            sessionStatus.text = "Session closed.";
            return;
        }

        if (parsedMsg.type === "PeerJoined") {
            sessionStatus.text = "Another user joined.";
            return;
        }

        if (parsedMsg.type === "PeerLeft") {
            sessionStatus.text = "Another user left.";
            remoteCursorStatus.text = "Other collaborator: no selection reported";
            return;
        }
        if (parsedMsg.type === "CursorPosition") {
            var pos = parsedMsg.position;
            if (!pos) {
                remoteCursorStatus.text = "Other collaborator: selection cleared";
            } else {
                remoteCursorStatus.text = "Other collaborator: staff " + (pos.staff + 1) + ", tick " + pos.tick + (pos.pitch !== undefined ? ", MIDI pitch " + pos.pitch : "");
            }
            return;
        }
        if (parsedMsg.type === "ScoreOperation") {
            if (root.waitingForHostSnapshot || !curScore) return;
            if (parsedMsg.operation === "NoteSelectionChanged") return; // Prevent local cursor from snapping to the note when a remote user selects it

            isRemoteUpdate = true;
            curScore.startCmd();

            var cursor = curScore.newCursor();

            if (parsedMsg.operation === "ChordAdded" && parsedMsg.current) {
                var chordData = parsedMsg.current;
                cursor.track = (chordData.track !== undefined) ? chordData.track : 0;
                
                if (root.ensureTupletAndSeek(cursor, chordData)) {
                    cursor.setDuration(chordData.duration > 0 ? chordData.duration : 480, 1920);
                    for (var i = 0; i < chordData.pitches.length; i++){
                        if (i > 0) cursor.rewindToTick(chordData.tick);
                        cursor.addNote(chordData.pitches[i], i > 0);
                    }
                }
            } else if ((parsedMsg.operation === "PitchChanged" || parsedMsg.operation === "DurationChanged") && parsedMsg.current) {
                var newChord = parsedMsg.current;
                cursor.track = (newChord.track !== undefined) ? newChord.track : 0;
                
                if (root.ensureTupletAndSeek(cursor, newChord)) {
                    cursor.setDuration(newChord.duration > 0 ? newChord.duration : 480, 1920);
                    for (var j = 0; j < newChord.pitches.length; j++){
                        if (j > 0) cursor.rewindToTick(newChord.tick);
                        cursor.addNote(newChord.pitches[j], j > 0);
                    }
                }

            } else if (parsedMsg.operation === "ChordRemoved" && parsedMsg.previous) {
                var oldChord = parsedMsg.previous;
                cursor.track = (oldChord.track !== undefined) ? oldChord.track : 0;
                cursor.rewindToTick(oldChord.tick);
                
                cursor.setDuration(oldChord.duration > 0 ? oldChord.duration : 480, 1920);
                cursor.addRest();
            }

            curScore.endCmd();

            //root.lastNoteCount = root.countNotes();
            root.lastScoreSnapshot = root.takeScoreSnapshot();
            isRemoteUpdate = false;
        }
    }

    FileIO {
        id: outfile
        source: tempPath() + "/MuseScoreScript.log"
        onError: console.log(msg)
    }
    
    function takeScoreSnapshot() {
        var snapshot = {};
        if (!curScore)
            return snapshot;

        var totalTracks = curScore.nstaves * 4;
        for (var track = 0; track < totalTracks; track++) {
            var cursor = curScore.newCursor();
            cursor.track = track;
            cursor.rewind(0);
            
            var activeTuplet = null;
            var activeTupletStart = -1;
            var activeTupletEnd = -1;

            while (cursor.segment) {
                var element = cursor.element;
                var tupletInfo = null;
                
                if (element && element.tuplet) {
                    var t = element.tuplet;
                    var tDur = t.duration;
                    if (cursor.tick >= activeTupletEnd || activeTupletStart < 0) {
                        activeTupletStart = cursor.tick;
                        activeTupletEnd = cursor.tick + (tDur ? tDur.ticks : 0);
                        activeTuplet = {
                            startTick: activeTupletStart,
                            actualNotes: t.actualNotes,
                            normalNotes: t.normalNotes,
                            durationNum: tDur ? tDur.numerator : 1,
                            durationDen: tDur ? tDur.denominator : 4,
                            durationTicks: tDur ? tDur.ticks : 480
                        };
                    }
                    tupletInfo = activeTuplet;
                } else if (cursor.tick >= activeTupletEnd){
                    activeTuplet = null;
                    activeTupletStart = -1;
                    activeTupletEnd = -1;
                }
                
                if (element && element.type === Element.CHORD) {
                    var pitches = [];
                    for (var i = 0; i < element.notes.length; i++) {
                        pitches.push(element.notes[i].pitch);
                    }
                    pitches.sort(function (a, b) {
                        return a - b;
                    });

                    var duration = element.duration ? element.duration.ticks : -1;
                    var actualDuration = duration;
                    if (element.actualDuration && element.actualDuration.ticks > 0) {
                        actualDuration = element.actualDuration.ticks;
                    } else if (element.globalDuration && element.globalDuration.ticks > 0) {
                        actualDuration = element.globalDuration.ticks;
                    } else if (tupletInfo && tupletInfo.actualNotes > 0) {
                        actualDuration = Math.round(duration * tupletInfo.normalNotes / tupletInfo.actualNotes);
                    }
                    var key = track + ":" + cursor.tick;
                    snapshot[key] = {
                        track: track,
                        tick: cursor.tick,
                        pitches: pitches,
                        duration: duration,
                        actualDuration: actualDuration,
                        tuplet: tupletInfo
                    };
                }
                cursor.next();
            }
        }
        return snapshot;
    }

    function applyHostSnapshot(snapshot, hostMeasureCount) {
        root.lastSyncError = "Unknown error";

        if (!curScore || !snapshot || Array.isArray(snapshot)) {
            root.lastSyncError = "Missing score or invalid snapshot.";
            return false;
        }

        var keys = Object.keys(snapshot);
        var trackCount = curScore.nstaves * 4;
        var tracks = {};
        var commandStarted = false;

        for (var i = 0; i < keys.length; i++) {
            var key = keys[i];
            var chord = snapshot[key];

            if (!chord ||
                !Number.isInteger(chord.track) ||
                chord.track < 0 || chord.track >= trackCount ||
                !Number.isInteger(chord.tick) || chord.tick < 0 ||
                !Number.isInteger(chord.duration) || chord.duration <= 0 ||
                !Array.isArray(chord.pitches) || chord.pitches.length === 0 ||
                key !== chord.track + ":" + chord.tick) {
                root.lastSyncError = "Invalid chord at " + key;
                return false;
            }

            for (var p = 0; p < chord.pitches.length; p++) {
                if (!Number.isInteger(chord.pitches[p]) ||
                    chord.pitches[p] < 0 || chord.pitches[p] > 127) {
                    root.lastSyncError = "Invalid pitch at " + key;
                    return false;
                }
            }

            if (!tracks[chord.track])
                tracks[chord.track] = [];

            tracks[chord.track].push(chord);
        }

        for (var trackKey in tracks) {
            var chords = tracks[trackKey];
            chords.sort(function(a, b) {
                return a.tick - b.tick;
            });

            var endTick = 0;
            for (var j = 0; j < chords.length; j++) {
                if (chords[j].tick < endTick) {
                    root.lastSyncError = "Overlapping notes in track " + trackKey;
                    return false;
                }
                if (chords[j].tuplet) {
                    if (chords[j].tuplet.startTick % 30 !== 0) {
                        root.lastSyncError = "Unsupported tuplet at " +
                            trackKey + ":" + chords[j].tick;
                        return false;
                    }
                } else if (chords[j].tick % 30 !== 0 ||
                    chords[j].duration % 30 !== 0) {
                    root.lastSyncError = "Unsupported rhythm at " +
                        trackKey + ":" + chords[j].tick;
                    return false;
                }
                endTick = chords[j].tick + (chords[j].actualDuration || chords[j].duration);
            }
        }

        root.isRemoteUpdate = true;
        scoreTimer.stop();

        try {
            curScore.startCmd();
            commandStarted = true;
            
            if (Number.isInteger(hostMeasureCount) && hostMeasureCount > curScore.nmeasures) {
                curScore.appendMeasures(hostMeasureCount - curScore.nmeasures);
            }

            var existing = root.takeScoreSnapshot();
            var oldKeys = Object.keys(existing);
            oldKeys.sort(function(a, b) {
                return existing[b].track - existing[a].track ||
                    existing[b].tick - existing[a].tick;
            });

            for (var k = 0; k < oldKeys.length; k++) {
                var old = existing[oldKeys[k]];
                var clearCursor = curScore.newCursor();
                clearCursor.track = old.track;
                clearCursor.rewindToTick(old.tick);

                if (clearCursor.tick !== old.tick ||
                    !clearCursor.element ||
                    clearCursor.element.type !== Element.CHORD) {
                    throw new Error("Cannot clear " + oldKeys[k]);
                }

                clearCursor.setDuration(old.duration, 1920);
                clearCursor.addRest();
            }

            var trackNames = Object.keys(tracks).sort(function(a, b) {
                return Number(a) - Number(b);
            });

            for (var t = 0; t < trackNames.length; t++) {
                var trackNumber = Number(trackNames[t]);
                var notes = tracks[trackNames[t]];
                var cursor = curScore.newCursor();
                cursor.track = trackNumber;
                cursor.rewind(0);

                if (!cursor.segment || cursor.tick !== 0) {
                    throw new Error("Cannot start track " + trackNumber);
                }
                
                for (var n = 0; n < notes.length; n++) {
                    var data = notes[n];
                    if (!root.ensureTupletAndSeek(cursor, data)){
                        throw new Error("Cannot ensure tuplet for note at " + trackNumber + ":" + data.tick);
                    }
                    cursor.setDuration(data.duration, 1920);
                    cursor.addNote(data.pitches[0]);
                }
            }
            // Add other pitches after the rhythm is in place.
            for (var v = 0; v < keys.length; v++) {
                var hostChord = snapshot[keys[v]];
                if (hostChord.pitches.length < 2)
                    continue;

                var chordCursor = curScore.newCursor();
                chordCursor.track = hostChord.track;
                chordCursor.rewindToTick(hostChord.tick);

                if (chordCursor.tick !== hostChord.tick ||
                    !chordCursor.element ||
                    chordCursor.element.type !== Element.CHORD) {
                    throw new Error("Cannot find chord at " + keys[v]);
                }

                for (var q = 1; q < hostChord.pitches.length; q++) {
                    chordCursor.rewindToTick(hostChord.tick);
                    chordCursor.setDuration(hostChord.duration, 1920);
                    chordCursor.addNote(hostChord.pitches[q], true);
                }
            }

            curScore.endCmd();
            commandStarted = false;

            var result = root.takeScoreSnapshot();
            var resultKeys = Object.keys(result);

            if (resultKeys.length !== keys.length) {
                throw new Error("Expected " + keys.length +
                    " chords, found " + resultKeys.length);
            }

            for (var x = 0; x < keys.length; x++) {
                var expected = snapshot[keys[x]];
                var actual = result[keys[x]];

                if (!actual || actual.duration !== expected.duration ||
                    (expected.actualDuration && actual.actualDuration !== expected.actualDuration) ||
                    JSON.stringify(actual.pitches) !==
                    JSON.stringify(expected.pitches.slice().sort(function(a, b) {
                        return a - b;
                    }))) {
                    throw new Error("Notes differ at " + keys[x]);
                }
            }

            root.lastScoreSnapshot = result;
            return true;
        } catch (error) {
            root.lastSyncError = String(error);
            console.log("Initial sync failed: " + error);

            if (commandStarted) {
                try {
                    curScore.endCmd();
                } catch (ignored) {
                    console.log("Could not close score command.");
                }
            }
            return false;
        } finally {
            root.isRemoteUpdate = false;
        }
    }

    function sendDetectedChange(operation, previous, current) {
        console.log("Detected " + operation + ": " + JSON.stringify({
            previous: previous,
            current: current
        }));
        if (root.nodeSocketID !== -1) {
            api.websocket.send(root.nodeSocketID, JSON.stringify({
                type: "ScoreOperation",
                operation: operation,
                previous: previous || null,
                current: current || null
            }));
        }
    }

    function compareScoreSnapshots(previous, current) {
        var key;
        for (key in current) {
            if (!previous.hasOwnProperty(key)) {
                root.sendDetectedChange("ChordAdded", null, current[key]);
            } else {
                var oldChord = previous[key];
                var newChord = current[key];
                if (JSON.stringify(oldChord.pitches) !== JSON.stringify(newChord.pitches)) {
                    root.sendDetectedChange("PitchChanged", oldChord, newChord);
                }
                
                if (oldChord.duration !== newChord.duration ||
                    oldChord.actualDuration !== newChord.actualDuration ||
                    JSON.stringify(oldChord.tuplet || null) !== JSON.stringify(newChord.tuplet || null)) {
                    root.sendDetectedChange("DurationChanged", oldChord, newChord);
                }
            }
        }
        for (key in previous) {
            if (!current.hasOwnProperty(key)) {
                root.sendDetectedChange("ChordRemoved", previous[key], null);
            }
        }
    }

    // Read the visible GUI selection, not a separate traversal cursor.
    function getCursorPosition() {
        if (!curScore || !curScore.selection)
            return null;
        var selection = curScore.selection;
        if (selection.isRange && selection.startSegment) {
            return {
                kind: "range",
                tick: selection.startSegment.tick,
                staff: selection.startStaff
            };
        }
        if (!selection.elements || selection.elements.length === 0)
            return null;
        var el = selection.elements[0];
        if (!el)
            return null;
        var position = {
            kind: "element",
            tick: -1,
            staff: (el.track !== undefined && el.track >= 0) ? Math.floor(el.track / 4) : -1
        };
        var parent = el;
        for (var depth = 0; depth < 5 && parent; depth++) {
            if (parent.type === Element.SEGMENT && parent.tick !== undefined) {
                position.tick = parent.tick;
                break;
            }
            parent = parent.parent;
        }
        if (position.tick < 0 || position.staff < 0)
            return null;
        if (el.type === Element.NOTE)
            position.pitch = el.pitch;
        return position;
    }

    function pollCursorPosition() {
        if (!root.activeSessionCode || root.nodeSocketID === -1)
            return;
        var position = root.getCursorPosition();
        var signature = JSON.stringify(position);
        if (signature === root.lastCursorPositionKey)
            return;
        root.lastCursorPositionKey = signature;
        console.log("Cursor position: " + signature);
        api.websocket.send(root.nodeSocketID, JSON.stringify({
            type: "CursorPosition",
            position: position
        }));
    }

    Timer {
        id: scoreTimer
        interval: 1000
        repeat: true
        running: false

        onTriggered: {
            if (!curScore || root.isRemoteUpdate)
                return;

            root.pollCursorPosition();

            // Compare real score contents, not just the selected note.
            var currentSnapshot = root.takeScoreSnapshot();
            root.compareScoreSnapshots(root.lastScoreSnapshot, currentSnapshot);
            root.lastScoreSnapshot = currentSnapshot;
        }
    }

    onRun: {
        console.log("Run " + root.title);

        // Open the native built in websocket and capture the dynamic socket ID (sid)
        api.websocket.open(8080, function (sid) {
            console.log("Connected to Node Backend. Socket ID: " + sid);

            root.nodeSocketID = sid;

            //root.lastNoteCount = root.countNotes();
            root.lastScoreSnapshot = root.takeScoreSnapshot();

            api.websocket.onMessage(root.nodeSocketID, root.onMessageFromServer);
        });
    }
}
