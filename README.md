# BrandVault website (Python)

The website version of the BrandVault Flutter app. Both use the same Supabase
project, so accounts, assets, requests and calendar posts are shared.

## Run it on your computer
1. Install Python 3.10 or newer (on Windows, tick "Add Python to PATH").
2. Open a terminal in this folder and run:

       python -m venv .venv
       .venv\Scripts\activate          (Mac/Linux: source .venv/bin/activate)
       pip install -r requirements.txt

3. Copy `.env.example` to a new file called `.env`. Put in the same Supabase URL
   and publishable (anon) key as `lib/supabase_config.dart` in your app.
   Never use the `service_role` key.
4. Run `python app.py` and open http://127.0.0.1:5000

Log in with the same email and password as in the app.

## Put it online
GitHub Pages cannot run Python. Use a host that can, such as Render or
PythonAnywhere. Start command: `gunicorn app:app`. Add the values from `.env`
in the host's settings, and set `COOKIE_SECURE=1`.

## Which file does what (app -> website)
| Flutter (lib/) | Python website |
|---|---|
| main.dart, login_screen.dart | app.py, views/auth.py, templates/login.html |
| app_shell.dart | templates/shell.html |
| theme.dart | static/style.css |
| home_screen.dart | views/library.py, templates/library.html |
| asset_detail_screen.dart, share_sheet.dart | views/library.py, templates/detail.html |
| upload_screen.dart, edit_asset_screen.dart | views/library.py, templates/asset_form.html |
| dashboard_screen.dart | views/admin.py, templates/dashboard.html |
| manage_screen.dart | views/admin.py, templates/brands.html |
| creative_requests_screen.dart | views/planning.py, templates/requests.html |
| calendar_screen.dart | views/planning.py, templates/calendar.html |
| expiry, color_palette, colour_match, image_hash | logic.py |
| supabase_flutter package | supa.py |

## Small differences from the app
- Uploads are limited to 50 MB.
- Image resizing differs slightly between Python and Flutter, so the colours or
  duplicate percentage for the same picture may not match exactly.
- A new creative request needs a deadline of today or later.

## Security
- Admin pages are checked on the server, and Supabase Row Level Security still
  applies because each request uses the logged-in user's own token.
- Forms are protected against cross-site request forgery (CSRF).
- The login cookie is signed and cannot be read by page scripts.
