"""Asks the running Chrome to do things. Only root can: `defaults` shuts everyone else out before Chrome starts."""
import base64, http.client, json, os, socket, struct, time

PORT = 7028
EXTENSION = "mbclboonojecofnkhbahjnebadcojfgn"


class Chrome:
    def __init__(self):
        c = http.client.HTTPConnection("127.0.0.1", PORT, timeout=10)
        c.request("GET", "/json/version")
        path = "/" + json.load(c.getresponse())["webSocketDebuggerUrl"].split("/", 3)[3]
        self.s = socket.create_connection(("127.0.0.1", PORT), timeout=60)
        key = base64.b64encode(os.urandom(16)).decode()
        self.s.sendall(f"GET {path} HTTP/1.1\r\nHost: 127.0.0.1:{PORT}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n".encode())
        self.f = self.s.makefile("rb")
        if b" 101 " not in self.f.readline():
            raise OSError("Chrome didn't answer")
        while self.f.readline().strip():
            pass
        self.n = 0

    def message(self):
        data = b""
        while True:
            a, b = self.f.read(2)
            size = b & 127
            if size > 125:
                size, = struct.unpack(*((">H", self.f.read(2)) if size == 126 else (">Q", self.f.read(8))))
            data += self.f.read(size)
            if a & 15 == 8:
                raise OSError("Chrome hung up")
            if a & 128:
                return data

    def __call__(self, method, page=None, **params):
        self.n += 1
        data = json.dumps({"id": self.n, "method": method, "params": params} | ({"sessionId": page} if page else {})).encode()
        size = bytes([128 | len(data)]) if len(data) < 126 else b"\xfe" + struct.pack(">H", len(data))    # up to 64 KB
        self.s.sendall(b"\x81" + size + b"\0\0\0\0" + data)       # masked with zeros
        while True:
            m = json.loads(self.message())
            if m.get("id") == self.n:
                if "error" in m:
                    raise OSError(m["error"].get("message", "Chrome refused"))
                return m["result"]


def add_app(url, name):
    """Add a Linux app to the launcher. Its page has to have been seen in a window for Chrome to know its icon."""
    c = Chrome()
    target = c("Target.createTarget", url="about:blank", newWindow=True, background=True, windowState="minimized")["targetId"]
    try:
        page = c("Target.attachToTarget", targetId=target, flatten=True)["sessionId"]
        c("Network.enable", page=page)
        c("Network.setExtraHTTPHeaders", page=page, headers={"X-Foxbat-Add": "1"})
        c("Page.navigate", page=page, url=url)
        time.sleep(2)
        c("Page.navigate", page=page, url=f"chrome-extension://{EXTENSION}/page.html")
        time.sleep(1)
        r = c("Runtime.evaluate", page=page, awaitPromise=True, returnByValue=True, userGesture=True,
              expression=f"chrome.management.generateAppForLink({json.dumps(url)}, {json.dumps(name)}).then(a => a.id)")
        if "exceptionDetails" in r:
            raise OSError("Chrome couldn't add " + name)
    finally:
        c("Target.closeTarget", targetId=target)
