"""LDAP Manager — Flask web application for viewing and managing users/groups.

Design:
- Real login page with server-side sessions (Flask-Session, filesystem).
- Credentials are re-used to bind to LDAP on every request, so the existing
  LDAP ACLs still decide what each user may read or write.
- /health is public (anonymous bind + root DSE) for Kubernetes probes.
- Audit trail in SQLite; charts with Chart.js; CSV import/export.
"""

import csv
import io
import os
import re
from datetime import datetime, timedelta
from functools import wraps

from flask import (
    Flask, g, render_template, request, jsonify, redirect, url_for,
    flash, session, Response,
)
from flask_session import Session

import ldap_client as lc
import audit

app = Flask(__name__)

SECRET_KEY = os.getenv("SECRET_KEY", "dev-only-secret-change-in-production")
APP_TITLE = os.getenv("APP_TITLE", "LDAP Manager")
SESSION_DIR = os.getenv("SESSION_DIR", os.path.join(os.path.dirname(__file__), ".sessions"))

# DNs allowed to see/use the admin panel. LDAP ACLs remain the real
# authorization layer — this only gates the app's admin UI/routes.
ADMIN_DNS = {
    dn.strip().lower()
    for dn in os.getenv("APP_ADMIN_DNS", f"cn=admin,{lc.LDAP_BASE_DN}").split(";")
    if dn.strip()
}
os.makedirs(SESSION_DIR, exist_ok=True)

app.config.update(
    SECRET_KEY=SECRET_KEY,
    SESSION_TYPE="filesystem",
    SESSION_FILE_DIR=SESSION_DIR,
    PERMANENT_SESSION_LIFETIME=timedelta(hours=8),
)
Session(app)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
def normalize_uid(username):
    """Login names are uid values only: stripped and lowercased."""
    return (username or "").strip().lower()


def is_admin_login(uid):
    """The LDAP admin entry has no uid, so 'admin' remains a documented special case."""
    return uid in ("admin", "cn=admin", f"cn=admin,{lc.LDAP_BASE_DN}".lower())


def ldap_login_required(view):
    @wraps(view)
    def wrapped(*args, **kwargs):
        dn = session.get("dn")
        password = session.get("password")
        if not dn or not password:
            return redirect(url_for("login"))
        try:
            conn = lc.connect(dn, password)
        except Exception:
            session.clear()
            flash("LDAP session expired — please log in again.", "error")
            return redirect(url_for("login"))
        g.ldap_conn = conn
        g.bind_dn = dn
        return view(*args, **kwargs)
    return wrapped


def admin_required(view):
    @wraps(view)
    def wrapped(*args, **kwargs):
        if not session.get("is_admin"):
            return "Forbidden — administrator access required", 403
        return view(*args, **kwargs)
    return wrapped


@app.context_processor
def inject_display_name():
    dn = getattr(g, "bind_dn", None) or session.get("dn")
    return {
        "display_name": lc.friendly_name(dn) if dn else None,
        "is_admin": bool(session.get("is_admin")),
        "app_title": APP_TITLE,
    }


@app.teardown_appcontext
def close_ldap(_exc):
    conn = g.pop("ldap_conn", None)
    if conn is not None:
        try:
            conn.unbind()
        except Exception:
            pass


# ---------------------------------------------------------------------------
# Login / logout
# ---------------------------------------------------------------------------
@app.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "POST":
        uid = normalize_uid(request.form.get("username", ""))
        password = request.form.get("password", "")
        if not uid or not password:
            flash("Username and password are required.", "error")
            return render_template("login.html", title="Login")

        if is_admin_login(uid):
            # Special case: the LDAP admin entry has no uid attribute.
            dn = f"cn=admin,{lc.LDAP_BASE_DN}"
            try:
                conn = lc.connect(dn, password)
                conn.unbind()
            except Exception:
                audit.log(dn, "LOGIN_FAILED", dn, "Invalid credentials")
                flash("Invalid username or password", "error")
                return render_template("login.html", title="Login")
        else:
            dn, status = lc.resolve_login(uid, password)
            if status == "duplicate":
                app.logger.warning("Duplicate uid at login: %s", uid)
                audit.log(uid, "LOGIN_DUPLICATE_UID", uid, "More than one entry with this uid")
                flash("Invalid username or password", "error")
                return render_template("login.html", title="Login")
            if status or not dn:
                audit.log(uid, "LOGIN_FAILED", uid, "Invalid credentials")
                flash("Invalid username or password", "error")
                return render_template("login.html", title="Login")

        session.permanent = True
        session["dn"] = dn
        session["password"] = password
        session["is_admin"] = dn.lower() in ADMIN_DNS
        audit.log(dn, "LOGIN", dn, "Successful login")
        flash(f"Welcome, {lc.friendly_name(dn)}!", "success")
        return redirect(url_for("dashboard"))
    return render_template("login.html", title="Login")


@app.route("/logout")
def logout():
    actor = session.get("dn", "unknown")
    session.clear()
    audit.log(actor, "LOGOUT", actor, "Session ended")
    flash("You have been logged out.", "success")
    return redirect(url_for("login"))


# ---------------------------------------------------------------------------
# Public health endpoint
# ---------------------------------------------------------------------------
@app.route("/health")
def health():
    ok, message = lc.ldap_health()
    return jsonify({
        "status": "ok" if ok else "error",
        "app": APP_TITLE,
        "ldap": message,
    }), 200 if ok else 503


@app.route("/health/ui")
def health_ui():
    """Styled read-only health page. The JSON /health endpoint is unchanged."""
    ok, message = lc.ldap_health()
    return render_template(
        "health.html",
        title="Health",
        ldap_ok=ok,
        ldap_message=message,
        base_dn=lc.LDAP_BASE_DN,
        host=lc.LDAP_HOST,
        checked_at=datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
    )


# ---------------------------------------------------------------------------
# Dashboard
# ---------------------------------------------------------------------------
@app.route("/")
@ldap_login_required
def dashboard():
    users = lc.list_users(g.ldap_conn)
    groups = lc.list_groups(g.ldap_conn)
    ok, message = lc.ldap_health()

    # Chart data: users per group
    group_labels = [gr["cn"] for gr in groups]
    group_counts = [len(gr["members"]) for gr in groups]

    # Chart data: accounts by creation date (YYYY-MM-DD from LDAP timestamp)
    by_date = {}
    for u in users:
        created = u.get("created", "")
        m = re.match(r"(\d{4})(\d{2})(\d{2})", created)
        key = f"{m.group(1)}-{m.group(2)}-{m.group(3)}" if m else "unknown"
        by_date[key] = by_date.get(key, 0) + 1
    date_labels = sorted(by_date.keys())
    date_counts = [by_date[k] for k in date_labels]

    recent = audit.entries(limit=5)

    return render_template(
        "dashboard.html",
        title="Dashboard",
        user_count=len(users),
        group_count=len(groups),
        ldap_ok=ok,
        ldap_message=message,
        recent_users=users[:5],
        group_labels=group_labels,
        group_counts=group_counts,
        date_labels=date_labels,
        date_counts=date_counts,
        recent_activity=recent,
    )


# ---------------------------------------------------------------------------
# Search
# ---------------------------------------------------------------------------
@app.route("/search")
@ldap_login_required
def search():
    query = request.args.get("q", "").strip()
    users, groups = lc.search_directory(g.ldap_conn, query)
    return render_template(
        "search.html", title="Search", query=query, users=users, groups=groups
    )


# ---------------------------------------------------------------------------
# Users
# ---------------------------------------------------------------------------
@app.route("/users")
@ldap_login_required
def users():
    return render_template("users.html", title="Users", users=lc.list_users(g.ldap_conn))


@app.route("/users/<uid>")
@ldap_login_required
def user_detail(uid):
    if not re.match(r"^[A-Za-z0-9_.-]+$", uid):
        return "Invalid user id", 400
    user = lc.get_user(g.ldap_conn, uid)
    if user is None:
        return "User not found", 404
    member_of = lc.groups_for_user(g.ldap_conn, user["dn"])
    return render_template("user_detail.html", title=f"User {uid}", user=user, member_of=member_of)


@app.route("/users/new")
@ldap_login_required
@admin_required
def user_new():
    return render_template("user_form.html", title="New user")


@app.route("/users", methods=["POST"])
@ldap_login_required
@admin_required
def user_create():
    uid = normalize_uid(request.form.get("uid", ""))
    cn = request.form.get("cn", "").strip()
    sn = request.form.get("sn", "").strip()
    mail = request.form.get("mail", "").strip()
    password = request.form.get("password", "")
    if not re.match(r"^[a-z0-9_.-]+$", uid):
        flash("Invalid uid (lowercase letters, digits, _, ., - only)", "error")
        return redirect(url_for("user_new"))
    if not cn or not sn or not password:
        flash("cn, sn and password are required", "error")
        return redirect(url_for("user_new"))
    # Uniqueness check over the whole base DN, not just the users OU.
    try:
        if lc.uid_exists(g.ldap_conn, uid) > 0:
            flash("Username already taken", "error")
            return redirect(url_for("user_new"))
    except Exception:
        pass  # add() below still enforces sibling uniqueness
    ok, message = lc.add_user(g.ldap_conn, uid, cn, sn, mail, password)
    if not ok and (g.ldap_conn.result or {}).get("result") == 68:  # entryAlreadyExists
        message = "Username already taken"
        flash(message, "error")
        audit.log(g.bind_dn, "CREATE_USER_DUPLICATE", uid, message)
        return redirect(url_for("user_new"))
    audit.log(g.bind_dn, "CREATE_USER", uid, message)
    flash(message, "success" if ok else "error")
    return redirect(url_for("users") if ok else url_for("user_new"))


@app.route("/users/<uid>/delete", methods=["POST"])
@ldap_login_required
@admin_required
def user_delete(uid):
    if not re.match(r"^[A-Za-z0-9_.-]+$", uid):
        return "Invalid user id", 400
    ok, message = lc.delete_user(g.ldap_conn, uid)
    audit.log(g.bind_dn, "DELETE_USER", uid, message)
    flash(message, "success" if ok else "error")
    return redirect(url_for("users"))


@app.route("/users/<uid>/reset-password", methods=["GET", "POST"])
@ldap_login_required
@admin_required
def user_reset_password(uid):
    if not re.match(r"^[A-Za-z0-9_.-]+$", uid):
        return "Invalid user id", 400
    if request.method == "POST":
        password = request.form.get("password", "")
        confirm = request.form.get("confirm", "")
        if not password or password != confirm:
            flash("Passwords do not match or are empty.", "error")
            return render_template("reset_password.html", title="Reset password", uid=uid)
        ok, message = lc.reset_password(g.ldap_conn, uid, password)
        audit.log(g.bind_dn, "RESET_PASSWORD", uid, message)
        flash(message, "success" if ok else "error")
        return redirect(url_for("user_detail", uid=uid))
    return render_template("reset_password.html", title="Reset password", uid=uid)


# ---------------------------------------------------------------------------
# Groups
# ---------------------------------------------------------------------------
@app.route("/groups")
@ldap_login_required
def groups():
    return render_template("groups.html", title="Groups", groups=lc.list_groups(g.ldap_conn))


@app.route("/groups/<cn>")
@ldap_login_required
def group_detail(cn):
    if not re.match(r"^[A-Za-z0-9_.-]+$", cn):
        return "Invalid group name", 400
    group = lc.get_group(g.ldap_conn, cn)
    if group is None:
        return "Group not found", 404
    # Resolve member DNs to uid for nicer links
    members = []
    for dn in group["members"]:
        m = re.match(r"uid=([^,]+),", dn)
        members.append({"dn": dn, "uid": m.group(1) if m else dn})
    all_users = lc.list_users(g.ldap_conn)
    member_dns = {m["dn"].lower() for m in members}
    return render_template(
        "group_detail.html", title=f"Group {cn}", group=group, members=members,
        all_users=all_users, member_dns=member_dns,
    )


@app.route("/groups/new")
@ldap_login_required
@admin_required
def group_new():
    return render_template("group_form.html", title="New group", users=lc.list_users(g.ldap_conn))


@app.route("/groups", methods=["POST"])
@ldap_login_required
@admin_required
def group_create():
    cn = normalize_uid(request.form.get("cn", ""))
    description = request.form.get("description", "").strip()
    member_uids = request.form.getlist("members")
    if not re.match(r"^[a-z0-9_.-]+$", cn):
        flash("Invalid group name (lowercase letters, digits, _, ., - only)", "error")
        return redirect(url_for("group_new"))
    member_dns = [f"uid={normalize_uid(u)},{lc.LDAP_PEOPLE_OU}" for u in member_uids]
    if lc.get_group(g.ldap_conn, cn) is not None:
        flash("Group already exists", "error")
        return redirect(url_for("group_new"))
    ok, message = lc.create_group(g.ldap_conn, cn, description, member_dns)
    audit.log(g.bind_dn, "CREATE_GROUP", cn, message)
    flash(message, "success" if ok else "error")
    return redirect(url_for("group_detail", cn=cn) if ok else url_for("group_new"))


@app.route("/groups/<cn>/edit", methods=["GET", "POST"])
@ldap_login_required
@admin_required
def group_edit(cn):
    if not re.match(r"^[A-Za-z0-9_.-]+$", cn):
        return "Invalid group name", 400
    group = lc.get_group(g.ldap_conn, cn)
    if group is None:
        return "Group not found", 404
    if request.method == "POST":
        description = request.form.get("description", "").strip()
        ok, message = lc.update_group(g.ldap_conn, cn, description)
        audit.log(g.bind_dn, "UPDATE_GROUP", cn, message)
        flash(message, "success" if ok else "error")
        return redirect(url_for("group_detail", cn=cn))
    return render_template("group_edit.html", title=f"Edit {cn}", group=group)


@app.route("/groups/<cn>/delete", methods=["POST"])
@ldap_login_required
@admin_required
def group_delete(cn):
    if not re.match(r"^[A-Za-z0-9_.-]+$", cn):
        return "Invalid group name", 400
    ok, message = lc.delete_group(g.ldap_conn, cn)
    audit.log(g.bind_dn, "DELETE_GROUP", cn, message)
    flash(message, "success" if ok else "error")
    return redirect(url_for("groups"))


@app.route("/groups/<cn>/members/add", methods=["POST"])
@ldap_login_required
@admin_required
def group_member_add(cn):
    if not re.match(r"^[A-Za-z0-9_.-]+$", cn):
        return "Invalid group name", 400
    uid = normalize_uid(request.form.get("uid", ""))
    if not re.match(r"^[a-z0-9_.-]+$", uid):
        return "Invalid user id", 400
    dn = f"uid={uid},{lc.LDAP_PEOPLE_OU}"
    ok, message = lc.modify_group_members(g.ldap_conn, cn, add_dns=[dn])
    audit.log(g.bind_dn, "ADD_GROUP_MEMBER", cn, f"{uid}: {message}")
    flash(message, "success" if ok else "error")
    return redirect(url_for("group_detail", cn=cn))


@app.route("/groups/<cn>/members/<uid>/remove", methods=["POST"])
@ldap_login_required
@admin_required
def group_member_remove(cn, uid):
    if not re.match(r"^[A-Za-z0-9_.-]+$", cn) or not re.match(r"^[A-Za-z0-9_.-]+$", uid):
        return "Invalid name", 400
    dn = f"uid={uid},{lc.LDAP_PEOPLE_OU}"
    ok, message = lc.modify_group_members(g.ldap_conn, cn, remove_dns=[dn])
    audit.log(g.bind_dn, "REMOVE_GROUP_MEMBER", cn, f"{uid}: {message}")
    flash(message, "success" if ok else "error")
    return redirect(url_for("group_detail", cn=cn))


# ---------------------------------------------------------------------------
# Audit log
# ---------------------------------------------------------------------------
@app.route("/audit")
@ldap_login_required
@admin_required
def audit_log():
    return render_template("audit.html", title="Audit log", entries=audit.entries())


# ---------------------------------------------------------------------------
# CSV export / import
# ---------------------------------------------------------------------------
@app.route("/users/export")
@ldap_login_required
def users_export():
    users = lc.list_users(g.ldap_conn)
    out = io.StringIO()
    writer = csv.writer(out)
    writer.writerow(["uid", "cn", "sn", "mail"])
    for u in users:
        writer.writerow([u["uid"], u["cn"], u["sn"], u["mail"]])
    audit.log(g.bind_dn, "EXPORT_CSV", "users", f"{len(users)} users exported")
    return Response(
        out.getvalue(),
        mimetype="text/csv",
        headers={"Content-Disposition": "attachment; filename=ldap-users.csv"},
    )


@app.route("/users/import", methods=["GET", "POST"])
@ldap_login_required
@admin_required
def users_import():
    results = []
    if request.method == "POST":
        file = request.files.get("file")
        if not file or not file.filename:
            flash("No file uploaded.", "error")
        else:
            try:
                data = file.read().decode("utf-8-sig")
                reader = csv.DictReader(io.StringIO(data))
                for row in reader:
                    uid = (row.get("uid") or "").strip()
                    cn = (row.get("cn") or "").strip()
                    sn = (row.get("sn") or "").strip()
                    mail = (row.get("mail") or "").strip()
                    password = (row.get("password") or "").strip()
                    if not uid or not cn or not sn or not password:
                        results.append((uid or "?", "SKIPPED - missing fields"))
                        continue
                    ok, message = lc.add_user(g.ldap_conn, uid, cn, sn, mail, password)
                    audit.log(g.bind_dn, "IMPORT_USER", uid, message)
                    results.append((uid, message))
            except Exception as exc:
                flash(f"Import error: {exc}", "error")
    return render_template("import.html", title="Import CSV", results=results)


# ---------------------------------------------------------------------------
# JSON APIs
# ---------------------------------------------------------------------------
@app.route("/api/users")
@ldap_login_required
def api_users():
    return jsonify(lc.list_users(g.ldap_conn))


@app.route("/api/groups")
@ldap_login_required
def api_groups():
    return jsonify(lc.list_groups(g.ldap_conn))


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.getenv("APP_PORT", "5000")), debug=False)
