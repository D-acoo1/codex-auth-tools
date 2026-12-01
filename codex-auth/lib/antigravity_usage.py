from __future__ import annotations

import base64
import concurrent.futures
import datetime as dt
import hashlib
import json
import mmap
import os
import re
import shutil
import sys
import tempfile
import threading
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

MAX_JSON = 512 * 1024
QUOTA_TTL = 60
PROFILE_TTL = 86400

CONSUMER_CLIENT_HASH = "bf00c418024ba6bf606ccdc37120976e41bc429dd1d46ecf16a729aa532626ea"
CONSUMER_SECRET_HASHES = frozenset({
    "1d2f041093fd95aa8995a038c711d50a7960da09a505381c09a745d6ad0ecc60",
    "23d89fc5fbce73ed5b9e0cf0ca786bd0eb1bcdff8f65d03dc022d299ad2234b6",
})
GCP_CLIENT_HASH = "69dee430c4e956f6b672b99a846566d6a86814999fc3b3b050697c0d65ea80c3"
GCP_SECRET_HASHES = frozenset({
    "a2ddedc84850a9c48b7e01d61700848083bf0e10fb8d6c99c496803e8b48ced0",
})

_OAUTH_LOCK = threading.Lock()
_OAUTH_CLIENTS: dict[str, tuple[str, str]] = {}


class Unavailable(Exception):
    pass


def text_field(value, limit):
    if isinstance(value, str) and 0 < len(value.strip()) <= limit and value.isprintable():
        return value.strip()
    return None


def number(value, maximum=None):
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return None
    if not 0 <= value <= (maximum if maximum is not None else 10**18):
        return None
    return value


def integer_amount(value):
    if isinstance(value, bool):
        return None
    if isinstance(value, int):
        return value if 0 <= value <= 10**18 else None
    if isinstance(value, str) and value.strip().isdigit():
        parsed = int(value.strip())
        return parsed if 0 <= parsed <= 10**18 else None
    return None


def normalize_timestamp(raw):
    if not isinstance(raw, str) or not raw.strip():
        return None
    try:
        parsed = dt.datetime.fromisoformat(raw.strip().replace("Z", "+00:00"))
        if parsed.tzinfo and parsed.timestamp() > 0:
            return parsed.isoformat()
    except (OSError, OverflowError, ValueError):
        pass
    return None


def parse_groups(data):
    result = []
    groups = data.get("groups") if isinstance(data, dict) else None
    if not isinstance(groups, list):
        raise Unavailable("官方额度报告缺少模型组")
    for group in groups:
        if not isinstance(group, dict) or not isinstance(group.get("buckets"), list):
            continue
        name = text_field(group.get("name") or group.get("displayName"), 100)
        if not name:
            continue
        windows = {}
        for bucket in group["buckets"]:
            if not isinstance(bucket, dict):
                continue
            window = bucket.get("window")
            if not window:
                raw_id = bucket.get("id") or bucket.get("bucketId") or ""
                window = str(raw_id).rsplit("-", 1)[-1]
            if window not in ("5h", "weekly"):
                continue
            fraction = number(
                bucket["remaining_fraction"] if "remaining_fraction" in bucket else bucket.get("remainingFraction"),
                1,
            )
            amount = number(
                bucket["remaining_amount"] if "remaining_amount" in bucket else bucket.get("remainingAmount")
            )
            disabled = bucket.get("disabled") is True
            if fraction is None and amount is None and not disabled:
                continue
            reset = normalize_timestamp(bucket.get("reset_time") or bucket.get("resetTime"))
            windows[window] = {
                "window": window,
                "remaining_fraction": fraction,
                "remaining_amount": amount,
                "disabled": disabled,
                "reset_time": reset,
            }
        if windows:
            result.append({"name": name, "buckets": list(windows.values())})
    if not result:
        raise Unavailable("官方额度报告没有可识别的窗口")
    return result


def gemini_group_from_models(models_payload, now_ts):
    models = models_payload.get("models") if isinstance(models_payload, dict) else None
    if not isinstance(models, dict):
        return None
    for model_id, info in models.items():
        if not isinstance(model_id, str) or "gemini" not in model_id.lower() or not isinstance(info, dict):
            continue
        quota = info.get("quotaInfo")
        if not isinstance(quota, dict):
            continue
        fraction = number(quota.get("remainingFraction"), 1)
        if fraction is None:
            continue
        reset = normalize_timestamp(quota.get("resetTime"))
        window = "weekly"
        if reset:
            try:
                delta = dt.datetime.fromisoformat(reset).timestamp() - now_ts
                if delta <= 5 * 3600 + 600:
                    window = "5h"
            except (OSError, ValueError):
                pass
        return {
            "name": "Gemini Models",
            "buckets": [{
                "window": window,
                "remaining_fraction": fraction,
                "remaining_amount": None,
                "disabled": False,
                "reset_time": reset,
            }],
        }
    return None


def profile_fields(payload):
    if not isinstance(payload, dict):
        return None
    email = text_field(payload.get("email"), 254)
    if not email or not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", email):
        return None
    return {"email": email, "plan": text_field(payload.get("plan_tier") or payload.get("plan"), 100)}


def decode_jwt_email(token_text):
    if not isinstance(token_text, str):
        return None
    parts = token_text.split(".")
    if len(parts) != 3:
        return None
    segment = parts[1] + "=" * ((4 - len(parts[1]) % 4) % 4)
    try:
        claims = json.loads(base64.urlsafe_b64decode(segment))
    except (ValueError, UnicodeDecodeError):
        return None
    if not isinstance(claims, dict):
        return None
    if claims.get("email_verified") is False:
        return None
    email = text_field(claims.get("email"), 254)
    if email and re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", email):
        return email
    return None


def save_json(path, value):
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", encoding="utf-8", dir=path.parent, delete=False) as out:
        staged = Path(out.name)
        try:
            os.chmod(staged, 0o600)
            json.dump(value, out, ensure_ascii=False, allow_nan=False, separators=(",", ":"))
            out.flush()
            os.fsync(out.fileno())
            os.replace(staged, path)
        finally:
            staged.unlink(missing_ok=True)


def read_json(path):
    with path.open("rb") as src:
        data = src.read(MAX_JSON + 1)
    if len(data) > MAX_JSON:
        raise ValueError("oversized report")
    result = json.loads(data)
    if not isinstance(result, dict):
        raise ValueError("invalid report")
    return result


def _resolve_agy_binary():
    candidates = [
        os.environ.get("AGY_AUTH_AGY_PATH", "").strip(),
        shutil.which("agy") or "",
        str(Path.home() / ".local" / "bin" / "agy"),
        "/opt/homebrew/bin/agy",
        "/usr/local/bin/agy",
    ]
    target = next((Path(c) for c in candidates if c and Path(c).is_file()), None)
    if not target:
        return None
    seen = set()
    for _ in range(3):
        resolved = target.resolve()
        if resolved in seen or not resolved.is_file():
            break
        seen.add(resolved)
        with resolved.open("rb") as handle:
            head = handle.read(4096)
        if not head.startswith(b"#!"):
            return resolved
        match = re.search(rb"(?:^|\n)\s*exec\s+([^\s\"'#]+)", head)
        if not match:
            break
        nxt = Path(match.group(1).decode("utf-8", errors="ignore"))
        target = nxt if nxt.is_absolute() else (resolved.parent / nxt)
    return target if target.is_file() else None


def _oauth_pair(auth_method):
    method = "gcp" if str(auth_method or "").strip().lower() == "gcp" else "consumer"
    env_id = os.environ.get("AGY_AUTH_GCP_CLIENT_ID" if method == "gcp" else "AGY_AUTH_CLIENT_ID", "").strip()
    env_sec = os.environ.get("AGY_AUTH_GCP_CLIENT_SECRET" if method == "gcp" else "AGY_AUTH_CLIENT_SECRET", "").strip()
    if env_id and env_sec:
        return env_id, env_sec
    with _OAUTH_LOCK:
        if method in _OAUTH_CLIENTS:
            return _OAUTH_CLIENTS[method]
        binary = _resolve_agy_binary()
        if not binary:
            raise Unavailable("未找到 agy，无法刷新过期凭据")
        suffix = b".apps.googleusercontent.com"
        prefix = b"".join((b"GOC", b"SPX-"))
        wanted_ids = {CONSUMER_CLIENT_HASH: "consumer", GCP_CLIENT_HASH: "gcp"}
        found_ids: dict[str, str] = {}
        found_secs: dict[str, str] = {}
        with binary.open("rb") as handle, mmap.mmap(handle.fileno(), 0, access=mmap.ACCESS_READ) as buf:
            size = len(buf)
            pos = 0
            while len(found_ids) < 2:
                idx = buf.find(suffix, pos)
                if idx < 0:
                    break
                start = max(0, idx - 128)
                chunk = buf[start:idx]
                i = len(chunk)
                while i > 0 and (97 <= chunk[i - 1] <= 122 or 48 <= chunk[i - 1] <= 57 or chunk[i - 1] == 45):
                    i -= 1
                stem = chunk[i:]
                for length in range(40, len(stem) + 1):
                    cand_bytes = stem[-length:] + suffix
                    kind = wanted_ids.get(hashlib.sha256(cand_bytes).hexdigest())
                    if kind and kind not in found_ids:
                        found_ids[kind] = cand_bytes.decode("ascii")
                pos = idx + len(suffix)
            pos = 0
            while len(found_secs) < 2:
                idx = buf.find(prefix, pos)
                if idx < 0:
                    break
                chunk = buf[idx:min(size, idx + 128)]
                end = len(prefix)
                while end < len(chunk) and (
                    65 <= chunk[end] <= 90 or 97 <= chunk[end] <= 122 or 48 <= chunk[end] <= 57 or chunk[end] in (45, 95)
                ):
                    end += 1
                raw = chunk[:end]
                for length in range(20, len(raw) + 1):
                    cand_bytes = raw[:length]
                    digest = hashlib.sha256(cand_bytes).hexdigest()
                    if digest in CONSUMER_SECRET_HASHES and "consumer" not in found_secs:
                        found_secs["consumer"] = cand_bytes.decode("ascii")
                    elif digest in GCP_SECRET_HASHES and "gcp" not in found_secs:
                        found_secs["gcp"] = cand_bytes.decode("ascii")
                pos = idx + end
        for kind in ("consumer", "gcp"):
            if kind in found_ids and kind in found_secs:
                _OAUTH_CLIENTS[kind] = (found_ids[kind], found_secs[kind])
        if method not in _OAUTH_CLIENTS:
            raise Unavailable("未能从本机 agy 识别 OAuth 客户端配置")
        return _OAUTH_CLIENTS[method]


def _build_opener():
    proxy = (
        os.environ.get("CODEX_AC_USAGE_PROXY")
        or os.environ.get("HTTPS_PROXY")
        or os.environ.get("https_proxy")
        or ""
    ).strip()
    if proxy:
        return urllib.request.build_opener(urllib.request.ProxyHandler({"http": proxy, "https": proxy}))
    return urllib.request.build_opener()


def _http_json(opener, method, url, *, headers=None, body_bytes=None, timeout=12):
    req = urllib.request.Request(url, data=body_bytes, headers=headers or {}, method=method)
    try:
        with opener.open(req, timeout=timeout) as resp:
            raw = resp.read(MAX_JSON + 1)
    except urllib.error.HTTPError as exc:
        if exc.code in (401, 403):
            raise Unavailable(f"Google 拒绝访问（HTTP {exc.code}），请重新登录该账号") from None
        raise Unavailable(f"上游请求失败（HTTP {exc.code}）") from None
    except (urllib.error.URLError, TimeoutError, OSError) as exc:
        raise Unavailable("网络请求超时或不可达") from exc
    if len(raw) > MAX_JSON:
        raise Unavailable("官方报告过大")
    try:
        parsed = json.loads(raw)
    except ValueError as exc:
        raise Unavailable("官方报告格式无效") from exc
    if not isinstance(parsed, dict):
        raise Unavailable("官方报告格式不兼容")
    return parsed


def _token_fresh(token_obj, now_ts):
    access = token_obj.get("access_token")
    if not isinstance(access, str) or not access.strip():
        return False
    expiry = token_obj.get("expiry")
    if isinstance(expiry, str) and expiry.strip():
        try:
            exp_ts = dt.datetime.fromisoformat(expiry.strip().replace("Z", "+00:00")).timestamp()
            return exp_ts - now_ts > 60
        except (OSError, ValueError):
            pass
    millis = token_obj.get("expiry_date")
    if isinstance(millis, (int, float)) and not isinstance(millis, bool) and millis > 0:
        return (millis / 1000.0) - now_ts > 60
    return False


def _extract_plan_and_credits(assist, fallback_tier):
    paid = assist.get("paidTier") if isinstance(assist.get("paidTier"), dict) else None
    curr = assist.get("currentTier") if isinstance(assist.get("currentTier"), dict) else None
    ineligible = assist.get("ineligibleTiers")
    restricted = isinstance(ineligible, list) and len(ineligible) > 0

    plan = None
    if paid:
        plan = text_field(paid.get("name") or paid.get("id"), 100)
    if not plan and curr:
        curr_id = str(curr.get("id") or "").strip().lower()
        curr_name = text_field(curr.get("name"), 100)
        if curr_id == "free-tier" or (curr_name and curr_name.lower() == "antigravity"):
            plan = "Free"
        else:
            plan = curr_name or text_field(curr.get("id"), 100)
        if plan and restricted:
            plan = f"{plan} (Restricted)"
    if not plan:
        allowed = assist.get("allowedTiers")
        if isinstance(allowed, list):
            for entry in allowed:
                if isinstance(entry, dict) and entry.get("isDefault") is True:
                    plan = text_field(entry.get("name") or entry.get("id"), 100)
                    break
    if not plan:
        plan = text_field(fallback_tier, 100)

    credits = None
    for tier_obj in (paid, curr):
        if not tier_obj:
            continue
        avail = tier_obj.get("availableCredits")
        if isinstance(avail, list):
            total = 0
            for item in avail:
                if isinstance(item, dict):
                    amt = integer_amount(item.get("creditAmount", 0))
                    if amt is not None:
                        total += amt
            credits = total
            break
    if credits is None and (paid is not None or curr is not None):
        credits = 0
    return plan, credits


def collect_credential(credential, *, cached_email=None, cached_project=None, timeout=14):
    if not isinstance(credential, dict):
        raise Unavailable("登录凭据无效")
    token_obj = credential.get("token")
    if not isinstance(token_obj, dict):
        raise Unavailable("登录凭据缺少令牌")
    auth_method = str(credential.get("auth_method") or "consumer").strip().lower()
    opener = _build_opener()
    deadline = time.monotonic() + timeout

    email = (
        text_field(credential.get("id_token_email"), 254)
        or decode_jwt_email(credential.get("id_token"))
        or decode_jwt_email(token_obj.get("id_token"))
    )

    test_base = os.environ.get("CODEX_AC_TEST_AG_BASE_URL", "").strip().rstrip("/")
    token_url = f"{test_base}/oauth/token" if test_base else "https://oauth2.googleapis.com/token"
    userinfo_url = f"{test_base}/oauth/userinfo" if test_base else "https://www.googleapis.com/oauth2/v1/userinfo"

    now_ts = time.time()
    if _token_fresh(token_obj, now_ts):
        access_token = token_obj["access_token"].strip()
    else:
        refresh_token = token_obj.get("refresh_token")
        if not isinstance(refresh_token, str) or not refresh_token.strip():
            raise Unavailable("登录令牌已过期且无续期凭据，请重新登录")
        client_id, client_secret = _oauth_pair(auth_method)
        form = urllib.parse.urlencode({
            "client_id": client_id,
            "client_secret": client_secret,
            "refresh_token": refresh_token.strip(),
            "grant_type": "refresh_token",
        }).encode("utf-8")
        refreshed = _http_json(
            opener,
            "POST",
            token_url,
            headers={"Content-Type": "application/x-www-form-urlencoded", "Accept": "application/json"},
            body_bytes=form,
            timeout=max(2, min(10, deadline - time.monotonic())),
        )
        access_token = text_field(refreshed.get("access_token"), 4096)
        if not access_token:
            raise Unavailable("刷新登录令牌未返回有效凭据")
        if not email:
            email = decode_jwt_email(refreshed.get("id_token"))

    if not email and cached_email and re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", cached_email):
        email = cached_email
    if not email:
        try:
            info = _http_json(
                opener,
                "GET",
                userinfo_url,
                headers={"Authorization": f"Bearer {access_token}", "Accept": "application/json"},
                timeout=max(2, min(5, deadline - time.monotonic())),
            )
            candidate = text_field(info.get("email"), 254)
            if candidate and re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", candidate):
                email = candidate
        except Unavailable:
            pass

    if test_base:
        endpoints = [f"{test_base}/v1internal"]
    elif auth_method == "gcp":
        endpoints = ["https://cloudcode-pa.googleapis.com/v1internal"]
    else:
        endpoints = [
            "https://daily-cloudcode-pa.googleapis.com/v1internal",
            "https://cloudcode-pa.googleapis.com/v1internal",
        ]

    headers = {
        "Authorization": f"Bearer {access_token}",
        "Content-Type": "application/json",
        "Accept": "application/json",
        "User-Agent": os.environ.get(
            "AGY_USAGE_USER_AGENT",
            "antigravity/hub/2.36.0 (aidev_client; os_type=darwin; arch=arm64)",
        ),
    }

    project_hint = text_field(credential.get("project_id"), 128) or text_field(cached_project, 128)
    lca_body = {"metadata": {"ideType": "ANTIGRAVITY"}}
    if project_hint:
        lca_body["cloudaicompanionProject"] = project_hint

    def fetch_assist():
        err = None
        for ep in endpoints:
            try:
                data = _http_json(
                    opener,
                    "POST",
                    f"{ep}:loadCodeAssist",
                    headers=headers,
                    body_bytes=json.dumps(lca_body).encode("utf-8"),
                    timeout=max(2, min(10, deadline - time.monotonic())),
                )
                return data, ep
            except Unavailable as exc:
                err = exc
        raise err or Unavailable("未能读取账号套餐状态")

    def fetch_groups_for(project_id, preferred_ep):
        summary_req = {"project": project_id} if project_id else {}
        err = None
        for ep in [preferred_ep, *[e for e in endpoints if e != preferred_ep]]:
            try:
                summary = _http_json(
                    opener,
                    "POST",
                    f"{ep}:retrieveUserQuotaSummary",
                    headers=headers,
                    body_bytes=json.dumps(summary_req).encode("utf-8"),
                    timeout=max(2, min(10, deadline - time.monotonic())),
                )
                parsed_groups = parse_groups(summary)
                if not any("gemini" in g["name"].lower() for g in parsed_groups):
                    try:
                        models_resp = _http_json(
                            opener,
                            "POST",
                            f"{ep}:fetchAvailableModels",
                            headers=headers,
                            body_bytes=json.dumps(summary_req).encode("utf-8"),
                            timeout=max(2, min(6, deadline - time.monotonic())),
                        )
                        gemini = gemini_group_from_models(models_resp, time.time())
                        if gemini:
                            parsed_groups.insert(0, gemini)
                    except Unavailable:
                        pass
                return parsed_groups
            except Unavailable as exc:
                err = exc
        raise err or Unavailable("未能读取模型额度")

    if project_hint:
        with concurrent.futures.ThreadPoolExecutor(max_workers=2) as rpc_pool:
            assist_fut = rpc_pool.submit(fetch_assist)
            groups_fut = rpc_pool.submit(fetch_groups_for, project_hint, endpoints[0])
            assist, active_endpoint = assist_fut.result()
            raw_proj = assist.get("cloudaicompanionProject")
            project = text_field(raw_proj.get("id"), 128) if isinstance(raw_proj, dict) else text_field(raw_proj, 128)
            project = project or project_hint
            try:
                groups = groups_fut.result()
            except Unavailable:
                if project != project_hint:
                    groups = fetch_groups_for(project, active_endpoint)
                else:
                    raise
    else:
        assist, active_endpoint = fetch_assist()
        raw_proj = assist.get("cloudaicompanionProject")
        project = text_field(raw_proj.get("id"), 128) if isinstance(raw_proj, dict) else text_field(raw_proj, 128)
        groups = fetch_groups_for(project, active_endpoint)

    plan, credits = _extract_plan_and_credits(assist, credential.get("tier_display_name"))

    result = {"usage": groups}
    if credits is not None:
        result["credits"] = credits
    if email:
        result["profile"] = {"email": email, "plan": plan}
    return result


class UsageStore:
    def __init__(self, directory):
        self.directory = directory / "usage"

    def path(self, alias):
        return self.directory / (alias.encode("ascii").hex() + ".json")

    def forget(self, alias):
        self.path(alias).unlink(missing_ok=True)

    def load(self, alias):
        if not alias:
            return {}
        try:
            snapshot = read_json(self.path(alias))
        except (OSError, RecursionError, ValueError):
            return {}
        if snapshot.get("alias") != alias:
            return {}
        valid = {}
        for key in ("usage", "credits", "profile"):
            entry = snapshot.get(key)
            if not isinstance(entry, dict) or not number(entry.get("at")):
                continue
            val = entry.get("value")
            if key == "usage":
                try:
                    val = parse_groups({"groups": val})
                except Unavailable:
                    continue
            elif key == "credits":
                val = number(val)
            else:
                val = profile_fields(val) if isinstance(val, dict) else None
            if val is not None:
                valid[key] = {"at": entry["at"], "value": val}
        return valid

    def _needs_refresh(self, previous, now, force):
        if force:
            return True
        for part, ttl in (("usage", QUOTA_TTL), ("credits", QUOTA_TTL), ("profile", PROFILE_TTL)):
            if part not in previous or not 0 <= now - previous[part]["at"] < ttl:
                return True
        return False

    def refresh_one(self, alias, slot, still_active, credential_loader, *, force=False):
        previous = self.load(alias)
        now = int(time.time())
        if not self._needs_refresh(previous, now, force):
            return previous, {}
        cached_profile = previous.get("profile", {}).get("value", {})
        cached_email = cached_profile.get("email")
        cached_project = cached_profile.get("project")
        failures = {}
        values = {}
        try:
            cred = credential_loader(slot)
            values = collect_credential(cred, cached_email=cached_email, cached_project=cached_project)
        except Exception as exc:
            failures["usage"] = str(exc) if isinstance(exc, Unavailable) or type(exc).__name__ == "Error" else "未能读取账号额度"
        if not still_active():
            return {}, {"account": "查询期间登录已变化，未保存或关联本次数据"}
        snapshot = dict(previous)
        timestamp = int(time.time())
        if "profile" in values and previous.get("profile") and (
            values["profile"]["email"].casefold() != previous["profile"]["value"]["email"].casefold()
        ):
            snapshot = {}
        for key, value in values.items():
            snapshot[key] = {"at": timestamp, "value": value}
        if values and alias:
            try:
                save_json(self.path(alias), {"alias": alias, **snapshot})
            except OSError:
                failures["cache"] = "未能写入额度缓存"
        return snapshot, failures

    def refresh_many(self, targets, credential_loader, *, force=False, quiet=False):
        if not targets:
            return []
        now = int(time.time())
        preloaded = [(alias, slot, verify, self.load(alias)) for alias, slot, verify in targets]
        due_indices = [
            idx for idx, (_, _, _, prev) in enumerate(preloaded)
            if self._needs_refresh(prev, now, force)
        ]
        if not due_indices:
            return [(alias, prev, {}) for alias, _, _, prev in preloaded]
        progress = not quiet and sys.stderr.isatty()
        if progress:
            print("正在同步全部 Antigravity 账号额度…", end="", file=sys.stderr, flush=True)
        results = {idx: (preloaded[idx][3], {}) for idx in range(len(preloaded))}
        try:
            workers = min(6, len(due_indices))
            with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
                future_map = {
                    pool.submit(
                        self.refresh_one,
                        preloaded[idx][0],
                        preloaded[idx][1],
                        preloaded[idx][2],
                        credential_loader,
                        force=force,
                    ): idx
                    for idx in due_indices
                }
                for future, idx in future_map.items():
                    results[idx] = future.result()
        finally:
            if progress:
                print("\r\033[2K", end="", file=sys.stderr, flush=True)
        return [(preloaded[idx][0], results[idx][0], results[idx][1]) for idx in range(len(preloaded))]


def local_time(timestamp):
    try:
        if not timestamp:
            return ""
        moment = (
            dt.datetime.fromisoformat(timestamp)
            if isinstance(timestamp, str)
            else dt.datetime.fromtimestamp(timestamp)
        )
        return moment.astimezone().strftime("%m/%d %H:%M")
    except (ValueError, OSError, OverflowError, TypeError):
        return ""


def short_group_name(raw_name):
    return {
        "Gemini Models": "Gemini",
        "Gemini models": "Gemini",
        "Claude and GPT models": "Claude/GPT",
    }.get(raw_name, raw_name)


def quota_cell(window):
    if not isinstance(window, dict):
        return "?"
    if window.get("disabled") is True:
        return "disabled"
    f = number(window.get("remaining_fraction"), 1)
    if f is not None:
        percent = round(f * 100, 1)
        value = "<0.1%" if f > 0 and percent == 0 else ">99.9%" if f < 1 and percent == 100 else f"{percent:g}%"
    elif number(window.get("remaining_amount")) is not None:
        value = f"{window['remaining_amount']:,}"
    else:
        return "?"
    reset = local_time(window.get("reset_time"))
    return f"{value} ({reset})" if reset else value


def format_overview_json(accounts, active, pending, *, cached=False):
    items = []
    for alias, snapshot, failed in accounts:
        profile = snapshot.get("profile", {}).get("value", {})
        usage_entry = snapshot.get("usage", {})
        groups_raw = usage_entry.get("value") or []
        credits = snapshot.get("credits", {}).get("value")
        groups = []
        for group in groups_raw:
            groups.append({
                "name": short_group_name(group["name"]),
                "buckets": group["buckets"],
            })
        items.append({
            "alias": alias or "(未命名)",
            "active": bool(alias == active),
            "cached": bool(cached),
            "stale": bool(failed),
            "email": profile.get("email"),
            "plan": profile.get("plan"),
            "credits": credits,
            "updated_at": usage_entry.get("at"),
            "groups": groups,
        })
    return json.dumps({
        "active": active,
        "pending": pending,
        "accounts": items,
    }, ensure_ascii=False)


def print_overview(accounts, active, pending, *, cached=False):
    rows = [("", "ALIAS", "ACCOUNT", "PLAN", "MODEL GROUP", "5H LEFT", "WEEK LEFT", "CREDITS", "UPDATED")]
    for alias, snapshot, failed in accounts:
        profile = snapshot.get("profile", {}).get("value", {})
        usage = snapshot.get("usage", {})
        groups = usage.get("value") or [{"name": "?", "buckets": []}]
        credits = snapshot.get("credits", {}).get("value")
        credit_text = f"{credits:,}" if credits is not None else "?"
        if credits is not None and ("credits" in failed or snapshot["credits"]["at"] < usage.get("at", 0)):
            credit_text += "!"
        updated = local_time(usage.get("at"))
        if not updated:
            updated = "未采集"
        elif failed:
            updated += " !"
        elif cached:
            updated += " 缓存"
        for index, group in enumerate(groups):
            windows = {b["window"]: b for b in group["buckets"]}
            name = short_group_name(group["name"])
            first = index == 0
            rows.append((
                "*" if first and alias == active else "",
                (alias or "(未命名)") if first else "",
                profile.get("email", "?") if first else "",
                (profile.get("plan") or "?") if first else "",
                name,
                quota_cell(windows.get("5h")),
                quota_cell(windows.get("weekly")),
                credit_text if first else "",
                updated if first else "",
            ))
    if pending:
        rows.append(("…", pending, "等待 Google 登录", "", "", "", "", "", ""))

    def width(cell):
        return sum(2 if unicodedata.east_asian_width(c) in ("W", "F") else 1 for c in cell)

    widths = [max(map(width, column)) for column in zip(*rows)]
    if sys.stdout.isatty() and sum(widths) + 15 > shutil.get_terminal_size().columns:
        group_width, short_width = widths[4], widths[5]
        for marker, alias, email, plan, group, short, weekly, credits, updated in rows[1:]:
            if alias:
                print(f"{marker or ' '} {alias}  {email}" + (f"  ·  {plan}" if plan else ""))
                if credits:
                    print(f"  Credits {credits}  ·  更新 {updated}")
                    print(f"  {'MODEL GROUP':<{group_width}}  {'5H LEFT':<{short_width}}  WEEK LEFT")
            if group:
                print("  " + group + " " * (group_width - width(group)) + f"  {short:<{short_width}}  {weekly}")
        return
    for row in rows:
        print(row[0].ljust(1) + " " + "  ".join(
            cell + " " * (w - width(cell)) for cell, w in zip(row[1:], widths[1:])
        ).rstrip())
