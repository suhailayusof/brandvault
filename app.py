"""BrandVault website (Python + Flask). Run with:  python app.py"""
import os
import secrets

from dotenv import load_dotenv
from flask import Flask, abort, g, render_template, request, session

import logic
import supa
from views import admin, auth, common, library, planning


def create_app():
    load_dotenv()
    missing = [k for k in ("SUPABASE_URL", "SUPABASE_KEY", "SECRET_KEY") if not os.environ.get(k)]
    if missing:
        raise SystemExit(f"Missing settings: {', '.join(missing)}. "
                         "Copy .env.example to .env and fill it in.")
    app = Flask(__name__)
    app.config.update(
        SECRET_KEY=os.environ["SECRET_KEY"],
        MAX_CONTENT_LENGTH=50 * 1024 * 1024,
        SESSION_COOKIE_HTTPONLY=True,
        SESSION_COOKIE_SAMESITE="Lax",
        SESSION_COOKIE_SECURE=os.environ.get("COOKIE_SECURE") == "1",
    )
    for module in (auth, library, admin, planning):
        app.register_blueprint(module.bp)

    def csrf_token():
        if "csrf" not in session:
            session["csrf"] = secrets.token_hex(16)
        return session["csrf"]

    @app.before_request
    def before():
        if request.endpoint == "static":
            return
        if request.method == "POST":
            sent = request.form.get("csrf") or request.headers.get("X-CSRF-Token") or ""
            if not secrets.compare_digest(sent.encode(), session.get("csrf", "-").encode()):
                abort(400, "The page expired. Go back, reload it and try again.")
        common.load_user()

    @app.after_request
    def secure_headers(response):
        response.headers["X-Content-Type-Options"] = "nosniff"
        response.headers["X-Frame-Options"] = "DENY"
        response.headers["Referrer-Policy"] = "same-origin"
        if request.endpoint != "static":
            response.headers["Cache-Control"] = "no-store"
        return response

    # Available everywhere, including inside macros.html
    app.jinja_env.globals.update(csrf_token=csrf_token, expiry_of=logic.expiry_of)

    @app.context_processor
    def helpers():
        return {"user": g.get("user"), "year": logic.today().year}

    def error_page(message, code):
        return render_template("error.html", message=message), code

    app.register_error_handler(supa.SupaError, lambda e: error_page(
        f"Could not load data: {e.message}", 502))
    for code, text in {400: "That request could not be processed. Reload the page and try again.",
                       403: "Only admins can open this page.",
                       404: "That page was not found.",
                       413: "That file is too large (50 MB maximum)."}.items():
        app.register_error_handler(code, lambda e, t=text, c=code: error_page(t, c))
    return app


app = create_app()

if __name__ == "__main__":
    app.run(debug=False, port=5000)
