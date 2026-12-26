const host = chrome.webview;
let last = "";
host.addEventListener("message", ({ data }) => {
  const { offers } = typeof data === "string" ? JSON.parse(data) : data;
  if (!offers) return;
  const pods = offers[0]?.batteries;
  const value = pods ? [pods.left, pods.right, pods.case].map((part) => part?.pct ?? -1).join(" ") : "";
  if (value && value !== last) host.postMessage({ type: "battery", value });
  last = value;
});
host.postMessage({ type: "ready", page: "popup" });
