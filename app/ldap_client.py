"""LDAP client wrapper for the management application.

Uses ldap3 with LDAPS + CA verification. All operations are performed with
the credentials supplied by the logged-in user (Basic Auth), so the existing
LDAP ACLs decide what is allowed — no infrastructure changes needed.
"""

import os
import ssl
from ldap3 import Server, Connection, Tls, SUBTREE, BASE


# Use a DNS name matching the certificate SANs (localhost / ldap.example.com).
# An IP like 127.0.0.1 fails hostname verification in ldap3 (IP SANs are not
# matched by Python ssl in this version). In containers, set LDAP_HOST to
# ldap.example.com and map that name to the WSL host IP.
LDAP_HOST = os.getenv("LDAP_HOST", "localhost")
LDAP_PORT = int(os.getenv("LDAP_PORT", "636"))
LDAP_CA_CERT = os.getenv("LDAP_CA_CERT", "/etc/ssl/certs/ldap-ca.crt")
LDAP_BASE_DN = os.getenv("LDAP_BASE_DN", "dc=example,dc=com")
LDAP_PEOPLE_OU = os.getenv("LDAP_PEOPLE_OU", f"ou=People,{LDAP_BASE_DN}")
LDAP_GROUPS_OU = os.getenv("LDAP_GROUPS_OU", f"ou=Groups,{LDAP_BASE_DN}")


def friendly_name(dn):
    """Extract a short display name from an LDAP DN.

    cn=admin,dc=example,dc=com  -> admin
    uid=alice,ou=People,...     -> alice
    """
    if not dn:
        return ""
    try:
        from ldap3.utils.dn import parse_dn
        parts = parse_dn(dn)
        if parts:
            return str(parts[0][1])
    except Exception:
        pass
    # fallback: first RDN value
    return dn.split(",")[0].split("=", 1)[-1]


def build_server():
    """Create an ldap3 Server object with TLS verification enabled."""
    tls = Tls(validate=ssl.CERT_REQUIRED, ca_certs_file=LDAP_CA_CERT)
    return Server(LDAP_HOST, port=LDAP_PORT, use_ssl=True, tls=tls)


def connect(user_dn=None, password=None):
    """Bind to LDAP. Returns an ldap3 Connection or raises on failure."""
    server = build_server()
    if user_dn:
        conn = Connection(server, user=user_dn, password=password, auto_bind=True)
    else:
        conn = Connection(server, auto_bind=True)  # anonymous bind
    return conn


def ldap_health():
    """Anonymous health check: bind + root DSE query. Returns (ok, message)."""
    try:
        conn = connect()
        conn.search("", "(objectClass=*)", search_scope=BASE, attributes=["namingContexts"])
        naming = conn.entries[0].namingContexts.value if conn.entries else None
        conn.unbind()
        if naming == LDAP_BASE_DN:
            return True, f"LDAP reachable (base: {naming})"
        return True, "LDAP reachable (unexpected base DN)"
    except Exception as exc:
        return False, f"LDAP unreachable: {exc}"


def list_users(conn):
    """Return a list of dicts for all inetOrgPerson entries under People."""
    conn.search(
        LDAP_PEOPLE_OU,
        "(objectClass=inetOrgPerson)",
        search_scope=SUBTREE,
        attributes=["uid", "cn", "sn", "mail", "createTimestamp"],
    )
    users = []
    for entry in conn.entries:
        users.append({
            "dn": entry.entry_dn,
            "uid": str(entry.uid) if entry.uid else "",
            "cn": str(entry.cn) if entry.cn else "",
            "sn": str(entry.sn) if entry.sn else "",
            "mail": str(entry.mail) if entry.mail else "",
            "created": str(entry.createTimestamp) if entry.createTimestamp else "",
        })
    return sorted(users, key=lambda u: u["uid"])


def get_user(conn, uid):
    """Return a dict for one user, or None if not found."""
    conn.search(
        LDAP_PEOPLE_OU,
        f"(uid={uid})",
        search_scope=SUBTREE,
        attributes=["uid", "cn", "sn", "givenName", "mail", "objectClass", "createTimestamp"],
    )
    if not conn.entries:
        return None
    entry = conn.entries[0]
    return {
        "dn": entry.entry_dn,
        "uid": str(entry.uid) if entry.uid else "",
        "cn": str(entry.cn) if entry.cn else "",
        "sn": str(entry.sn) if entry.sn else "",
        "givenName": str(entry.givenName) if entry.givenName else "",
        "mail": str(entry.mail) if entry.mail else "",
        "objectClass": [str(v) for v in entry.objectClass.values] if entry.objectClass else [],
    }


def list_groups(conn):
    """Return a list of groups with their member DNs."""
    conn.search(
        LDAP_GROUPS_OU,
        "(objectClass=groupOfNames)",
        search_scope=SUBTREE,
        attributes=["cn", "member", "description"],
    )
    groups = []
    for entry in conn.entries:
        members = [str(m) for m in entry.member.values] if entry.member else []
        groups.append({
            "dn": entry.entry_dn,
            "cn": str(entry.cn) if entry.cn else "",
            "description": str(entry.description) if entry.description else "",
            "members": members,
        })
    return sorted(groups, key=lambda g: g["cn"])


def get_group(conn, cn):
    """Return one group with members, or None."""
    conn.search(
        LDAP_GROUPS_OU,
        f"(cn={cn})",
        search_scope=SUBTREE,
        attributes=["cn", "member", "description"],
    )
    if not conn.entries:
        return None
    entry = conn.entries[0]
    return {
        "dn": entry.entry_dn,
        "cn": str(entry.cn) if entry.cn else "",
        "description": str(entry.description) if entry.description else "",
        "members": [str(m) for m in entry.member.values] if entry.member else [],
    }


def groups_for_user(conn, user_dn):
    """Return list of group cn values that contain the given user DN."""
    conn.search(
        LDAP_GROUPS_OU,
        f"(member={user_dn})",
        search_scope=SUBTREE,
        attributes=["cn"],
    )
    return sorted([str(e.cn) for e in conn.entries if e.cn])


def search_directory(conn, query):
    """Search users and groups by substring. Returns (users, groups)."""
    from ldap3.utils.conv import escape_filter_chars
    q = escape_filter_chars(query)
    users = []
    groups = []
    if q:
        conn.search(
            LDAP_PEOPLE_OU,
            f"(|(uid=*{q}*)(cn=*{q}*)(sn=*{q}*)(mail=*{q}*))",
            search_scope=SUBTREE,
            attributes=["uid", "cn", "sn", "mail"],
        )
        for e in conn.entries:
            users.append({
                "uid": str(e.uid) if e.uid else "",
                "cn": str(e.cn) if e.cn else "",
                "mail": str(e.mail) if e.mail else "",
            })
        conn.search(
            LDAP_GROUPS_OU,
            f"(|(cn=*{q}*)(description=*{q}*))",
            search_scope=SUBTREE,
            attributes=["cn", "description", "member"],
        )
        for e in conn.entries:
            groups.append({
                "cn": str(e.cn) if e.cn else "",
                "description": str(e.description) if e.description else "",
                "member_count": len(e.member.values) if e.member else 0,
            })
    return sorted(users, key=lambda u: u["uid"]), sorted(groups, key=lambda g: g["cn"])


def reset_password(conn, uid, new_password):
    """Replace a user's password. OpenLDAP hashes it via frontend olcPasswordHash."""
    from ldap3 import MODIFY_REPLACE
    dn = f"uid={uid},{LDAP_PEOPLE_OU}"
    try:
        if conn.modify(dn, {"userPassword": [(MODIFY_REPLACE, [new_password])]}):
            return True, f"Password reset for {uid}"
        return False, f"LDAP error: {conn.result.get('description')} - {conn.result.get('message')}"
    except Exception as exc:
        return False, f"Error: {exc}"


def add_user(conn, uid, cn, sn, mail, password):
    """Create an inetOrgPerson. Returns (success, message)."""
    dn = f"uid={uid},{LDAP_PEOPLE_OU}"
    attributes = {
        "objectClass": ["inetOrgPerson", "organizationalPerson", "person", "top"],
        "uid": uid,
        "cn": cn,
        "sn": sn,
        "mail": mail,
        "userPassword": password,  # OpenLDAP hashes it via frontend olcPasswordHash
    }
    try:
        if conn.add(dn, attributes=attributes):
            return True, f"User {uid} created"
        return False, f"LDAP error: {conn.result.get('description')} - {conn.result.get('message')}"
    except Exception as exc:
        return False, f"Error: {exc}"


def delete_user(conn, uid):
    """Delete a user entry. Returns (success, message)."""
    dn = f"uid={uid},{LDAP_PEOPLE_OU}"
    try:
        if conn.delete(dn):
            return True, f"User {uid} deleted"
        return False, f"LDAP error: {conn.result.get('description')} - {conn.result.get('message')}"
    except Exception as exc:
        return False, f"Error: {exc}"


# ---------------------------------------------------------------------------
# Login-specific helpers (new — existing operations above are unchanged)
# ---------------------------------------------------------------------------
def find_uid_entries(conn, uid):
    """Search the WHOLE base for (uid=<uid>) using an already-bound connection."""
    from ldap3.utils.conv import escape_filter_chars
    conn.search(
        LDAP_BASE_DN,
        f"(uid={escape_filter_chars(uid)})",
        search_scope=SUBTREE,
        attributes=["uid", "cn"],
    )
    return list(conn.entries)


def resolve_login(uid, password):
    """Resolve a uid to exactly one DN and verify the password.

    Binds as uid=<uid>,<users OU> with the supplied password (same connection
    logic as the rest of the app), then searches the whole base to enforce
    uniqueness. Returns (dn, status) where status is None, 'invalid' or
    'duplicate'. The caller keeps the DN + password in the session exactly as
    before, so every later request still re-binds as this user.
    """
    candidate = f"uid={uid},{LDAP_PEOPLE_OU}"
    try:
        conn = connect(candidate, password)
    except Exception:
        return None, "invalid"
    try:
        entries = find_uid_entries(conn, uid)
    except Exception:
        return None, "invalid"
    finally:
        try:
            conn.unbind()
        except Exception:
            pass
    if len(entries) == 0:
        return None, "invalid"
    if len(entries) > 1:
        return None, "duplicate"
    return entries[0].entry_dn, None


def uid_exists(conn, uid):
    """Return the number of directory entries with this uid (whole base)."""
    return len(find_uid_entries(conn, uid))


def duplicate_uids(conn):
    """Return a sorted list of uids that occur more than once in the directory."""
    conn.search(
        LDAP_BASE_DN,
        "(uid=*)",
        search_scope=SUBTREE,
        attributes=["uid"],
    )
    seen = {}
    for entry in conn.entries:
        if entry.uid:
            uid = str(entry.uid)
            seen[uid] = seen.get(uid, 0) + 1
    return sorted(uid for uid, count in seen.items() if count > 1)


# ---------------------------------------------------------------------------
# Group management (new — existing list/get groups unchanged)
# ---------------------------------------------------------------------------
def create_group(conn, cn, description, member_dns):
    """Create a groupOfNames group (needs at least one member)."""
    attributes = {
        "objectClass": ["groupOfNames", "top"],
        "cn": cn,
        "description": description,
        "member": member_dns or [f"cn=admin,{LDAP_BASE_DN}"],
    }
    dn = f"cn={cn},{LDAP_GROUPS_OU}"
    try:
        if conn.add(dn, attributes=attributes):
            return True, f"Group {cn} created"
        return False, f"LDAP error: {conn.result.get('description')} - {conn.result.get('message')}"
    except Exception as exc:
        return False, f"Error: {exc}"


def update_group(conn, cn, description):
    """Update a group's description. Returns (success, message)."""
    from ldap3 import MODIFY_REPLACE
    dn = f"cn={cn},{LDAP_GROUPS_OU}"
    try:
        if conn.modify(dn, {"description": [(MODIFY_REPLACE, [description])]}):
            return True, f"Group {cn} updated"
        return False, f"LDAP error: {conn.result.get('description')} - {conn.result.get('message')}"
    except Exception as exc:
        return False, f"Error: {exc}"


def delete_group(conn, cn):
    """Delete a group entry. Returns (success, message)."""
    dn = f"cn={cn},{LDAP_GROUPS_OU}"
    try:
        if conn.delete(dn):
            return True, f"Group {cn} deleted"
        return False, f"LDAP error: {conn.result.get('description')} - {conn.result.get('message')}"
    except Exception as exc:
        return False, f"Error: {exc}"


def modify_group_members(conn, cn, add_dns=None, remove_dns=None):
    """Add and/or remove members from a groupOfNames entry."""
    from ldap3 import MODIFY_ADD, MODIFY_DELETE
    dn = f"cn={cn},{LDAP_GROUPS_OU}"
    changes = {}
    if add_dns:
        changes["member"] = [(MODIFY_ADD, add_dns)]
    if remove_dns:
        changes.setdefault("member", []).append((MODIFY_DELETE, remove_dns))
    if not changes:
        return False, "No members specified"
    try:
        if conn.modify(dn, changes):
            return True, f"Members updated for {cn}"
        return False, f"LDAP error: {conn.result.get('description')} - {conn.result.get('message')}"
    except Exception as exc:
        return False, f"Error: {exc}"
