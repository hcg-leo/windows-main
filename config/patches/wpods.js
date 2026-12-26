const app = chrome.webview;
let last = 0;
app.addEventListener("message", ({ data }) => {
  if (data.type === "osd") {
    last = data.seq;
    app.postMessage({ type: "osdSize", width: 1, height: 1 });
  } else if (data.type === "osdPlaced") {
    app.postMessage({ type: "osdReady" });
    app.postMessage({ type: "osdHidden", value: last });
  }
});
app.postMessage({ type: "ready", page: "osd" });
