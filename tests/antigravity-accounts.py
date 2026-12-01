#!/usr/bin/env python3
import base64
import contextlib
import ctypes as C
import datetime as dt
import fcntl
import io
import json
import os
import runpy
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from unittest.mock import Mock, patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "codex-auth/lib"))
import antigravity_accounts as ag
import antigravity_usage as usage


def make_jwt(payload):
    def seg(obj):
        return base64.urlsafe_b64encode(json.dumps(obj, separators=(",", ":")).encode()).decode().rstrip("=")
    return f"{seg({'alg': 'none'})}.{seg(payload)}.sig"


@unittest.skipUnless(sys.platform == "darwin", "requires macOS Keychain")
class AccountTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(dir=os.environ.get("CODEX_AUTH_TEST_TMPDIR"))
        self.addCleanup(self.directory.cleanup)
        self.keys = ag.Keychain()
        self.prefix = b"com.codexlocaltools.fixture." + uuid.uuid4().hex.encode()
        self.keys.live = (self.prefix + b".live", b"fixture-user")
        self.keys.store = self.prefix + b".saved"
        self.sec = self.keys.sec
        ptr = C.c_void_p
        self.sec.SecKeychainSetUserInteractionAllowed.argtypes = [C.c_bool]
        self.keys.check(self.sec.SecKeychainSetUserInteractionAllowed(False))
        self.sec.SecKeychainAddGenericPassword.argtypes = [
            ptr, C.c_uint32, C.c_char_p, C.c_uint32, C.c_char_p, C.c_uint32, C.c_char_p, C.POINTER(ptr)]
        self.sec.SecKeychainItemDelete.argtypes = [ptr]
        self.sec.SecKeychainFindGenericPassword.argtypes = [
            ptr, C.c_uint32, C.c_char_p, C.c_uint32, C.c_char_p, ptr, ptr, C.POINTER(ptr)]
        self.keys.credential = self.slot_credential
        self.runtime = Mock(spec=ag.Runtime)
        self.runtime.stop.return_value = True
        self.accounts = ag.Accounts(self.keys, self.runtime, Path(self.directory.name))
        mock_collect = patch.object(usage, "collect_credential", side_effect=self.fixture_report)
        self.reader = mock_collect.start()
        self.addCleanup(mock_collect.stop)

    def slot_payload(self, slot):
        service, user = slot
        assert service.startswith(self.prefix)
        data, size = C.c_void_p(), C.c_uint32()
        self.keys.check(self.sec.SecKeychainFindGenericPassword(
            None, len(service), service, len(user), user, C.byref(size), C.byref(data), None))
        try:
            return C.string_at(data, size.value)
        finally:
            self.sec.SecKeychainItemFreeContent(None, data)

    def slot_credential(self, slot):
        raw = self.slot_payload(slot).decode("utf-8", errors="replace")
        return {"token": {"refresh_token": raw}, "id_token_email": f"{raw}@example.test"}

    def fixture_report(self, credential, *, cached_email=None, cached_project=None, timeout=14):
        email = credential.get("id_token_email") or cached_email or "unnamed@example.test"
        groups = usage.parse_groups({"groups": [{"name": "Gemini Models", "buckets": [
            {"window": "weekly", "remaining_fraction": 0.51}, {"window": "5h", "remaining_fraction": 0}]}]})
        return {"usage": groups, "credits": 0, "profile": {"email": email, "plan": "Google AI Pro"}}

    def make_login(self, value, comment=b""):
        name, user = self.keys.live
        assert name.startswith(self.prefix)
        ref = C.c_void_p()
        self.keys.check(self.sec.SecKeychainAddGenericPassword(
            None, len(name), name, len(user), user, len(value), value, C.byref(ref)))
        self.addCleanup(self.keys.release, ref)
        self.addCleanup(lambda: self.keys.check(self.sec.SecKeychainItemDelete(ref)))
        if comment:
            raw = ag.attributes([(b"icmt", comment)])
            attrs = ag._Attrs(1, raw)
            self.keys.check(self.sec.SecKeychainItemModifyAttributesAndData(ref, C.byref(attrs), 0, None))
        return ref

    def live_payload(self):
        return self.slot_payload(self.keys.live)

    def command(self, action, alias=None):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            self.accounts.run(action, alias)
        return out.getvalue()

    def enroll_two(self):
        first = self.make_login(b"fixture-A", b"native note")
        self.command("add", "Personal")
        self.command("add", "work")
        self.assertTrue(self.accounts.pending_file.exists())
        self.make_login(b"fixture-B")
        self.assertEqual(self.command("current").strip(), "work")
        return first

    def test_two_logins_switch_instantly_and_preserve_refresh(self):
        first = self.enroll_two()
        self.assertEqual(self.runtime.login.call_count, 1)
        self.reader.reset_mock()
        self.command("switch", "Personal")
        self.reader.assert_not_called()
        self.assertEqual(self.live_payload(), b"fixture-A")
        refreshed = C.create_string_buffer(b"rotated-fixture-A")
        self.keys.check(self.sec.SecKeychainItemModifyAttributesAndData(
            first, None, len(refreshed) - 1, C.cast(refreshed, C.c_void_p)))
        self.command("switch", "work")
        self.assertEqual(self.live_payload(), b"fixture-B")
        self.command("switch", "Personal")
        self.assertEqual(self.live_payload(), b"rotated-fixture-A")
        self.assertEqual(self.keys._attribute(first, b"icmt").splitlines()[0], b"native note")
        listing = self.command("list")
        self.assertIn("* Personal", listing)
        self.assertIn("rotated-fixture-A@example.test", listing)
        self.assertIn("fixture-B@example.test", listing)
        self.assertNotIn("缓存", listing)
        self.assertEqual(self.runtime.login.call_count, 1)
        self.assertFalse(self.accounts.pending_file.exists())

    def test_parallel_live_query_refreshes_both_active_and_parked_accounts_without_switching(self):
        self.enroll_two()
        self.accounts.usage.forget("Personal")
        self.accounts.usage.forget("work")
        self.reader.reset_mock()
        self.runtime.reset_mock()
        with contextlib.redirect_stdout(io.StringIO()) as out:
            self.accounts.run("list", force=True)
        self.assertEqual(self.reader.call_count, 2)
        rendered = out.getvalue()
        self.assertIn("fixture-A@example.test", rendered)
        self.assertIn("fixture-B@example.test", rendered)
        self.assertIn("Google AI Pro", rendered)
        self.assertNotIn("未采集", rendered)
        self.assertEqual(self.keys.current(), (True, "work"))
        self.runtime.stop.assert_not_called()
        self.reader.reset_mock()
        self.command("list")
        self.reader.assert_not_called()
        with contextlib.redirect_stdout(io.StringIO()) as cached_out:
            self.accounts.run("list", cached=True)
        self.assertIn("缓存", cached_out.getvalue())
        self.reader.assert_not_called()

    def test_json_overview_includes_active_and_parked_accounts(self):
        self.enroll_two()
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            self.accounts.run("list", force=True, as_json=True)
        payload = json.loads(out.getvalue())
        self.assertEqual(payload["active"], "work")
        self.assertIsNone(payload["pending"])
        self.assertEqual([item["alias"] for item in payload["accounts"]], ["work", "Personal"])
        self.assertTrue(payload["accounts"][0]["active"])
        self.assertFalse(payload["accounts"][1]["active"])
        self.assertEqual(payload["accounts"][1]["email"], "fixture-A@example.test")
        self.assertEqual(payload["accounts"][0]["groups"][0]["name"], "Gemini")

    def test_switch_while_waiting_and_typo_do_not_lose_the_previous_account(self):
        self.make_login(b"A")
        self.command("add", "a")
        self.command("add", "b")
        self.assertIn("等待", self.command("list"))
        self.runtime.reset_mock()
        with self.assertRaises(ag.Error):
            self.command("switch", "typo")
        self.runtime.stop.assert_not_called()
        self.command("switch", "a")
        self.assertEqual(self.live_payload(), b"A")
        self.assertFalse(self.accounts.pending_file.exists())
        self.runtime.login.assert_not_called()

    def test_denial_restores_previous_item(self):
        self.enroll_two()
        activate = self.keys.activate

        def deny_target(alias):
            if alias == "Personal":
                raise ag.Error("denied")
            activate(alias)

        with patch.object(self.keys, "activate", side_effect=deny_target), self.assertRaises(ag.Error):
            self.command("switch", "Personal")
        self.assertEqual(self.live_payload(), b"fixture-B")
        self.assertEqual(self.keys.aliases(), {"Personal"})

    def test_interrupted_between_moves_leaves_both_accounts_recoverable(self):
        self.enroll_two()
        self.keys.park("work")
        self.assertEqual(self.keys.aliases(), {"Personal", "work"})
        self.command("switch", "Personal")
        self.assertEqual(self.live_payload(), b"fixture-A")
        self.runtime.login.assert_called_once()

    def test_do_not_overwrite_unmanaged_login_or_duplicate_alias(self):
        self.enroll_two()
        self.keys.park("work")
        self.make_login(b"unmanaged")
        for action in ("switch", "add"):
            with self.assertRaises(ag.Error):
                self.command(action, "Personal")
        self.assertEqual(self.live_payload(), b"unmanaged")
        self.command("add", "third")
        self.assertEqual(self.keys.current(), (True, "third"))

    def test_first_add_and_switch_to_current_do_not_quit_or_open_login(self):
        self.make_login(b"A")
        self.command("add", "X")
        self.command("switch", "X")
        self.command("add", "X")
        self.assertFalse(self.runtime.mock_calls)

    def test_no_existing_login_cancel_retry_and_new_case_sensitive_alias(self):
        self.command("add", "x")
        with self.assertRaises(ag.Error):
            self.command("add", "X")
        self.command("cancel")
        self.command("add", "X")
        self.make_login(b"upper")
        self.command("current")
        self.command("add", "x")
        self.make_login(b"lower")
        self.command("switch", "X")
        self.assertEqual(self.live_payload(), b"upper")
        self.command("switch", "x")
        self.assertEqual(self.live_payload(), b"lower")

    def test_failed_enrollment_and_cancel_both_restore_previous(self):
        self.make_login(b"A")
        self.command("add", "a")
        self.runtime.login.side_effect = OSError("could not open app")
        with self.assertRaises(OSError):
            self.command("add", "b")
        self.assertEqual(self.keys.current(), (True, "a"))
        self.runtime.login.side_effect = None
        self.command("add", "b")
        self.command("cancel")
        self.assertEqual(self.keys.current(), (True, "a"))
        self.assertEqual(self.live_payload(), b"A")

    def test_refused_quit_keeps_live_credential_and_noop_does_not_restart(self):
        self.enroll_two()
        self.runtime.stop.side_effect = ag.Error("busy")
        with self.assertRaises(ag.Error):
            self.command("switch", "Personal")
        self.assertEqual(self.live_payload(), b"fixture-B")
        self.runtime.reset_mock()
        self.command("switch", "work")
        self.runtime.stop.assert_not_called()

    def test_closed_app_stays_closed_during_a_switch(self):
        self.enroll_two()
        self.runtime.reset_mock()
        self.runtime.stop.return_value = False
        self.command("switch", "Personal")
        self.runtime.open_app.assert_not_called()
        self.runtime.login.assert_not_called()

    def test_login_changed_during_quit_is_not_overwritten(self):
        self.enroll_two()

        def finish_another_login():
            self.keys.park("work")
            self.make_login(b"outside")
            return True

        self.runtime.stop.side_effect = finish_another_login
        with self.assertRaisesRegex(ag.Error, "登录已改变"):
            self.command("switch", "Personal")
        self.assertEqual(self.live_payload(), b"outside")
        self.assertEqual(self.keys.aliases(), {"Personal", "work"})

    def test_occupied_native_slot_is_not_overwritten(self):
        self.enroll_two()
        with self.assertRaisesRegex(ag.Error, "已有登录"):
            self.keys.activate("Personal")
        self.assertEqual(self.live_payload(), b"fixture-B")
        self.assertEqual(self.keys.aliases(), {"Personal"})

    def test_cli_dispatch_json_and_interprocess_lock(self):
        path = Path(self.directory.name)

        def main(*args):
            env_patch = {"CODEX_AC_HOME": str(path / ".codex-ac")}
            with patch.dict(os.environ, env_patch), patch.object(sys, "argv", ["ca", "ag", *args]), \
                    patch.object(ag, "Keychain", return_value=self.keys), patch.object(ag, "Runtime", return_value=self.runtime):
                with self.assertRaises(SystemExit) as exit_status, contextlib.redirect_stdout(io.StringIO()) as out:
                    runpy.run_path(str(ROOT / "codex-auth/lib/codex-ac.py"), run_name="__main__")
                return exit_status.exception.code, out.getvalue()

        self.make_login(b"first")
        self.assertEqual(main("add", "first")[0], 0)
        self.assertEqual(main("add", "second")[0], 0)
        self.make_login(b"second")
        self.assertIn("* second", main("ll")[1])
        code, raw_json = main("--cached", "--json")
        self.assertEqual(code, 0)
        parsed = json.loads(raw_json)
        self.assertEqual([a["alias"] for a in parsed["accounts"]], ["second", "first"])
        self.reader.reset_mock()
        code, active_json = main("ll", "--active-only", "--refresh", "--json")
        self.assertEqual(code, 0)
        active_parsed = json.loads(active_json)
        self.assertEqual([a["alias"] for a in active_parsed["accounts"]], ["second"])
        self.assertEqual(self.reader.call_count, 1)
        lock = path / ".codex-ac" / "antigravity" / "account.lock"
        with lock.open("r") as owner:
            fcntl.flock(owner, fcntl.LOCK_EX)
            self.assertIn("另一个", main("s", "first")[0])
        self.assertEqual(self.live_payload(), b"second")
        self.assertEqual(main("s", "first")[0], 0)
        self.assertEqual(self.live_payload(), b"first")

    def test_keyboard_interrupt_during_login_restores_original(self):
        self.make_login(b"first")
        self.command("add", "first")
        self.runtime.login.side_effect = KeyboardInterrupt
        with self.assertRaises(KeyboardInterrupt):
            self.command("add", "second")
        self.assertEqual(self.keys.current(), (True, "first"))
        self.assertFalse(self.accounts.pending_file.exists())

    def test_cached_does_not_finalize_native_enrollment_or_query(self):
        self.command("add", "work")
        self.make_login(b"work")
        with contextlib.redirect_stdout(io.StringIO()) as out:
            self.accounts.run("list", cached=True)
        self.assertIn("等待", out.getvalue())
        self.assertEqual(self.keys.current(), (True, None))
        self.reader.assert_not_called()

    def test_pending_login_has_live_and_cached_quota_without_keychain_mutation(self):
        self.make_login(b"first")
        self.command("add", "first")
        self.command("add", "second")
        self.make_login(b"second")
        with patch.object(self.keys, "bind", side_effect=AssertionError("list wrote Keychain")), \
                patch.object(self.keys, "park", side_effect=AssertionError("list switched accounts")):
            listing = self.command("list")
            self.assertIn("* second", listing)
            self.assertIn("first@example.test", listing)
            self.assertIn("second@example.test", listing)
            self.assertIn("等待绑定", listing)
            self.reader.reset_mock()
            with contextlib.redirect_stdout(io.StringIO()) as out:
                self.accounts.run("list", cached=True)
            self.assertIn("second@example.test", out.getvalue())
            self.reader.assert_not_called()
            self.assertEqual(self.keys.current(), (True, None))
            self.assertTrue(self.accounts.pending_file.exists())
        self.command("switch", "first")
        self.assertEqual(self.keys.current(), (True, "first"))
        self.assertFalse(self.accounts.pending_file.exists())
        self.assertEqual(self.accounts.usage.load("second")["credits"]["value"], 0)

    def test_offline_refresh_preserves_cache_and_marks_stale(self):
        self.enroll_two()
        self.command("list")
        before = self.accounts.usage.load("work")
        self.reader.side_effect = usage.Unavailable("offline")
        with contextlib.redirect_stderr(io.StringIO()), contextlib.redirect_stdout(io.StringIO()) as out:
            self.accounts.run("list", force=True)
        self.assertIn("!", out.getvalue())
        self.assertEqual(self.accounts.usage.load("work"), before)

    def test_rebind_never_shows_the_last_owner(self):
        self.make_login(b"first")
        self.command("add", "same")
        self.command("list")
        self.assertIn("profile", self.accounts.usage.load("same"))
        self.keys._change(self.keys.live, (self.prefix + b".retired", b"old"), "same", "same")
        self.make_login(b"second")
        self.command("add", "same")
        self.assertEqual(self.accounts.usage.load("same"), {})


class UsageTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(dir=os.environ.get("CODEX_AUTH_TEST_TMPDIR"))
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.store = usage.UsageStore(self.root)
        self.native = {"groups": [
            {"displayName": "Gemini Models", "buckets": [
                {"window": "weekly", "remainingFraction": 0.873, "resetTime": "2026-11-30T10:00:00Z"},
                {"bucketId": "gemini-5h", "remainingFraction": 0, "resetTime": "1970-01-01T00:00:00Z"}]},
            {"displayName": "Claude and GPT models", "buckets": [
                {"window": "5h", "remainingFraction": 1}, {"window": "weekly", "disabled": True}]},
        ]}
        self.groups = usage.parse_groups(self.native)

    def test_direct_http_refresh_with_expired_token_and_gemini_fallback(self):
        state = {"omit_gemini": False}

        class Handler(BaseHTTPRequestHandler):
            def do_POST(self_h):
                if self_h.path == "/oauth/token":
                    body = {
                        "access_token": "fresh-access-token",
                        "expires_in": 3600,
                        "id_token": make_jwt({"email": "live@example.test", "email_verified": True}),
                    }
                elif self_h.path == "/v1internal:loadCodeAssist":
                    assert self_h.headers.get("Authorization") == "Bearer fresh-access-token"
                    body = {
                        "cloudaicompanionProject": "proj-123",
                        "paidTier": {
                            "id": "g1-ultra-tier",
                            "name": "Google AI Ultra",
                            "availableCredits": [{"creditType": "GOOGLE_ONE_AI", "creditAmount": "250"}],
                        },
                    }
                elif self_h.path == "/v1internal:retrieveUserQuotaSummary":
                    if state["omit_gemini"]:
                        body = {"groups": [{"displayName": "Claude and GPT models", "buckets": [
                            {"bucketId": "3p-5h", "window": "5h", "remainingFraction": 1},
                            {"bucketId": "3p-weekly", "window": "weekly", "remainingFraction": 0.75},
                        ]}]}
                    else:
                        body = {
                            "groups": [
                                {"displayName": "Gemini Models", "buckets": [
                                    {"bucketId": "gemini-5h", "window": "5h", "remainingFraction": 0.88, "resetTime": "2026-11-30T16:37:59Z"},
                                    {"bucketId": "gemini-weekly", "window": "weekly", "remainingFraction": 0.254, "resetTime": "2026-12-03T09:47:14Z"},
                                ]},
                                {"displayName": "Claude and GPT models", "buckets": [
                                    {"bucketId": "3p-5h", "window": "5h", "remainingFraction": 1},
                                    {"bucketId": "3p-weekly", "window": "weekly", "remainingFraction": 1},
                                ]},
                            ]
                        }
                elif self_h.path == "/v1internal:fetchAvailableModels":
                    body = {"models": {"gemini-3-pro": {"quotaInfo": {"remainingFraction": 0.62, "resetTime": "2026-12-05T00:00:00Z"}}}}
                else:
                    self_h.send_response(404)
                    self_h.end_headers()
                    return
                raw = json.dumps(body).encode()
                self_h.send_response(200)
                self_h.send_header("Content-Type", "application/json")
                self_h.send_header("Content-Length", str(len(raw)))
                self_h.end_headers()
                self_h.wfile.write(raw)

            def log_message(self_h, *_):
                pass

        server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.addCleanup(server.server_close)
        import threading
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        self.addCleanup(server.shutdown)

        base_url = f"http://127.0.0.1:{server.server_address[1]}"
        cred = {
            "token": {"access_token": "expired", "refresh_token": "r-tok", "expiry": "2020-01-01T00:00:00Z"},
            "auth_method": "consumer",
        }
        with patch.dict(os.environ, {
            "CODEX_AC_TEST_AG_BASE_URL": base_url,
            "AGY_AUTH_CLIENT_ID": "test-client-id",
            "AGY_AUTH_CLIENT_SECRET": "test-client-secret",
        }):
            report = usage.collect_credential(cred)
            self.assertEqual(report["profile"], {"email": "live@example.test", "plan": "Google AI Ultra"})
            self.assertEqual(report["credits"], 250)
            self.assertEqual(len(report["usage"]), 2)
            state["omit_gemini"] = True
            fallback_report = usage.collect_credential(cred)
            self.assertEqual([g["name"] for g in fallback_report["usage"]], ["Gemini Models", "Claude and GPT models"])

    def test_narrow_terminal_shows_both_groups_without_wrapping_a_wide_table(self):
        snapshot = {"usage": {"at": 1000, "value": self.groups}, "credits": {"at": 1000, "value": 0},
                    "profile": {"at": 1000, "value": {"email": "sample@example.test", "plan": "Google AI Pro"}}}
        with contextlib.redirect_stdout(io.StringIO()) as out, patch.object(out, "isatty", return_value=True), \
                patch.object(usage.shutil, "get_terminal_size", return_value=os.terminal_size((80, 25))):
            usage.print_overview([("work", snapshot, {})], "work", None)
        rendered = out.getvalue()
        for label in ["* work", "sample@example.test", "Google AI Pro", "Credits 0", "WEEK LEFT", "Gemini", "Claude/GPT"]:
            self.assertIn(label, rendered)
        self.assertLessEqual(max(map(len, rendered.splitlines())), 80)

    def test_windows_are_grouped_by_reported_period_and_reset_times_are_local(self):
        snapshot = {"usage": {"at": 1000, "value": self.groups}, "credits": {"at": 1000, "value": 0}}
        with contextlib.redirect_stdout(io.StringIO()) as out:
            usage.print_overview([("work", snapshot, {})], "work", None)
        lines = out.getvalue().splitlines()
        self.assertEqual(len(lines), 3)
        self.assertIn("* work", lines[1])
        self.assertLess(lines[1].index("0%"), lines[1].index("87.3%"))
        local = dt.datetime.fromisoformat("2026-11-30T10:00:00+00:00").astimezone().strftime("%m/%d %H:%M")
        self.assertIn(local, lines[1])
        self.assertIn("100%", lines[2])
        self.assertIn("disabled", lines[2])
        self.assertNotIn("1970", lines[1])
        self.assertNotIn("0% (", lines[1])

    def test_missing_amount_zero_and_near_full_are_not_confused(self):
        self.assertEqual(usage.quota_cell({}), "?")
        self.assertEqual(usage.quota_cell({"remaining_amount": 0}), "0")
        self.assertEqual(usage.quota_cell({"remaining_fraction": 0.00012}), "<0.1%")
        self.assertEqual(usage.quota_cell({"remaining_fraction": 0.99999}), ">99.9%")
        self.assertEqual(usage.quota_cell({"remaining_fraction": 1.2}), "?")
        weekly_only = usage.parse_groups({"groups": [{"name": "New group", "buckets": [
            {"id": "future-weekly", "remaining_fraction": 0.5}, {"window": "daily", "remaining_fraction": 0.25}]}]})
        self.assertEqual([b["window"] for b in weekly_only[0]["buckets"]], ["weekly"])
        with self.assertRaises(usage.Unavailable):
            usage.parse_groups({"groups": 1})
        with self.assertRaises(usage.Unavailable):
            usage.parse_groups({"groups": [{"name": "Bad\x1b", "buckets": []}]})

    def test_change_during_request_discards_result(self):
        with patch.object(usage, "collect_credential", return_value={"usage": self.groups}):
            snapshot, failures = self.store.refresh_one("first", (b"s", b"a"), lambda: False, lambda _: {})
        self.assertEqual(snapshot, {})
        self.assertIn("account", failures)
        self.assertFalse(self.store.path("first").exists())

    def test_missing_or_wrong_owner_cache_never_displays_another_account(self):
        path = self.store.path("A")
        usage.save_json(path, {"alias": "B", "credits": {"at": 5000, "value": 50}})
        self.assertEqual(self.store.load("A"), {})
        usage.save_json(path, {"alias": "A", "profile": {"at": 5000, "value": {"email": "bad", "plan": {"bad": 1}}},
                              "usage": {"at": 5000, "value": 23}})
        self.assertEqual(self.store.load("A"), {})
        path.write_text("{invalid")
        self.assertEqual(self.store.load("A"), {})
        self.assertEqual(self.store.path("A").stat().st_mode & 0o777, 0o600)


class RuntimeTests(unittest.TestCase):
    def test_native_writers_vs_unrelated_or_child_processes(self):
        desktop = "20 1 /Applications/Antigravity.app/Contents/MacOS/Antigravity\n"
        child = "21 20 /Applications/Antigravity.app/Contents/Resources/bin/language_server\n"
        unrelated = "25 1 /other/tool/language_server\n"
        for extra, expected in (
            ("", (True, False)), ("23 1 /example/agy", (True, True)),
            ("28 1 /example/antigravity/extension/language_server_macos_arm", (True, True)),
        ):
            with self.subTest(extra=extra), patch.object(subprocess, "run", return_value=Mock(
                    stdout=desktop + child + unrelated + extra)):
                self.assertEqual(ag.Runtime._processes(), expected)

    def test_busy_cli_blocks_before_requesting_app_quit(self):
        runtime = ag.Runtime()
        with patch.object(runtime, "_processes", return_value=(True, True)), patch.object(runtime, "_appkit") as ui:
            with self.assertRaises(ag.Error):
                runtime.stop()
            ui.assert_not_called()

    def test_cli_only_enrollment_uses_the_official_interactive_command(self):
        runtime = ag.Runtime()
        with patch.object(runtime, "_appkit", return_value=False), \
                patch.object(ag.shutil, "which", return_value="/example/agy"), patch.object(subprocess, "run") as launch:
            runtime.login()
            launch.assert_called_once_with(["/example/agy", "acp", "--login"], check=True)

    def test_desktop_veto_is_respected(self):
        runtime = ag.Runtime()
        with patch.object(runtime, "_processes", return_value=(True, False)), patch.object(runtime, "_appkit", return_value=False):
            with self.assertRaisesRegex(ag.Error, "未接受"):
                runtime.stop()

    def test_normal_cli_routes_and_rejects_invalid_alias_before_accessing_keychain(self):
        env = {**os.environ, "CODEX_AC_LIB": str(ROOT / "codex-auth/lib"), "PYTHONDONTWRITEBYTECODE": "1"}
        cli = str(ROOT / "codex-auth/bin/codex-ac")
        for cmd in (["ag", "--help"], ["ag", "s", "--help"], ["ag", "add", "--help"], ["s", "--help"]):
            self.assertEqual(subprocess.run([cli, *cmd], env=env, capture_output=True).returncode, 0)
        for invalid in ("../bad", "ends-in-newline\n", "x" * 65):
            result = subprocess.run([cli, "ag", "s", invalid], env=env, capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("别名不合法", result.stderr)

    def test_shared_lock_allows_concurrent_list_while_exclusive_lock_blocks_switch(self):
        with tempfile.TemporaryDirectory() as home:
            lock_dir = Path(home) / "antigravity"
            lock_dir.mkdir(parents=True)
            lock_file = lock_dir / "account.lock"
            with open(lock_file, "a") as reader_handle:
                ag.fcntl.flock(reader_handle, ag.fcntl.LOCK_SH | ag.fcntl.LOCK_NB)
                args = Mock(ag_action="list", alias=None, cached=True, refresh=False, json=True, active_only=True)
                with patch.dict(os.environ, {"CODEX_AC_HOME": home}), \
                        patch.object(ag, "Keychain", return_value=Mock()), \
                        patch.object(ag, "Runtime", return_value=Mock()), \
                        patch.object(ag.Accounts, "run") as run_accounts:
                    ag.run(args)
                run_accounts.assert_called_once()


if __name__ == "__main__":
    unittest.main()
