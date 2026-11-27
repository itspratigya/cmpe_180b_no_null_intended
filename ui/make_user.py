"""Make one entry for APP_USERS in .env:   python make_user.py"""
import getpass

import auth

name = input("Username: ").strip()
password = getpass.getpass("Password: ")
print("\nAdd this to APP_USERS in .env (separate several users with commas):\n")
print(f"{name}:{auth.hash_password(password)}")
