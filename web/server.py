import json
import os
import socket
import sys
import threading
import time
import urllib.request
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, unquote, urlparse

import core
import db
import exports
import pdf_export

APP_NAME = "FormaWeb"
DEFAULT_PORT = 8765


def resource_dir() -> Path:
    base = getattr(sys, "_MEIPASS", None)
    return Path(base) if base else Path(__file__).resolve().parent


WEB_DIR = resource_dir() / "web"

CONTENT_TYPES = {
    ".html": "text/html; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".js": "application/javascript; charset=utf-8",
    ".mjs": "text/javascript; charset=utf-8",
    ".json": "application/json; charset=utf-8",
    ".wasm": "application/wasm",
    ".onnx": "application/octet-stream",
    ".svg": "image/svg+xml",
    ".png": "image/png",
    ".ico": "image/x-icon",
    ".woff2": "font/woff2",
}

LOCAL_HOSTS = {"127.0.0.1", "localhost", "::1"}


def _host_name(value):
    """Hostname from a Host/Origin header value, without port or brackets."""
    if not value:
        return ""
    value = value.strip().lower()
    if "://" in value:
        value = value.split("://", 1)[1]
    value = value.split("/", 1)[0]
    if value.startswith("["):
        return value[1:].split("]", 1)[0]
    return value.rsplit(":", 1)[0] if value.count(":") == 1 else value


def is_local_request(headers) -> bool:
    """Reject DNS-rebinding / cross-site calls to the local API.

    The server only listens on 127.0.0.1, but a web page could still try to
    reach it (or a hostile DNS name could resolve to 127.0.0.1). Require a
    local Host header, and when the browser sends Origin / Sec-Fetch-Site,
    require those to be local / same-origin too.
    """
    host = _host_name(headers.get("Host"))
    if host not in LOCAL_HOSTS:
        return False
    origin = headers.get("Origin")
    if origin and _host_name(origin) not in LOCAL_HOSTS:
        return False
    fetch_site = (headers.get("Sec-Fetch-Site") or "").strip().lower()
    if fetch_site in ("cross-site", "same-site"):
        return False
    return True


SECURITY_HEADERS = {
    "X-Content-Type-Options": "nosniff",
    "Referrer-Policy": "no-referrer",
    "X-Frame-Options": "DENY",
    "Content-Security-Policy": "default-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; script-src 'self' 'wasm-unsafe-eval'; connect-src 'self'; base-uri 'none'; form-action 'none'",
}


class Handler(BaseHTTPRequestHandler):
    server_version = "FormaWeb"
    sys_version = ""
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        pass

    # MARK: Risposte

    def _send_bytes(self, status, data: bytes, content_type: str, extra_headers=None):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        for key, value in SECURITY_HEADERS.items():
            self.send_header(key, value)
        if extra_headers:
            for key, value in extra_headers.items():
                self.send_header(key, value)
        self.end_headers()
        try:
            self.wfile.write(data)
        except (BrokenPipeError, ConnectionResetError):
            pass

    def _send_json(self, status, payload):
        self._send_bytes(status, json.dumps(payload, ensure_ascii=False).encode("utf-8"), "application/json; charset=utf-8")

    def _error_json(self, status, message):
        self._send_json(status, {"ok": False, "error": message})

    def _read_body(self, max_bytes=5 * 1024 * 1024) -> bytes:
        length = self.headers.get("Content-Length")
        if not length:
            return b""
        try:
            size = int(length)
        except ValueError:
            raise core.ActionError("Content-Length non valido.")
        if size < 0 or size > max_bytes:
            raise core.ActionError("File o richiesta troppo grande.")
        data = bytearray()
        remaining = size
        while remaining > 0:
            chunk = self.rfile.read(min(remaining, 65536))
            if not chunk:
                raise core.ActionError("Richiesta incompleta.")
            data.extend(chunk)
            remaining -= len(chunk)
        return bytes(data)

    # MARK: GET

    def do_GET(self):
        if not is_local_request(self.headers):
            self._error_json(403, "Richiesta non locale rifiutata.")
            return
        parsed = urlparse(self.path)
        path = unquote(parsed.path)
        if path == "/api/ping":
            self._send_json(200, {"ok": True, "app": APP_NAME, "version": "1.6.0"})
            return
        if path == "/api/bootstrap":
            conn = None
            try:
                conn = db.get_conn()
                self._send_json(200, core.snapshot(conn))
            except Exception as exc:
                self._error_json(500, "Impossibile leggere i dati locali.")
            finally:
                if conn is not None:
                    conn.close()
            return
        if path == "/api/export":
            self._handle_export(parse_qs(parsed.query))
            return
        self._serve_static(path)

    def _handle_export(self, query):
        fmt = (query.get("format") or ["pdf"])[0].lower()
        content = (query.get("content") or ["complete"])[0]
        if content not in exports.EXPORT_CONTENT_LABELS:
            self._error_json(400, "Contenuto di esportazione non valido.")
            return
        conn = None
        try:
            conn = db.get_conn()
            if fmt == "json":
                filename, mime, data = exports.export_json(conn)
            elif fmt == "csv":
                filename, mime, data = exports.export_csv(conn, content)
            elif fmt == "pdf":
                filename, mime, data = pdf_export.export_pdf(conn, content)
            else:
                self._error_json(400, "Formato di esportazione non valido.")
                return
            inline = (query.get("inline") or ["0"])[0] == "1"
            if inline:
                # Usato dal download via fetch: evita che il browser apra il visualizzatore PDF/ZIP.
                self._send_bytes(200, data, "application/octet-stream", {"X-Filename": filename})
            else:
                self._send_bytes(200, data, mime, {"Content-Disposition": f'attachment; filename="{filename}"'})
        except core.ActionError as exc:
            self._error_json(400, str(exc))
        except Exception as exc:
            self._error_json(500, "Impossibile generare l'esportazione.")
        finally:
            if conn is not None:
                conn.close()

    def _serve_static(self, path):
        rel = "index.html" if path in ("", "/") else path.lstrip("/")
        if rel == "favicon.ico" and not (WEB_DIR / "favicon.ico").exists():
            self._send_bytes(204, b"", "image/x-icon")
            return
        try:
            base = WEB_DIR.resolve()
            target = (WEB_DIR / rel).resolve()
            if not target.is_relative_to(base) or not target.is_file():
                self._send_bytes(404, b"Not found", "text/plain; charset=utf-8")
                return
            mime = CONTENT_TYPES.get(target.suffix.lower(), "application/octet-stream")
            self._send_bytes(200, target.read_bytes(), mime)
        except OSError:
            self._send_bytes(404, b"Not found", "text/plain; charset=utf-8")

    # MARK: POST

    def do_POST(self):
        if not is_local_request(self.headers):
            self._error_json(403, "Richiesta non locale rifiutata.")
            return
        parsed = urlparse(self.path)
        path = unquote(parsed.path)
        if path == "/api/action":
            self._handle_action()
            return
        if path == "/api/import":
            self._handle_import()
            return
        if path == "/api/shutdown":
            self._handle_shutdown()
            return
        self._error_json(404, "Endpoint non trovato.")

    def _handle_shutdown(self):
        self._send_json(200, {"ok": True})
        # Risponde prima di arrestare il server, così il browser riceve la conferma.
        threading.Timer(0.25, self.server.shutdown).start()

    def _handle_action(self):
        conn = None
        try:
            raw = self._read_body(max_bytes=64 * 1024 * 1024)
            body = json.loads(raw.decode("utf-8")) if raw else {}
            action_type = body.get("type")
            payload = body.get("payload") or {}
            if not isinstance(action_type, str) or not action_type:
                raise core.ActionError("Azione mancante.")
            conn = db.get_conn()
            result = core.handle_action(conn, action_type, payload)
            self._send_json(200, {"ok": True, "result": result})
        except core.ActionError as exc:
            self._error_json(400, str(exc))
        except json.JSONDecodeError:
            self._error_json(400, "Richiesta non valida.")
        except Exception as exc:
            self._error_json(500, "Errore imprevisto.")
        finally:
            if conn is not None:
                conn.close()

    def _handle_import(self):
        conn = None
        try:
            raw = self._read_body(max_bytes=150 * 1024 * 1024)
            conn = db.get_conn()
            result = exports.import_backup(conn, raw)
            self._send_json(200, {"ok": True, "result": result})
        except core.ActionError as exc:
            self._error_json(400, str(exc))
        except Exception as exc:
            self._error_json(500, "Importazione non riuscita.")
        finally:
            if conn is not None:
                conn.close()


class FormaHTTPServer(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True


def ping_existing(port=DEFAULT_PORT) -> bool:
    try:
        with urllib.request.urlopen(f"http://127.0.0.1:{port}/api/ping", timeout=0.8) as response:
            data = json.loads(response.read().decode("utf-8"))
            return data.get("app") == APP_NAME
    except Exception:
        return False


def find_free_port(start=DEFAULT_PORT, attempts=30) -> int:
    for port in range(start, start + attempts):
        sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        try:
            sock.bind(("127.0.0.1", port))
            return port
        except OSError:
            continue
        finally:
            sock.close()
    raise RuntimeError("Nessuna porta locale disponibile per avviare FormaWeb.")


def show_error(message: str):
    try:
        log_path = db.data_dir() / "formaweb_error.log"
        with open(log_path, "a", encoding="utf-8") as handle:
            handle.write(f"[{time.strftime('%Y-%m-%d %H:%M:%S')}] {message}\n")
    except Exception:
        pass
    if sys.platform == "win32":
        try:
            import ctypes
            ctypes.windll.user32.MessageBoxW(0, message, "FormaWeb", 0x10)
        except Exception:
            pass


def main():
    try:
        db.init_db()
        base_port = int(os.environ.get("FORMAWEB_PORT", str(DEFAULT_PORT)))
        if ping_existing(base_port):
            webbrowser.open(f"http://127.0.0.1:{base_port}/")
            return
        httpd = None
        port = base_port
        for candidate in range(base_port, base_port + 30):
            try:
                httpd = FormaHTTPServer(("127.0.0.1", candidate), Handler)
                port = candidate
                break
            except OSError:
                continue
        if httpd is None:
            raise RuntimeError("Nessuna porta locale disponibile per avviare FormaWeb.")
        url = f"http://127.0.0.1:{port}/"
        if not os.environ.get("FORMAWEB_NO_BROWSER"):
            threading.Timer(0.6, lambda: webbrowser.open(url)).start()
        try:
            httpd.serve_forever(poll_interval=0.5)
        except KeyboardInterrupt:
            pass
        finally:
            httpd.server_close()
    except Exception as exc:
        show_error(f"Impossibile avviare FormaWeb: {exc}")


if __name__ == "__main__":
    main()
