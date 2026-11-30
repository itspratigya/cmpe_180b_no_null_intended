"""Login: users and password hashes live in the .env file (APP_USERS).

APP_USERS looks like   alice:pbkdf2_sha256.200000.<salt>.<hash>,bob:pbkdf2_sha256....
Create an entry for a new user with:   python make_user.py
"""
import hashlib
import hmac
import os

import streamlit as st

import config

ITERATIONS = 200_000


def hash_password(password, salt=None):
    salt = salt or os.urandom(16)
    digest = hashlib.pbkdf2_hmac("sha256", password.encode(), salt, ITERATIONS)
    return f"pbkdf2_sha256.{ITERATIONS}.{salt.hex()}.{digest.hex()}"


def check_password(password, stored):
    try:
        algorithm, iterations, salt_hex, hash_hex = stored.split(".")
        if algorithm != "pbkdf2_sha256":
            return False
        digest = hashlib.pbkdf2_hmac("sha256", password.encode(), bytes.fromhex(salt_hex), int(iterations))
        return hmac.compare_digest(digest.hex(), hash_hex)   # constant-time compare
    except ValueError:
        return False


def load_users():
    """Reads APP_USERS from the environment and returns {username: stored_hash}."""
    users = {}
    for item in config.get("APP_USERS").split(","):
        name, _, stored = item.strip().partition(":")
        if name and stored:
            users[name.strip()] = stored.strip()
    return users


# used so a wrong user name takes as long to reject as a wrong password
_DUMMY_HASH = hash_password("not-a-real-password", salt=b"0" * 16)


def verify(username, password):
    stored = load_users().get(username.strip())
    if stored is None:
        check_password(password, _DUMMY_HASH)
        return False
    return check_password(password, stored)


# ---- who is logged in (kept in Streamlit's session) ----------------------------
def current_user():
    return st.session_state.get("user")


def login(username):
    st.session_state["user"] = username.strip()


def logout():
    st.session_state.clear()
