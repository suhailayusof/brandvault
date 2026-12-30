"""A small client for Supabase (login, database and file storage).

Every request is sent with the logged-in user's own token, so the Row Level
Security rules in Supabase apply to the website exactly as they do to the app.
The secret "service_role" key is never needed.
"""
import os
import time
from urllib.parse import quote

import requests
from flask import session

BUCKET = "assets"
TIMEOUT = 60
_http = requests.Session()
# The shared session must not remember cookies between different users.
_http.cookies.set_policy(__import__("http.cookiejar").cookiejar.DefaultCookiePolicy(allowed_domains=[]))


class SupaError(Exception):
    def __init__(self, message, code=None, status=None):
        super().__init__(message)
        self.message, self.code, self.status = message, code, status


def _url(path):
    return os.environ["SUPABASE_URL"].rstrip("/") + path


def _request(method, path, token=None, headers=None, **kwargs):
    key = os.environ["SUPABASE_KEY"]
    h = {"apikey": key, "Authorization": f"Bearer {token or key}"}
    h.update(headers or {})
    try:
        r = _http.request(method, _url(path), headers=h, timeout=TIMEOUT, **kwargs)
    except requests.RequestException:
        raise SupaError("Something went wrong. Check your internet connection.")
    if r.status_code >= 400:
        try:
            body = r.json()
        except ValueError:
            body = {}
        message = (body.get("message") or body.get("msg")
                   or body.get("error_description") or body.get("error") or r.text[:200])
        raise SupaError(message, body.get("code"), r.status_code)
    return r


# ---------------------------------------------------------------- login
def _remember(data):
    session["access_token"] = data["access_token"]
    session["refresh_token"] = data["refresh_token"]
    session["expires_at"] = time.time() + data.get("expires_in", 3600)
    session["user_id"] = data["user"]["id"]


def sign_in(email, password):
    data = _request("POST", "/auth/v1/token?grant_type=password",
                    json={"email": email, "password": password}).json()
    session.clear()
    _remember(data)


def access_token():
    """The user's token, renewed automatically shortly before it expires."""
    if time.time() > session.get("expires_at", 0) - 60:
        data = _request("POST", "/auth/v1/token?grant_type=refresh_token",
                        json={"refresh_token": session.get("refresh_token")}).json()
        _remember(data)
    return session["access_token"]


def sign_out():
    try:
        _request("POST", "/auth/v1/logout", token=session.get("access_token"))
    except SupaError:
        pass
    session.clear()


# ---------------------------------------------------------------- database
def _db(method, table, params, **kwargs):
    headers = {"Prefer": "return=representation"}
    return _request(method, f"/rest/v1/{table}", token=access_token(),
                    headers=headers, params=params, **kwargs).json()


def select(table, columns="*", filters=(), order=None):
    """filters is a list of (column, "operator.value") pairs, e.g. ("id", "eq.5")."""
    params = [("select", columns.replace(" ", "")), *filters]
    if order:
        params.append(("order", order))
    return _db("GET", table, params)


def insert(table, row):
    return _db("POST", table, [], json=row)


def update(table, row_id, values):
    """Returns the changed rows. An empty list means the database refused."""
    return _db("PATCH", table, [("id", f"eq.{row_id}")], json=values)


def delete(table, column, value):
    return _db("DELETE", table, [(column, f"eq.{value}")])


# ---------------------------------------------------------------- storage
def upload(path, data, content_type):
    _request("POST", f"/storage/v1/object/{BUCKET}/{quote(path)}", token=access_token(),
             headers={"Content-Type": content_type}, data=data)


def download(path):
    return _request("GET", f"/storage/v1/object/{BUCKET}/{quote(path)}",
                    token=access_token()).content


def remove(paths):
    _request("DELETE", f"/storage/v1/object/{BUCKET}", token=access_token(),
             json={"prefixes": list(paths)})


def signed_url(path, seconds=600):
    """A temporary link to a file in the private bucket."""
    data = _request("POST", f"/storage/v1/object/sign/{BUCKET}/{quote(path)}",
                    token=access_token(), json={"expiresIn": seconds}).json()
    return _url("/storage/v1" + data["signedURL"])


def signed_urls(paths, seconds=3600):
    """Temporary links for many files in one request: {path: url}."""
    paths = [p for p in paths if p]
    if not paths:
        return {}
    try:
        rows = _request("POST", f"/storage/v1/object/sign/{BUCKET}", token=access_token(),
                        json={"expiresIn": seconds, "paths": paths}).json()
    except SupaError:
        return {}
    return {r["path"]: _url("/storage/v1" + r["signedURL"])
            for r in rows if r.get("signedURL")}
