let chosenFolder = null;
const $ = (id) => document.getElementById(id);

window.rtc.status().then(({ status, directory }) => {
    $("status").textContent = status;
    $("folder").textContent = "Default: " + directory;
});
window.rtc.onStatus((value) => { $("status").textContent = value; });

$("custom").addEventListener("click", async () => {
    const selected = await window.rtc.chooseDirectory();
    if (selected) {
        chosenFolder = selected;
        $("folder").textContent = "Selected: " + selected;
    }
});
$("install").addEventListener("click", async () => {
    const result = await window.rtc.install(chosenFolder);
    $("installResult").textContent = result.message;
    $("installResult").style.color = result.ok ? "#b7edcf" : "#ffbdad";
});
$("start").addEventListener("click", async () => {
    $("status").textContent = await window.rtc.start();
});
$("stop").addEventListener("click", async () => {
    $("status").textContent = await window.rtc.stop();
});
