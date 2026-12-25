import json
import os
import socket
import subprocess
import sys
import time

browser, profile, private = sys.argv[1:]
name = "{446900e4-71c2-419f-a6a7-df9c091e268b}"
settings = {
    "global_theming_selection": "dark",
    "global_environment_environment": {
        "region": "Self-hosted",
        "urls": {"base": "https://vaultwarden.hcg-leo.duckdns.org"},
    },
}
if os.path.exists(private):
    with open(private, encoding="utf-8") as file:
        user = json.load(file)["user"]
    settings[f"user_{user}_vaultTimeoutSettings_vaultTimeout"] = "never"
    settings[f"user_{user}_vaultTimeoutSettings_vaultTimeoutAction"] = "lock"

script = """
const [name, settings, done] = arguments;
(async () => {
  const { ExtensionStorageIDB } = ChromeUtils.importESModule("resource://gre/modules/ExtensionStorageIDB.sys.mjs");
  const ready = () => WebExtensionPolicy.getByID(name)?.extension;
  for (let tries = 0; !ready(); tries++) {
    if (tries > 90) throw new Error("bitwarden did not install");
    await new Promise(next => setTimeout(next, 1000));
  }
  const storage = await ExtensionStorageIDB.open(ExtensionStorageIDB.getStoragePrincipal(ready()), false);
  const old = await storage.get(Object.keys(settings));
  await storage.set(Object.fromEntries(Object.entries(settings).filter(([key]) => !(key in old))));
})().then(() => done(""), error => done(`${error}`));
"""


def read():
    size = b""
    while not size.endswith(b":"):
        size += link.recv(1)
    text = b""
    while len(text) < int(size[:-1]):
        text += link.recv(int(size[:-1]) - len(text))
    return json.loads(text)


def call(command, **options):
    text = json.dumps([0, 1, command, options]).encode()
    link.sendall(b"%d:%s" % (len(text), text))
    error, reply = read()[2:]
    if error:
        raise SystemExit(error["message"])
    return reply


process = subprocess.Popen(
    [browser, "--headless", "--marionette", "--remote-allow-system-access", "--profile", profile, "about:blank"],
    env=os.environ | {"MOZ_REMOTE_ALLOW_SYSTEM_ACCESS": "1"},
    stdout=subprocess.DEVNULL,
    stderr=subprocess.DEVNULL,
)
try:
    for _ in range(60):
        try:
            link = socket.create_connection(("127.0.0.1", 2828), 2)
            break
        except OSError:
            time.sleep(0.5)
    else:
        raise SystemExit("librewolf did not start")
    link.settimeout(120)
    read()
    call("WebDriver:NewSession")
    call("WebDriver:SetTimeouts", script=100000)
    call("Marionette:SetContext", value="chrome")
    problem = call("WebDriver:ExecuteAsyncScript", script=script, args=[name, settings])["value"]
    call("Marionette:Quit", flags=["eForceQuit"])
    process.wait(30)
    if problem:
        raise SystemExit(problem)
finally:
    if process.poll() is None:
        subprocess.run(["taskkill", "/F", "/T", "/PID", str(process.pid)], capture_output=True)
