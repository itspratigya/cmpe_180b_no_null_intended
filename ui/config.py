"""Settings. Everything comes from the .env file (see .env.example)."""
import os
from pathlib import Path

from dotenv import load_dotenv

# Read .env that sits next to this file. Real environment variables win over the file.
load_dotenv(Path(__file__).with_name(".env"))


def get(name, default=""):
    return os.environ.get(name, default)


def db_settings():
    """Connection settings for PostgreSQL."""
    return {
        "host": get("DB_HOST", "localhost"),
        "port": int(get("DB_PORT", "5432")),
        "dbname": get("DB_NAME", "airport_ops"),
        "user": get("DB_USER", "postgres"),
        "password": get("DB_PASSWORD", ""),
    }
