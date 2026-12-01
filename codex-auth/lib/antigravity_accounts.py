from __future__ import annotations

import base64
import ctypes as C
import fcntl
import json
import os
import re
import shutil
import subprocess
import sys
import time
from contextlib import ExitStack, contextmanager
from pathlib import Path

from antigravity_usage import UsageStore, format_overview_json, print_overview

BUNDLE_ID = "com.google.antigravity"
ALIAS = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,63}")
MARK = b"codex-auth-tools:antigravity-alias="
NOT_FOUND = -25300


class Error(Exception):
    pass


class _Attr(C.Structure):
    _fields_ = [("tag", C.c_uint32), ("length", C.c_uint32), ("data", C.c_void_p)]


class _Attrs(C.Structure):
    _fields_ = [("count", C.c_uint32), ("attr", C.POINTER(_Attr))]


def fourcc(value):
    return int.from_bytes(value, "big")


def attributes(values):
    return (_Attr * len(values))(*[
        _Attr(fourcc(tag), len(value), C.cast(C.c_char_p(value), C.c_void_p))
        for tag, value in values])


def alias_in(comment):
    last = comment.rsplit(b"\n", 1)[-1]
    if not last.startswith(MARK):
        return None
    alias = last[len(MARK):].decode("ascii", errors="replace")
    if not ALIAS.fullmatch(alias):
        raise Error("Antigravity 钥匙串别名标记无效，未修改。")
    return alias


class Keychain:
    live = (b"gemini", b"antigravity")
    store = b"com.codexlocaltools.codex-auth.antigravity"

    def __init__(self):
        self.sec = C.CDLL("/System/Library/Frameworks/Security.framework/Security")
        cf = C.CDLL("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation")
        ptr, out, attrs = C.c_void_p, C.POINTER(C.c_void_p), C.POINTER(_Attrs)
        self.release = cf.CFRelease
        self.release.argtypes, self.release.restype = [ptr], None
        self.sec.SecKeychainItemCopyContent.argtypes = [ptr, ptr, attrs, ptr, ptr]
        self.sec.SecKeychainItemFreeContent.argtypes = [attrs, ptr]
        self.sec.SecKeychainItemModifyAttributesAndData.argtypes = [ptr, attrs, C.c_uint32, ptr]
        self.sec.SecKeychainSearchCreateFromAttributes.argtypes = [ptr, C.c_uint32, attrs, out]
        self.sec.SecKeychainSearchCopyNext.argtypes = [ptr, out]

    def parked(self, alias):
        return self.store, alias.encode("ascii").hex().encode("ascii")

    @staticmethod
    def check(status):
        if status:
            raise Error(f"钥匙串操作失败（OSStatus {status}），未放宽访问权限。")

    @contextmanager
    def _items(self, filters, limit=None):
        raw = attributes(filters)
        query = _Attrs(len(raw), raw)
        search = C.c_void_p()
        self.check(self.sec.SecKeychainSearchCreateFromAttributes(
            None, fourcc(b"genp"), C.byref(query), C.byref(search)))
        with ExitStack() as cleanup:
            cleanup.callback(self.release, search)
            items = []
            while limit is None or len(items) < limit:
                item = C.c_void_p()
                status = self.sec.SecKeychainSearchCopyNext(search, C.byref(item))
                if status == NOT_FOUND:
                    break
                self.check(status)
                cleanup.callback(self.release, item)
                items.append(item)
            yield items

    @contextmanager
    def _find(self, slot):
        with self._items([(b"svce", slot[0]), (b"acct", slot[1])], limit=2) as items:
            if len(items) > 1:
                raise Error("多个钥匙串里存在同名 Antigravity 条目，未选择或覆盖任何一份。")
            yield items[0] if items else None

    def _attribute(self, item, tag):
        attr = _Attr(fourcc(tag), 0, None)
        attrs = _Attrs(1, C.pointer(attr))
        self.check(self.sec.SecKeychainItemCopyContent(item, None, C.byref(attrs), None, None))
        try:
            return C.string_at(attr.data, attr.length) if attr.length else b""
        finally:
            self.sec.SecKeychainItemFreeContent(C.byref(attrs), None)

    def current(self):
        with self._find(self.live) as item:
            return (True, alias_in(self._attribute(item, b"icmt"))) if item else (False, None)

    def has_slot(self, slot, expected_alias):
        with self._find(slot) as item:
            return bool(item) and alias_in(self._attribute(item, b"icmt")) == expected_alias

    def aliases(self):
        found = set()
        with self._items([(b"svce", self.store)]) as items:
            for item in items:
                alias = alias_in(self._attribute(item, b"icmt"))
                if not alias or alias in found or self._attribute(item, b"acct") != self.parked(alias)[1]:
                    raise Error("已保存的 Antigravity 条目存在冲突，未修改。")
                found.add(alias)
        return found

    def credential(self, slot):
        service = slot[0].decode("ascii")
        account = slot[1].decode("ascii")
        proc = subprocess.run(
            ["/usr/bin/security", "find-generic-password", "-s", service, "-a", account, "-w"],
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            timeout=5,
        )
        if proc.returncode != 0:
            raise Error("未能读取钥匙串登录凭据")
        raw = proc.stdout.strip()
        if raw.startswith("go-keyring-base64:"):
            raw = base64.b64decode(raw.split(":", 1)[1]).decode("utf-8")
        payload = json.loads(raw)
        if not isinstance(payload, dict):
            raise Error("钥匙串登录凭据格式无效")
        return payload

    def _change(self, source, destination, expected, alias):
        with self._find(source) as item:
            if not item:
                raise Error("Antigravity 登录条目已不存在，请先查看 ca ag list。")
            comment = self._attribute(item, b"icmt")
            if alias_in(comment) != expected:
                raise Error("Antigravity 登录条目已改变，未覆盖。")
            if source == destination:
                values = [(b"icmt", (comment + b"\n" if comment else b"") + MARK + alias.encode("ascii"))]
            else:
                with self._find(destination) as existing:
                    if existing:
                        raise Error("目标钥匙串位置已有登录，未覆盖。")
                values = [(b"svce", destination[0]), (b"acct", destination[1])]
            raw = attributes(values)
            attrs = _Attrs(len(values), raw)
            self.check(self.sec.SecKeychainItemModifyAttributesAndData(item, C.byref(attrs), 0, None))

    def bind(self, alias):
        self._change(self.live, self.live, None, alias)

    def park(self, alias):
        self._change(self.live, self.parked(alias), alias, alias)

    def activate(self, alias):
        self._change(self.parked(alias), self.live, alias, alias)


class Runtime:
    @staticmethod
    def _processes():
        ps = subprocess.run(["/bin/ps", "-U", str(os.getuid()), "-o", "pid=,ppid=,comm="],
                            check=True, stdout=subprocess.PIPE, text=True)
        processes = {}
        for line in ps.stdout.splitlines():
            fields = line.strip().split(None, 2)
            if len(fields) == 3:
                processes[int(fields[0])] = (int(fields[1]), fields[2])
        gui = {pid for pid, (_, exe) in processes.items()
               if exe.endswith(".app/Contents/MacOS/Antigravity")}
        writers = set()
        for pid, (_, exe) in processes.items():
            name = Path(exe).name.lower()
            if name == "agy" or (name.startswith("language_server") and "antigravity" in exe.lower()):
                writers.add(pid)
        external = []
        for writer in writers:
            parent = writer
            while parent > 1 and parent in processes and parent not in gui:
                parent = processes[parent][0]
            if parent not in gui:
                external.append(writer)
        return bool(gui), bool(external)

    @staticmethod
    def _appkit(expression):
        result = subprocess.run(["/usr/bin/osascript", "-l", "JavaScript", "-e",
                                 "ObjC.import('AppKit'); " + expression],
                                check=True, capture_output=True, text=True, timeout=8)
        return result.stdout.strip() == "true"

    def stop(self):
        running, external = self._processes()
        if external:
            raise Error("请先结束正在运行的 agy 或 IDE 中的 Antigravity 会话，再切号；没有终止任务。")
        if running:
            ok = self._appkit(f"$.NSRunningApplication.runningApplicationsWithBundleIdentifier('{BUNDLE_ID}')"
                              ".js.every(app => app.terminate)")
            if not ok:
                raise Error("Antigravity 未接受正常退出请求，未切换登录。")
            until = time.monotonic() + 15
            while any(self._processes()):
                if time.monotonic() >= until:
                    raise Error("Antigravity 尚未退出，未切换登录。请先结束任务并正常退出。")
                time.sleep(0.2)
        return running

    def open_app(self):
        subprocess.run(["/usr/bin/open", "-b", BUNDLE_ID], check=True)

    def login(self):
        if self._appkit(f"Boolean(ObjC.unwrap($.NSWorkspace.sharedWorkspace.URLForApplicationWithBundleIdentifier('{BUNDLE_ID}')))"):
            self.open_app()
            return
        agy = shutil.which("agy")
        if not agy:
            raise Error("未找到 Antigravity.app 或 agy，无法打开 Google 官方登录。")
        subprocess.run([agy, "acp", "--login"], check=True)


class Accounts:
    def __init__(self, keychain, runtime, directory):
        self.keys, self.runtime = keychain, runtime
        self.pending_file = directory / "pending.json"
        self.usage = UsageStore(directory)

    def pending(self):
        try:
            with self.pending_file.open("rb") as source:
                raw = source.read(1025)
                if len(raw) > 1024:
                    raise Error("Antigravity 待登录记录过大，未修改钥匙串。")
                state = json.loads(raw)
        except FileNotFoundError:
            return None
        if (not isinstance(state, dict) or set(state) != {"alias", "previous"}
                or not isinstance(state["alias"], str) or not ALIAS.fullmatch(state["alias"])
                or not (state["previous"] is None or
                        isinstance(state["previous"], str) and ALIAS.fullmatch(state["previous"]))):
            raise Error("Antigravity 待登录记录无效，未修改钥匙串。")
        return state

    def start_pending(self, alias, previous):
        self.usage.forget(alias)
        temp = self.pending_file.with_suffix(".tmp")
        with open(temp, "w", encoding="utf-8", opener=lambda path, flags: os.open(path, flags, 0o600)) as out:
            json.dump({"alias": alias, "previous": previous}, out)
            out.flush()
            os.fsync(out.fileno())
        os.replace(temp, self.pending_file)

    def state(self, *, finalize=True):
        present, current = self.keys.current()
        saved = self.keys.aliases()
        if current and current in saved:
            raise Error("当前别名与已保存条目冲突，未覆盖。")
        pending = self.pending()
        if pending and present and not current and pending["alias"] in saved:
            raise Error("待登录别名已有已保存条目，未覆盖。")
        if finalize and pending and present:
            if not current:
                current = pending["alias"]
                self.keys.bind(current)
            self.pending_file.unlink()
            pending = None
        return present, current, saved, pending

    def run(self, action, alias=None, *, cached=False, force=False, as_json=False, active_only=False):
        present, current, saved, pending = self.state(finalize=action != "list")
        if action == "list":
            awaiting_binding = present and not current and pending
            display_alias = pending["alias"] if awaiting_binding else current
            waiting_alias = pending["alias"] if pending and not present else None
            targets = []
            if present:
                targets.append((
                    display_alias,
                    self.keys.live,
                    lambda expected=current: self.keys.current() == (True, expected),
                ))
            if not active_only:
                for name in sorted(saved):
                    slot = self.keys.parked(name)
                    targets.append((
                        name,
                        slot,
                        lambda s=slot, n=name: self.keys.has_slot(s, n),
                    ))
            if cached:
                rows = [(name, self.usage.load(name), {}) for name, _, _ in targets]
            else:
                rows = self.usage.refresh_many(
                    targets,
                    self.keys.credential,
                    force=force,
                    quiet=as_json,
                )
                warnings = []
                for name, _, failed in rows:
                    if "account" in failed and name == display_alias:
                        raise Error(failed["account"])
                    for message in dict.fromkeys(failed.values()):
                        label = name or "当前账号"
                        warnings.append(f"{label}: {message}")
                if warnings and not as_json:
                    print("ca ag: " + "；".join(warnings), file=sys.stderr)
            if as_json:
                print(format_overview_json(rows, display_alias, waiting_alias, cached=cached))
                return
            if rows or waiting_alias:
                print_overview(rows, display_alias, waiting_alias, cached=cached)
            if awaiting_binding:
                print(f"{display_alias} 已登录，别名等待绑定；运行 ca ag current 或下次切号即可完成。")
            elif present and not current:
                print("当前登录尚未命名。运行 ca ag add <别名> 保存。")
            elif not rows and not waiting_alias:
                print("暂无 Antigravity 别名。运行 ca ag add <别名>。")
            return
        if action == "current":
            print(current or (f"等待登录：{pending['alias']}" if pending else
                              ("已登录，尚未命名" if present else "未登录")))
            return
        if action == "cancel":
            if not pending:
                print("没有待完成的 Antigravity 登录。")
                return
            alias = pending["previous"]
            if alias:
                action = "switch"
        if alias and current == alias:
            print(f"Antigravity 当前账号：{alias}")
            return
        if action == "add":
            if alias in saved:
                raise Error(f"别名 {alias} 已存在。切换请用 ca ag s {alias}。")
            if present and not current:
                self.usage.forget(alias)
                self.keys.bind(alias)
                print(f"已将当前 Antigravity 登录保存为 {alias}。")
                return
            if pending:
                if pending["alias"] != alias:
                    raise Error(f"请先完成 {pending['alias']} 的 Google 登录，或运行 ca ag cancel。")
                self.runtime.login()
                return
        elif action == "switch":
            if pending and alias == pending["alias"]:
                raise Error(f"{alias} 正在等待 Google 登录。完成后即可切换；放弃请用 ca ag cancel。")
            if alias not in saved:
                raise Error(f"没有已保存的 Antigravity 登录 {alias}。首次添加请用 ca ag add {alias}。")
            if present and not current:
                raise Error("当前登录尚未命名，未覆盖。请先用 ca ag add <别名> 保存当前账号。")

        self.transition(action, alias, present, current)

    def transition(self, action, alias, present, current):
        reopen = self.runtime.stop()
        parked = False
        try:
            if self.keys.current() != (present, current):
                raise Error("退出期间登录已改变，请重新运行命令；未覆盖任何账号。")
            if current:
                self.keys.park(current)
                parked = True
            if action == "switch":
                self.keys.activate(alias)
                self.pending_file.unlink(missing_ok=True)
                print(f"Antigravity 已切换到 {alias}。")
            elif action == "cancel":
                self.pending_file.unlink()
                reopen = False
                print("已取消首次登录。")
            else:
                self.start_pending(alias, current)
                self.runtime.login()
                reopen = False
                _, active, _, _ = self.state()
                if active:
                    print(f"Antigravity 已保存：{active}。")
                else:
                    print(f"请在 Antigravity 中完成 {alias} 的 Google 登录；完成后无需再保存。")
        except (Exception, KeyboardInterrupt):
            if not self.keys.current()[0]:
                if parked:
                    try:
                        self.keys.activate(current)
                    except Error as restore_error:
                        reopen = False
                        raise Error(f"未能恢复 {current}；登录未删除，请查看 ca ag list，再运行 ca ag s {current}。") from restore_error
                if action == "add":
                    self.pending_file.unlink(missing_ok=True)
            raise
        finally:
            if reopen:
                try:
                    self.runtime.open_app()
                except (OSError, subprocess.SubprocessError):
                    print("未能重新打开 Antigravity，请手动打开；当前别名可用 ca ag current 查看。", file=sys.stderr)


def run(args):
    if sys.platform != "darwin":
        raise SystemExit("ca ag 需要 macOS 钥匙串。")
    ac_home = Path(os.environ.get("CODEX_AC_HOME", str(Path.home() / ".codex-ac"))).expanduser()
    directory = ac_home / "antigravity"
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    lock = directory / "account.lock"
    lock_flag = fcntl.LOCK_SH if args.ag_action == "list" else fcntl.LOCK_EX
    try:
        with open(lock, "a", opener=lambda path, flags: os.open(path, flags, 0o600)) as handle:
            deadline = time.monotonic() + 3.0
            while True:
                try:
                    fcntl.flock(handle, lock_flag | fcntl.LOCK_NB)
                    break
                except BlockingIOError:
                    if time.monotonic() >= deadline:
                        raise Error("另一个 ca ag 操作正在进行，请稍后重试。") from None
                    time.sleep(0.05)
            Accounts(Keychain(), Runtime(), directory).run(
                args.ag_action,
                getattr(args, "alias", None),
                cached=getattr(args, "cached", False),
                force=getattr(args, "refresh", False),
                as_json=getattr(args, "json", False),
                active_only=getattr(args, "active_only", False),
            )
    except (Error, OSError, ValueError, subprocess.SubprocessError) as exc:
        raise SystemExit(f"ca ag: {exc}") from None
