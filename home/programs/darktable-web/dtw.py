#!/usr/bin/env python3
"""dtw - check darktable-web projects out of the server (apollo), edit them in the local darktable, push them back.

Everything is non-destructive: the server never overwrites a version (every pushed XMP becomes a NEW version) and this
client never overwrites a locally modified XMP (unless --force, and then the old one is backed up first).
Standard library only.

Local layout:  <library>/<name>__<pid>/   image files (<stem>_<vid6>.<ext>), their .xmp sidecars and .dtw.json (state)
Config:        $XDG_CONFIG_HOME/dtw/config.json  (servers, library, darktable paths; written by home-manager)
Token:         $XDG_CONFIG_HOME/dtw/token        (mode 600; `dtw login`)
"""
import argparse, base64, getpass, hashlib, io, json, os, re, shutil, sqlite3, subprocess, sys, tempfile, time, uuid, zipfile
import http.client, socket, urllib.error, urllib.parse, urllib.request

# Network hiccups worth waiting out (e.g. the server's container being rebuilt): ~2 min in total.
TRANSIENT = (urllib.error.URLError, ConnectionError, TimeoutError, socket.timeout, http.client.HTTPException)
RETRY_WAITS = (2, 5, 10, 20, 30, 45)
import xml.etree.ElementTree as ET

HOME = os.path.expanduser("~")
CONF_DIR = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config"), "dtw")
DATA_DIR = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.join(HOME, ".local", "share"), "darktable-web")
CACHE_DIR = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.join(HOME, ".cache"), "dtw")
DT_CONF = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config"), "darktable")
STATE = ".dtw.json"
DEFAULTS = {
    "servers": ["http://apollo.hippo-pentatonic.ts.net:8110"],   # Tailscale only: plain HTTP + Bearer token
    "library": os.path.join(HOME, "Pictures", "darktable-web"),
    "luts": os.path.join(DATA_DIR, "luts"),
    "darktable": "darktable",
    "darktable_cli": "darktable-cli",
    "token_file": os.path.join(CONF_DIR, "token"),
    "timeout": 4,
}
RC_KEYS = {  # darktablerc keys `dtw configure` keeps set (only written when absent or different)
    "write_sidecar_files": "after edit",
    "run_crawler_on_start": "TRUE",
}
LUT_KEY = "plugins/darkroom/lut3d/def_path"
LUARC_LINE = 'pcall(require, "dtweb")   -- darktable-web (dtw); pcall: a missing module never breaks darktable'
LUARC_OLD = 'require "dtweb"'
PID_RE = re.compile(r"^[0-9a-f]{12}$")
VID_RE = re.compile(r"^(?:[0-9a-f]{12}|orig)$")
NAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,150}$")


def safe_name(n, what="nombre"):
    """A file name that came from the server: one plain path component, nothing that could leave the project folder or
    collide with our own files."""
    if not isinstance(n, str) or not NAME_RE.match(n) or ".." in n or n.endswith((".xmp", ".part", ".json", ".tmp")) or ".dtw-bak-" in n:
        raise RuntimeError(f"el servidor envió un {what} de archivo no válido: {n!r}")
    return n


def check_pid(pid):
    if not PID_RE.match(pid or ""):
        die(f"pid no válido: {pid!r} (12 caracteres hexadecimales)")
    return pid


def die(msg, code=1):
    print("dtw: " + msg, file=sys.stderr)
    sys.exit(code)


JSON_MODE = False


def info(msg):
    print(msg, flush=True, file=sys.stderr if JSON_MODE else sys.stdout)


# ---------------------------------------------------------------- config / HTTP
def config():
    cfg = dict(DEFAULTS)
    for fn in (os.path.join(CONF_DIR, "config.json"), os.path.join(CONF_DIR, "config.local.json")):
        try:
            with open(fn) as f:
                cfg.update(json.load(f))
        except FileNotFoundError:
            pass
        except ValueError as e:
            die(f"{fn}: {e}")
    if os.environ.get("DTW_SERVER"):
        cfg["servers"] = [os.environ["DTW_SERVER"]]
    if os.environ.get("DTW_LIBRARY"):
        cfg["library"] = os.environ["DTW_LIBRARY"]
    return cfg


def read_token(cfg):
    if os.environ.get("DTW_TOKEN"):
        return os.environ["DTW_TOKEN"].strip()
    try:
        with open(cfg["token_file"]) as f:
            return f.read().strip()
    except OSError:
        die("no hay token: crea un equipo en la web (Ajustes → Equipos de edición) y ejecuta `dtw login`")


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *a, **kw):        # never follow a redirect: it would carry the Bearer token elsewhere
        return None


urllib.request.install_opener(urllib.request.build_opener(_NoRedirect))


class Server:
    def __init__(self, cfg, base=None):
        self.cfg, self.token = cfg, read_token(cfg)
        self.base = base or self._pick()

    def _req(self, base, path, method="GET", body=None, headers=None, timeout=None):
        h = {"Authorization": "Bearer " + self.token, **(headers or {})}
        data = None
        if isinstance(body, (dict, list)):
            data, h["Content-Type"] = json.dumps(body).encode(), "application/json"
        elif body is not None:
            data = body
        return urllib.request.Request(base.rstrip("/") + path, data=data, method=method, headers=h)

    def _pick(self):
        errs = []
        for base in self.cfg["servers"]:
            try:
                with urllib.request.urlopen(self._req(base, "/api/remote/ping"), timeout=self.cfg["timeout"]) as r:
                    self.ping = json.loads(r.read())
                    return base
            except urllib.error.HTTPError as e:
                if e.code == 401:
                    die(f"{base}: token rechazado (¿revocado? repite `dtw login`)")
                errs.append(f"{base}: HTTP {e.code}")
            except Exception as e:
                errs.append(f"{base}: {getattr(e, 'reason', e)}")
        die("ningún servidor responde:\n  " + "\n  ".join(errs))

    def call(self, path, method="GET", body=None, raw=False, headers=None, timeout=600):
        waits = list(RETRY_WAITS) if method == "GET" else []     # only idempotent requests are retried
        while True:
            try:
                return self._call(path, method, body, raw, headers, timeout)
            except RuntimeError as e:
                if not waits or not getattr(e, "transient", False):
                    raise
                w = waits.pop(0)
                info(f"  {e}; reintento en {w} s…")
                time.sleep(w)

    def _call(self, path, method, body, raw, headers, timeout):
        try:
            with urllib.request.urlopen(self._req(self.base, path, method, body, headers), timeout=timeout) as r:
                data = r.read()
                return data if raw else json.loads(data)
        except urllib.error.HTTPError as e:
            msg = e.read().decode(errors="replace")
            try:
                msg = json.loads(msg).get("error", msg)
            except ValueError:
                pass
            err = RuntimeError(f"servidor: {msg} (HTTP {e.code})")
            err.code, err.transient = e.code, e.code in (502, 503, 504)
            raise err
        except TRANSIENT as e:
            err = RuntimeError(f"servidor: {getattr(e, 'reason', e)}")
            err.code, err.transient = None, True
            raise err

    def download(self, path, dst, size, sha, quiet=False):
        """Resumable download to dst (verified against sha256, atomically renamed). Never touches dst until verified."""
        part = dst + ".part"
        if os.path.islink(part):
            os.remove(part)
        have = os.path.getsize(part) if os.path.exists(part) else 0
        if have > size:
            os.remove(part)
            have = 0
        for attempt in (0, 1):
            waits = list(RETRY_WAITS)
            while have < size or size == 0:
                hdr = {"Range": f"bytes={have}-"} if have else {}
                try:
                    with urllib.request.urlopen(self._req(self.base, path, headers=hdr), timeout=60) as r:
                        if have and (r.status != 206 or not (r.headers.get("Content-Range") or "").startswith(f"bytes {have}-")):
                            have = 0                     # server ignored (or mangled) the Range: start over
                        left = size - have
                        with open(part, "ab" if have else "wb") as f:
                            while left > 0:
                                chunk = r.read(min(1 << 20, left))
                                if not chunk:
                                    break
                                f.write(chunk)
                                left -= len(chunk)
                    if left > 0 and size:
                        raise ConnectionError("la conexión se cortó a mitad de descarga")
                    break
                except urllib.error.HTTPError as e:
                    if e.code == 416:
                        break
                    if e.code not in (502, 503, 504) or not waits:
                        raise RuntimeError(f"descarga {path}: HTTP {e.code}")
                    err = f"HTTP {e.code}"
                except TRANSIENT as e:                   # server restarting, Wi-Fi blip…: wait and resume
                    if not waits:
                        raise RuntimeError(f"descarga {path}: {getattr(e, 'reason', e)} (tras varios reintentos)")
                    err = getattr(e, "reason", e)
                w = waits.pop(0)
                if not quiet:
                    info(f"  conexión interrumpida ({err}); reintento en {w} s…")
                time.sleep(w)
                have = os.path.getsize(part) if os.path.exists(part) else 0
                if size == 0:
                    have = 0
            if sha256_file(part) == sha:
                os.replace(part, dst)
                return
            os.remove(part)                              # corrupt: retry once from scratch
            have = 0
        raise RuntimeError(f"descarga {path}: la suma sha256 no coincide")


# ---------------------------------------------------------------- local helpers
def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def write_atomic(path, data, mode=None):
    tmp = f"{path}.tmp{os.getpid()}"
    with open(tmp, "wb") as f:
        f.write(data if isinstance(data, bytes) else data.encode())
    if mode is not None:
        os.chmod(tmp, mode)
    os.replace(tmp, path)


def safe(s):
    return re.sub(r"[^A-Za-z0-9_-]+", "_", os.path.splitext(s or "foto")[0]).strip("_")[:40] or "foto"


def project_dir(cfg, pid, name):
    lib = cfg["library"]
    for d in (os.listdir(lib) if os.path.isdir(lib) else []):
        if d.endswith("__" + pid):
            return os.path.join(lib, d)
    return os.path.join(lib, f"{safe(name)}__{pid}")


def load_state(d):
    try:
        with open(os.path.join(d, STATE)) as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def save_state(d, st):
    write_atomic(os.path.join(d, STATE), json.dumps(st, indent=1, ensure_ascii=False))


def projects_local(cfg):
    lib = cfg["library"]
    out = []
    for n in sorted(os.listdir(lib)) if os.path.isdir(lib) else []:
        d = os.path.join(lib, n)
        st = load_state(d)
        if st:
            out.append((d, st))
    return out


def has_history(path):
    try:
        with open(path, errors="replace") as f:
            txt = f.read()
    except OSError:
        return False
    m = re.search(r'darktable:history_end="(\d+)"', txt)
    return bool(m and int(m.group(1)) > 0)


def hist_key(path_or_bytes):
    """What an XMP *means* (history items + history_end), independent of how darktable re-serialised the file."""
    try:
        txt = path_or_bytes.decode(errors="replace") if isinstance(path_or_bytes, bytes) else open(path_or_bytes, errors="replace").read()
    except OSError:
        return None
    m = re.search(r"<darktable:history>(.*?)</darktable:history>", txt, re.S)
    he = re.search(r'darktable:history_end="(\d+)"', txt)
    items = []
    for li in re.findall(r"<rdf:li\b.*?/>", m.group(1), re.S) if m else []:
        at = dict(re.findall(r'darktable:(\w+)="([^"]*)"', li))
        items.append("|".join(at.get(k, "") for k in ("operation", "enabled", "modversion", "params", "blendop_params", "multi_priority", "multi_name")))
    return hashlib.sha256(("\n".join(items) + "#" + (he.group(1) if he else "")).encode()).hexdigest()


def _alive(pid):
    try:
        os.kill(pid, 0)
        return True
    except ProcessLookupError:
        return False
    except PermissionError:
        return True


def dt_running():
    """Is a darktable GUI using our config dir? Its lock files hold the PID (darktable removes them on exit); plus a /proc
    scan, because on NixOS the process is the wrapper target `.darktable-wrapped` (comm `.darktable-wrap`), so
    `pgrep -x darktable` never matches."""
    for lk in ("data.db.lock", "library.db.lock"):
        try:
            with open(os.path.join(DT_CONF, lk)) as f:
                pid = int((f.read().strip() or "0").split()[0])
            if pid > 0 and pid != os.getpid() and _alive(pid):
                return True
        except (OSError, ValueError, IndexError):
            pass
    me = os.getuid()
    for d in os.listdir("/proc") if os.path.isdir("/proc") else []:
        if not d.isdigit():
            continue
        try:
            if os.stat(f"/proc/{d}").st_uid != me:
                continue
            with open(f"/proc/{d}/comm") as f:
                comm = f.read().strip()
        except OSError:
            continue
        if comm in ("darktable", ".darktable-wrap", ".darktable-wrapped"):
            return True
    return False


def local_dt_version(cfg):
    try:
        out = subprocess.run([cfg["darktable_cli"], "--version"], capture_output=True, text=True, timeout=30).stdout
        m = re.search(r"darktable\s+(\d+\.\d+\.\d+)", out)
        return m.group(1) if m else None
    except Exception:
        return None


def mm(v):
    return tuple(int(x) for x in v.split(".")[:2]) if v else None


def stamp():
    return time.strftime("%Y%m%d-%H%M%S")


def bak_name(path):
    """A backup name that does not exist yet (two backups in the same second must not overwrite each other)."""
    base = f"{path}.dtw-bak-{stamp()}"
    cand, n = base, 1
    while os.path.lexists(cand):
        cand, n = f"{base}-{n}", n + 1
    return cand


# ---------------------------------------------------------------- list
def cmd_list(a, cfg):
    srv = Server(cfg)
    ps = srv.call("/api/remote/projects")
    if a.json:
        print(json.dumps(ps, ensure_ascii=False))
        return
    if a.tsv:                                   # pid <TAB> name <TAB> locked-by (for the Lua plugin)
        for p in ps:
            print(f"{p['pid']}\t{re.sub(r'[\t\r\n]', ' ', str(p['name']))}\t{re.sub(r'[^a-z0-9_-]', '', str((p.get('lock') or {}).get('device', '')))}")
        return
    for p in ps:
        lk = p.get("lock")
        lock = f"  [en edición en {lk['device']} desde {time.strftime('%H:%M', time.localtime(lk['since']))}]" if lk else ""
        print(f"{p['pid']}  {p['name'][:40]:40}  {p['versions']:3} versiones  {time.strftime('%Y-%m-%d', time.localtime(p['updated']))}{lock}")


# ---------------------------------------------------------------- pull
def pick_versions(m, a):
    done = [v for v in m["version_list"] if v["status"] == "done"]
    if a.orig:
        return ["orig"]
    if a.vid:
        known = {v["id"] for v in m["version_list"]} | {"orig"}
        for v in a.vid:
            if v not in known:
                die(f"versión desconocida: {v}")
        return a.vid
    if a.all:
        return [v["id"] for v in done] or ["orig"]
    return [max(done, key=lambda v: v["created"])["id"]] if done else ["orig"]


def xmp_unsafe(data):
    """Reason string when a pulled XMP would crash/misrender darktable, else None: a history with a module instance
    (multi_priority > 0) needs iop_order_version="0" and an iop_order_list that places it; older servers did not
    write one ("cannot get iop-order for X instance N", and the desktop darktable can segfault)."""
    t = data.decode("utf-8", "replace") if isinstance(data, bytes) else data
    m = re.search(r"<darktable:history>\s*<rdf:Seq>(.*?)</rdf:Seq>", t, re.S)
    he = re.search(r'darktable:history_end="(\d+)"', t)
    if not m:
        return None
    lis = re.findall(r"<rdf:li\b.*?/>", m.group(1), re.S)[:int(he.group(1)) if he else None]
    multi = [re.search(r'darktable:operation="([^"]*)"', x).group(1) for x in lis
             if re.search(r'darktable:multi_priority="[1-9]\d*"', x) and re.search(r'darktable:operation="([^"]*)"', x)]
    if not multi:
        return None
    ov = re.search(r'darktable:iop_order_version="(\d+)"', t)
    ol = re.search(r'darktable:iop_order_list="([^"]+)"', t)
    if ov and ov.group(1) == "0" and ol:
        toks = ol.group(1).split(",")
        listed = {(toks[i], toks[i + 1]) for i in range(0, len(toks) - 1, 2)}
        lost = [x for x in lis if re.search(r'darktable:multi_priority="([1-9]\d*)"', x)
                and (re.search(r'darktable:operation="([^"]*)"', x).group(1), re.search(r'darktable:multi_priority="(\d+)"', x).group(1)) not in listed]
        return None if not lost else "su lista de orden de módulos no incluye todas las instancias"
    return "usa instancias múltiples de módulos (" + ", ".join(sorted(set(multi))) + ") sin lista de orden de módulos"


def cmd_pull(a, cfg, quiet=False):
    pid = check_pid(a.pid)
    for v in a.vid or []:
        if not VID_RE.match(v):
            die(f"versión no válida: {v!r}")
    srv = Server(cfg)
    m0 = srv.call(f"/api/remote/projects/{pid}")
    vids = pick_versions(m0, a)
    if a.no_lock:
        qs = "&".join("vid=" + v for v in vids)
        m = srv.call(f"/api/remote/projects/{pid}?{qs}")
    else:
        try:
            m = srv.call("/api/remote/checkout", "POST", {"pid": pid, "vids": vids, "force": bool(a.steal)})
        except RuntimeError as e:
            if getattr(e, "code", 0) == 409:
                die(f"{e}\n  (usa --steal para tomarlo igualmente, o --no-lock para solo descargar)")
            raise
    srv_dt, loc_dt = m.get("server_darktable"), local_dt_version(cfg)
    if srv_dt and loc_dt and mm(srv_dt) != mm(loc_dt):
        print(f"AVISO: darktable local {loc_dt} y servidor {srv_dt}: usa la misma versión 5.6.x o el historial puede no coincidir", file=sys.stderr)
    d = project_dir(cfg, pid, m["name"])
    os.makedirs(d, exist_ok=True)
    st = load_state(d) or {"pid": pid, "name": m["name"], "images": {}}
    st.update(server=srv.base, name=m["name"], pulled=time.time())
    files = {f["name"]: f for f in m["files"]}
    for ent in m["checkout"]:
        img_name, vid = safe_name(ent["image"], "nombre de imagen"), ent["vid"]
        if not VID_RE.match(vid or ""):
            raise RuntimeError(f"el servidor envió una versión no válida: {vid!r}")
        img = os.path.join(d, img_name)
        bf = files[safe_name(ent["base"])]
        rec = st["images"].get(img_name, {})
        if ent.get("lowres"):
            print(f"AVISO: {img_name}: el servidor solo tiene una copia reducida del original", file=sys.stderr)
        if ent.get("fx_not_in_xmp"):
            print(f"AVISO: {ent['name']}: esta versión lleva efectos (grano, viñeta…) del servidor que no están en el XMP; "
                  "se reaplicarán al renderizar en el servidor", file=sys.stderr)
        # --- image file
        if os.path.exists(img):
            if os.path.getsize(img) != bf["size"] or sha256_file(img) != bf["sha256"]:
                if not a.force:
                    die(f"{img_name} existe y es distinto del original del servidor; no se toca (--force lo respalda y lo sustituye)")
                os.rename(img, bak_name(img))
        if not os.path.exists(img):
            src = next((os.path.join(d, n) for n, r in st["images"].items()
                        if r.get("base_sha256") == bf["sha256"] and n != img_name and os.path.exists(os.path.join(d, n))), None)
            if src and os.path.getsize(src) == bf["size"]:
                try:
                    os.link(src, img)
                except OSError:
                    shutil.copyfile(src, img)
                info(f"  {img_name}  (copia local)")
            else:
                info(f"  {img_name}  descargando {bf['size'] // 1024} KiB…")
                srv.download(f"/api/remote/file/{pid}/{urllib.parse.quote(bf['name'])}", img, bf["size"], bf["sha256"])
            try:
                os.chmod(img, 0o444)
            except OSError:
                pass
        # --- xmp
        xp = img + ".xmp"
        if ent["xmp"]:
            if not re.match(r"^xmp-[0-9a-f]{12}\.xmp$", ent["xmp"] or ""):
                raise RuntimeError(f"el servidor envió un XMP con nombre no válido: {ent['xmp']!r}")
            xf = files[ent["xmp"]]
            remote = srv.call(f"/api/remote/file/{pid}/{ent['xmp']}", raw=True)
            if hashlib.sha256(remote).hexdigest() != xf["sha256"]:
                die(f"{img_name}.xmp: suma sha256 incorrecta")
            bad = xmp_unsafe(remote)
            if bad:
                die(f"{img_name}.xmp no se coloca: {bad}. Eso hace que darktable falle al abrirla. "
                    "Actualiza el servidor darktable-web (versión con lista de orden de módulos) y vuelve a hacer `dtw pull`.")
            if os.path.exists(xp):
                cur = hist_key(xp)
                pulled = (st["images"].get(img_name) or {}).get("xmp_hist")
                if cur == hist_key(remote):
                    pass
                elif pulled and cur == pulled:                    # untouched since the last pull: refresh (keeping a copy anyway)
                    shutil.copyfile(xp, bak_name(xp))
                    write_atomic(xp, remote)
                elif a.force:
                    shutil.copyfile(xp, bak_name(xp))
                    write_atomic(xp, remote)
                    info(f"  {img_name}.xmp  sustituido (copia de seguridad hecha)")
                else:
                    die(f"{img_name}.xmp tiene cambios locales sin enviar; no se sobrescribe "
                        "(`dtw push` primero, o --force para respaldar y sustituir)")
            else:
                write_atomic(xp, remote)
            xhist = hist_key(remote)
        else:
            xhist = None                                                # no history yet: any history darktable adds is an edit
        st.get("pushed", {}).pop(img_name + ".xmp", None)               # the sidecar now is what we just pulled
        st["images"][img_name] = {"vid": vid, "name": ent["name"], "base_sha256": bf["sha256"], "xmp_hist": xhist,
                                  "styles": ent.get("styles", [])}
    save_state(d, st)
    if m.get("gui_changes"):
        print(f"AVISO: el darktable del servidor tiene {m['gui_changes']} edición(es) sin recoger", file=sys.stderr)
    if not quiet:
        info(f"listo: {d}" + ("" if a.no_lock else f"  (proyecto bloqueado a nombre de «{m['device']}»)"))
    return d


def cmd_open(a, cfg):
    d = cmd_pull(a, cfg, quiet=True)
    info("abriendo darktable en " + d)
    if dt_running():
        info("darktable ya está abierto: importa la carpeta desde él (o usa el módulo «darktable-web» en la mesa de luz)")
        return
    subprocess.Popen([cfg["darktable"], d], start_new_session=True)


# ---------------------------------------------------------------- status / push
def scan_changes(d, st):
    """-> [(xmp file name, image name, parent vid, sha, is_duplicate)] for sidecars changed since the pull."""
    out = []
    for fn in sorted(os.listdir(d)):
        if not fn.endswith(".xmp"):
            continue
        stem = fn[:-4]
        img = stem if stem in st["images"] else None
        dup = False
        if not img:
            m = re.match(r"^(.*)_\d\d(\.[A-Za-z0-9]+)$", stem)           # darktable duplicate: name_01.ext.xmp
            if m and (m.group(1) + m.group(2)) in st["images"]:
                img, dup = m.group(1) + m.group(2), True
        if not img:
            continue
        path = os.path.join(d, fn)
        sha, hk = sha256_file(path), hist_key(path)
        rec = st["images"][img]
        known = {st.get("pushed", {}).get(fn)} | ({rec.get("xmp_hist")} if not dup else set())
        if hk not in known - {None} and has_history(path):
            out.append((fn, img, rec["vid"], sha, dup))
    return out


def cmd_status(a, cfg):
    ps = projects_local(cfg)
    if not ps:
        info("no hay proyectos locales en " + cfg["library"])
    for d, st in ps:
        ch = scan_changes(d, st)
        info(f"{st['name']}  [{st['pid']}]  {d}")
        for fn, img, vid, _sha, dup in ch:
            info(f"   modificado: {fn}  (parte de la versión {vid}{', duplicado' if dup else ''})")
        if not ch:
            info("   sin cambios por enviar")


def render_local(cfg, d, img_name, xmp_name, size, quality):
    os.makedirs(CACHE_DIR, exist_ok=True)
    out = tempfile.NamedTemporaryFile(suffix=".jpg", delete=False, dir=CACHE_DIR)
    out.close()
    os.remove(out.name)
    conf = os.path.join(CACHE_DIR, "cli-config")
    os.makedirs(conf, exist_ok=True)
    cmd = [cfg["darktable_cli"], os.path.join(d, img_name), os.path.join(d, xmp_name), out.name]
    if size:
        cmd += ["--width", str(size), "--height", str(size)]
    cmd += ["--core", "--configdir", conf, "--library", ":memory:", "--conf", f"{LUT_KEY}={cfg['luts']}",
            "--conf", f"plugins/imageio/format/jpeg/quality={quality}", "--conf", "write_sidecar_files=never"]
    r = subprocess.run(cmd, capture_output=True, text=True)
    produced = out.name if os.path.exists(out.name) else next((out.name[:-4] + f"_{i:02d}.jpg" for i in range(1, 3) if os.path.exists(out.name[:-4] + f"_{i:02d}.jpg")), None)
    if r.returncode != 0 or not produced:
        raise RuntimeError("darktable-cli local falló: " + (r.stdout + r.stderr)[-300:])
    with open(produced, "rb") as f:
        data = f.read()
    os.remove(produced)
    return data


def multipart(fields, files):
    b = "----dtw" + uuid.uuid4().hex
    out = []
    for k, v in fields.items():
        out.append(f'--{b}\r\nContent-Disposition: form-data; name="{k}"\r\n\r\n{v}\r\n'.encode())
    for k, (fn, data, ctype) in files.items():
        fn = re.sub(r'[^A-Za-z0-9._-]', '_', os.path.basename(fn))
        out.append(f'--{b}\r\nContent-Disposition: form-data; name="{k}"; filename="{fn}"\r\nContent-Type: {ctype}\r\n\r\n'.encode() + data + b"\r\n")
    out.append(f"--{b}--\r\n".encode())
    return b"".join(out), f"multipart/form-data; boundary={b}"


def targets(a, cfg):
    ps = projects_local(cfg)
    if a.target and a.target != "all":
        t = a.target
        if os.path.isdir(t):
            st = load_state(os.path.abspath(t))
            if not st:
                die(f"{t} no es una carpeta de proyecto dtw")
            return [(os.path.abspath(t), st)]
        ps = [(d, s) for d, s in ps if s.get("pid") == check_pid(t)]
        if not ps:
            die(f"proyecto local no encontrado: {t}")
        return ps
    if a.all or a.target == "all":
        return ps
    cwd = os.getcwd()
    here = [(d, s) for d, s in ps if cwd == d or cwd.startswith(d + os.sep)]
    if here:
        return here
    die("indica un proyecto (pid o carpeta), o --all")


def cmd_push(a, cfg, quiet=False):
    srv = None
    total = 0
    for d, st in targets(a, cfg):
        ch = scan_changes(d, st)
        if not ch:
            info(f"{st['name']}: nada que enviar")
            if not a.keep and not a.dry_run:
                srv = srv or Server(cfg)
                try:
                    srv.call("/api/remote/release", "POST", {"pid": st["pid"]})
                    info("  bloqueo liberado")
                except RuntimeError:
                    pass
            continue
        fields = {"pid": st["pid"], "keep": "1" if a.keep else "0", "use_export": "1" if a.export else "0",
                  "dt_version": local_dt_version(cfg) or "", "size": str(a.size or 0), "quality": str(a.quality)}
        if a.label:
            fields["label"] = a.label
        files, count = {}, {}
        for fn, img, vid, sha, dup in ch:
            n = count.get(vid, 0)
            count[vid] = n + 1
            tag = vid if n == 0 else f"{vid}.{n}"
            with open(os.path.join(d, fn), "rb") as f:
                files["xmp." + tag] = (fn, f.read(), "application/xml")
            if a.export:
                info(f"  renderizando {fn} localmente…")
                files["jpg." + tag] = (fn[:-4] + ".jpg", render_local(cfg, d, img, fn, a.size, a.quality), "image/jpeg")
            info(f"  enviando {fn} (desde la versión {vid})")
        if a.dry_run:
            continue
        srv = srv or Server(cfg)
        body, ctype = multipart(fields, files)
        try:
            r = srv.call("/api/remote/push", "POST", body, headers={"Content-Type": ctype}, timeout=1800)
        except RuntimeError as e:
            die(f"push rechazado, nada se ha enviado: {e}")
        tags = list(files)
        tags = [k[4:] for k in tags if k.startswith("xmp.")]
        for (fn, img, vid, sha, dup), tag, res in zip(ch, tags, r["versions"]):
            st.setdefault("pushed", {})[fn] = hist_key(os.path.join(d, fn))
            if not dup:                                   # the local XMP now equals the new version: next edits continue from it
                st["images"][img]["vid"] = res["id"]
                st["images"][img]["xmp_hist"] = st["pushed"][fn]
            info(f"  → {'ya existía' if res['duplicate'] else 'versión nueva'} {res['id']} ({res['status']}{', export local' if res.get('export') == 'local' else ''})")
        for w in r.get("warnings", []):
            print("AVISO: " + w, file=sys.stderr)
        info("  proyecto liberado" if r["released"] else "  el bloqueo se mantiene" if a.keep else "  (no había bloqueo tuyo que liberar)")
        save_state(d, st)
        total += len(ch)
    if not quiet:
        info(f"enviadas {total} edición(es)")


# ---------------------------------------------------------------- login
def cmd_login(a, cfg):
    tok = a.token or getpass.getpass("Token (de la web: Ajustes → Equipos de edición): ").strip()
    if not tok.startswith("dtw_"):
        die("eso no parece un token de darktable-web (empieza por dtw_)")
    os.environ["DTW_TOKEN"] = tok
    srv = Server(cfg)
    os.makedirs(os.path.dirname(cfg["token_file"]), exist_ok=True)
    write_atomic(cfg["token_file"], tok + "\n", 0o600)
    info(f"ok: conectado a {srv.base} como «{srv.ping['device']}» (darktable del servidor {srv.ping.get('darktable')}); token guardado en {cfg['token_file']}")


# ---------------------------------------------------------------- styles
def blob(s):
    s = (s or "").strip()
    if not s:
        return None
    if s.startswith("gz"):
        import zlib
        return zlib.decompress(base64.b64decode(s[4:]))
    return bytes.fromhex(s)


def cmd_sync_styles(a, cfg):
    """Import the server's styles into ~/.config/darktable/data.db. Only ever touches styles this command imported before
    (listed in styles.json): a style of yours with the same name is left alone (warned) unless --replace-own. Refuses to
    run while darktable is open (it owns data.db), backs data.db up first (sqlite backup API, last 3 kept)."""
    srv = Server(cfg)
    m = srv.call("/api/remote/styles/manifest")
    stfile = os.path.join(DATA_DIR, "styles.json")
    try:
        with open(stfile) as f:
            prev = json.load(f)
    except (OSError, ValueError):
        prev = {}
    if prev.get("bundle_sha") == m["bundle_sha"] and not a.force:
        info(f"estilos al día ({m['count']})")
        return
    db_path = os.path.join(DT_CONF, "data.db")
    if not os.path.exists(db_path):
        die(f"no existe {db_path}: abre darktable una vez para que lo cree")
    if dt_running():
        die("darktable está abierto: ciérralo para sincronizar los estilos (escribimos en su data.db)")
    z = zipfile.ZipFile(io.BytesIO(srv.call("/api/remote/styles", raw=True)))
    if dt_running():                                   # it may have been started during the download
        die("darktable está abierto: ciérralo para sincronizar los estilos (escribimos en su data.db)")
    bak = bak_name(db_path)
    src = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
    dst = sqlite3.connect(bak)
    try:
        src.backup(dst)
    finally:
        dst.close()
        src.close()
    for old in sorted(f for f in os.listdir(DT_CONF) if f.startswith("data.db.dtw-bak-"))[:-3]:
        os.remove(os.path.join(DT_CONF, old))
    ours = set(prev.get("names", []))
    db = sqlite3.connect(db_path, timeout=5)
    names, kept_own = set(), []
    try:
        db.execute("BEGIN IMMEDIATE")
        scols = [r[1] for r in db.execute("PRAGMA table_info(styles)") if r[1] != "id"]
        icols = [r[1] for r in db.execute("PRAGMA table_info(style_items)") if r[1] != "styleid"]
        for ent in m["styles"]:
            root = safe_xml(z.read(ent["file"]))
            name = root.findtext("info/name")
            if not name:
                continue
            exists = db.execute("SELECT 1 FROM styles WHERE name=?", (name,)).fetchone()
            if exists and name not in ours and not a.replace_own:
                kept_own.append(name)                  # the user's own style with that name: never touched
                continue
            names.add(name)
            row = {"name": name, "description": root.findtext("info/description") or "", "iop_list": root.findtext("info/iop_list")}
            db.execute("DELETE FROM style_items WHERE styleid IN (SELECT id FROM styles WHERE name=?)", (name,))
            db.execute("DELETE FROM styles WHERE name=?", (name,))
            cur = db.execute(f"INSERT INTO styles ({','.join(c for c in scols if c in row)}) VALUES ({','.join('?' for c in scols if c in row)})",
                             [row[c] for c in scols if c in row])
            for p in root.findall("style/plugin"):
                it = {"num": int(p.findtext("num")), "module": int(p.findtext("module")), "operation": p.findtext("operation"),
                      "op_params": blob(p.findtext("op_params") or p.findtext("params")), "enabled": int(p.findtext("enabled")),
                      "blendop_params": blob(p.findtext("blendop_params")), "blendop_version": int(p.findtext("blendop_version") or 0),
                      "multi_priority": int(p.findtext("multi_priority") or 0), "multi_name": p.findtext("multi_name") or "",
                      "multi_name_hand_edited": int(p.findtext("multi_name_hand_edited") or 0)}
                cols = [c for c in icols if c in it]
                db.execute(f"INSERT INTO style_items (styleid,{','.join(cols)}) VALUES (?,{','.join('?' for _ in cols)})", [cur.lastrowid] + [it[c] for c in cols])
        # styles we imported earlier that the server no longer has (never anything else: the user's own styles stay)
        for gone in ours - names - set(kept_own):
            db.execute("DELETE FROM style_items WHERE styleid IN (SELECT id FROM styles WHERE name=?)", (gone,))
            db.execute("DELETE FROM styles WHERE name=?", (gone,))
        db.commit()
    except Exception:
        db.rollback()
        raise
    finally:
        db.close()
    os.makedirs(DATA_DIR, exist_ok=True)
    write_atomic(stfile, json.dumps({"bundle_sha": m["bundle_sha"], "names": sorted(names), "time": time.time()}))
    for n in kept_own[:10]:
        print(f"AVISO: ya tienes un estilo propio llamado «{n}»: no se toca (--replace-own para sustituirlo)", file=sys.stderr)
    if len(kept_own) > 10:
        print(f"AVISO: … y {len(kept_own) - 10} más", file=sys.stderr)
    info(f"{len(names)} estilos importados en {db_path} (copia de seguridad: {os.path.basename(bak)})")


def safe_xml(data):
    """ElementTree after refusing DTDs/entities (what defusedxml does), for anything that came over the network."""
    import xml.parsers.expat

    class No(Exception):
        pass

    def no(*_a):
        raise No()
    p = xml.parsers.expat.ParserCreate()
    p.StartDoctypeDeclHandler = p.EntityDeclHandler = p.UnparsedEntityDeclHandler = p.ExternalEntityRefHandler = no
    try:
        p.Parse(data, True)
    except No:
        raise RuntimeError("XML del servidor con DTD/entidades: rechazado")
    except xml.parsers.expat.ExpatError as e:
        raise RuntimeError(f"XML del servidor no válido: {e}")
    return ET.fromstring(data)


# ---------------------------------------------------------------- luts
def cmd_sync_luts(a, cfg):
    srv = Server(cfg)
    m = srv.call("/api/remote/luts/manifest")
    root = cfg["luts"]
    os.makedirs(root, exist_ok=True)
    got = skipped = 0
    for f in m["files"]:
        rel = f["path"]
        dst = os.path.normpath(os.path.join(root, rel))
        if not dst.startswith(os.path.normpath(root) + os.sep) or rel.startswith("/"):
            die(f"ruta sospechosa en el manifiesto: {rel}")
        if os.path.exists(dst) and os.path.getsize(dst) == f["size"] and (not a.verify or sha256_file(dst) == f["sha256"]):
            skipped += 1
            continue
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        srv.download("/api/remote/luts/" + urllib.parse.quote(rel), dst, f["size"], f["sha256"])
        got += 1
        if got % 20 == 0:
            info(f"  {got} descargadas…")
    info(f"LUTs: {got} descargadas, {skipped} ya estaban en {root}")
    cmd_configure(a, cfg)


# ---------------------------------------------------------------- configure darktablerc / luarc
def _read_text(path):
    with open(path, encoding="utf-8", errors="surrogateescape") as f:      # activation may run with LANG=C
        return f.read()


def _write_text(path, text):
    write_atomic(path, text.encode("utf-8", errors="surrogateescape"))


def cmd_configure(a, cfg):
    """Keep a few darktablerc keys + the Lua plugin line in luarc (only edits what is absent or different). Offline and
    never fatal for the caller's purposes (home-manager runs it on activation with `|| true`)."""
    quiet = getattr(a, "quiet", False)
    rc = os.path.join(DT_CONF, "darktablerc")
    if dt_running():
        if not quiet:
            info("darktable está abierto: no se toca darktablerc (lo reescribiría al salir); ejecuta `dtw configure` con darktable cerrado")
        return
    os.makedirs(DT_CONF, exist_ok=True)
    want = dict(RC_KEYS)
    want[LUT_KEY] = cfg["luts"]
    if os.path.islink(rc) or (os.path.exists(rc) and not os.path.isfile(rc)):
        info(f"{rc} no es un archivo normal (¿gestionado por otra herramienta?): no se toca")
    else:
        txt = _read_text(rc) if os.path.exists(rc) else ""
        new = txt
        for k, v in want.items():
            pat = re.compile(r"^" + re.escape(k) + r"=.*$", re.M)
            hit = pat.search(new)
            if hit:
                if hit.group(0) != f"{k}={v}":
                    new = pat.sub(lambda _m, k=k, v=v: f"{k}={v}", new, count=1)
            else:
                new += ("\n" if new and not new.endswith("\n") else "") + f"{k}={v}\n"
        if new != txt:
            if txt and not os.path.exists(rc + ".dtw-orig"):
                shutil.copyfile(rc, rc + ".dtw-orig")
            _write_text(rc, new)
            if not quiet:
                info("darktablerc actualizado")
    lua = os.path.join(DT_CONF, "luarc")
    cur = _read_text(lua) if os.path.isfile(lua) else ""
    if LUARC_LINE in cur:
        return
    if os.path.islink(lua) or (os.path.exists(lua) and not os.path.isfile(lua)):
        if not quiet:
            info(f"{lua} es un enlace (gestionado por otra herramienta): añade tú la línea  {LUARC_LINE}")
        return
    lines = cur.splitlines(keepends=True)
    lines = [l for l in lines if l.strip() not in (LUARC_OLD, "require 'dtweb'", 'require("dtweb")')]   # old, unguarded form
    new = "".join(lines)
    _write_text(lua, new + ("\n" if new and not new.endswith("\n") else "") + LUARC_LINE + "\n")
    if not quiet:
        info("luarc: añadido el módulo darktable-web")


def main():
    ap = argparse.ArgumentParser(prog="dtw", description=__doc__.split("\n\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("login", help="guarda el token del equipo")
    s.add_argument("--token")
    s = sub.add_parser("list", help="proyectos del servidor")
    s.add_argument("--json", action="store_true")
    s.add_argument("--tsv", action="store_true", help=argparse.SUPPRESS)
    for name in ("pull", "open"):
        s = sub.add_parser(name, help="trae un proyecto" + (" y abre darktable" if name == "open" else ""))
        s.add_argument("pid")
        s.add_argument("vid", nargs="*", help="versiones (por defecto la más reciente)")
        s.add_argument("--orig", action="store_true", help="el original sin editar")
        s.add_argument("--all", action="store_true", help="todas las versiones")
        s.add_argument("--no-lock", action="store_true", help="solo descargar, sin bloquear el proyecto")
        s.add_argument("--steal", action="store_true", help="tomar el bloqueo aunque lo tenga otro equipo")
        s.add_argument("--force", action="store_true", help="sustituir archivos locales distintos (con copia de seguridad)")
        s.add_argument("--json", action="store_true", help="imprime solo la carpeta local (para el plugin Lua)")
    s = sub.add_parser("push", help="envía los XMP modificados como versiones nuevas")
    s.add_argument("target", nargs="?", help="pid, carpeta del proyecto o 'all' (por defecto: la carpeta actual)")
    s.add_argument("--all", action="store_true")
    s.add_argument("--keep", action="store_true", help="mantener el bloqueo")
    s.add_argument("--export", action="store_true", help="renderizar aquí con darktable-cli y usar mi export (no se re-renderiza en el servidor)")
    s.add_argument("--size", type=int, default=0, help="lado máximo del render (0 = completo)")
    s.add_argument("--quality", type=int, default=92)
    s.add_argument("--label", help="nombre de la versión")
    s.add_argument("--dry-run", action="store_true")
    sub.add_parser("status", help="cambios locales sin enviar")
    s = sub.add_parser("sync-styles", help="importa los estilos del servidor en el darktable local (con darktable cerrado)")
    s.add_argument("--force", action="store_true", help="reimportar aunque el paquete no haya cambiado")
    s.add_argument("--replace-own", action="store_true", help="sustituir también estilos tuyos que se llamen igual (hay copia de data.db)")
    s = sub.add_parser("sync-luts", help="descarga las LUT (incremental) y fija la ruta en darktablerc")
    s.add_argument("--verify", action="store_true", help="comprobar sha256 de lo ya descargado")
    s = sub.add_parser("configure", help="claves de darktablerc y luarc")
    s.add_argument("--quiet", action="store_true")
    a = ap.parse_args()
    cfg = config()
    global JSON_MODE
    try:
        if a.cmd == "pull":
            JSON_MODE = a.json
            d = cmd_pull(a, cfg, quiet=a.json)
            if a.json:
                print(d)
            return
        if a.cmd == "open":
            return cmd_open(a, cfg)
        {"login": cmd_login, "list": cmd_list, "push": cmd_push, "status": cmd_status, "sync-styles": cmd_sync_styles,
         "sync-luts": cmd_sync_luts, "configure": cmd_configure}[a.cmd](a, cfg)
    except RuntimeError as e:
        die(str(e))
    except KeyboardInterrupt:
        die("interrumpido", 130)


if __name__ == "__main__":
    main()
