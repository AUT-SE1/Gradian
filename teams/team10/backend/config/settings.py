import os
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent

# Load .env (KEY=value per line, no quotes). Real environment variables win.
if (BASE_DIR / ".env").exists():
    for line in (BASE_DIR / ".env").read_text().splitlines():
        if "=" in line and not line.lstrip().startswith("#"):
            key, value = line.split("=", 1)
            os.environ.setdefault(key.strip(), value.strip())

SECRET_KEY = os.environ["DJANGO_SECRET_KEY"]  # required: copy .env.example to .env
DEBUG = os.environ.get("DJANGO_DEBUG") == "1"
ALLOWED_HOSTS = os.environ.get(
    "DJANGO_ALLOWED_HOSTS", "localhost,127.0.0.1,team10"
).split(",")

INSTALLED_APPS = [
    "django.contrib.admin",
    "django.contrib.auth",
    "django.contrib.contenttypes",
    "django.contrib.sessions",
    "django.contrib.messages",
    "django.contrib.staticfiles",
    "corsheaders",
    "rest_framework",
    "core.apps.CoreConfig",
]

MIDDLEWARE = [
    "django.middleware.security.SecurityMiddleware",
    "corsheaders.middleware.CorsMiddleware",
    "django.contrib.sessions.middleware.SessionMiddleware",
    "django.middleware.common.CommonMiddleware",
    "django.middleware.csrf.CsrfViewMiddleware",
    "django.contrib.auth.middleware.AuthenticationMiddleware",
    "django.contrib.messages.middleware.MessageMiddleware",
    "django.middleware.clickjacking.XFrameOptionsMiddleware",
    "gradian_auth.middleware.KeycloakAuthMiddleware",
]

TEMPLATES = [
    {
        "BACKEND": "django.template.backends.django.DjangoTemplates",
        "APP_DIRS": True,
        "OPTIONS": {
            "context_processors": [
                "django.template.context_processors.request",
                "django.contrib.auth.context_processors.auth",
                "django.contrib.messages.context_processors.messages",
            ]
        },
    }
]
STATIC_URL = "static/"
ASGI_APPLICATION = "config.asgi.application"

REST_FRAMEWORK = {
    "DEFAULT_AUTHENTICATION_CLASSES": ["gradian_auth.drf.MiddlewareAuthentication"],
    "DEFAULT_PERMISSION_CLASSES": ["gradian_auth.drf.IsPanelUser"],
    "DEFAULT_RENDERER_CLASSES": ["rest_framework.renderers.JSONRenderer"],
    "EXCEPTION_HANDLER": "gradian_auth.drf.exception_handler",
    "UNAUTHENTICATED_USER": None,
}

# Required: copy .env.example to .env. See packages/gradian-keycloak/README.md for each setting.
KEYCLOAK_PUBLIC_URL = os.environ["KEYCLOAK_PUBLIC_URL"]
KEYCLOAK_URL = os.environ["KEYCLOAK_URL"]
KEYCLOAK_CLIENT_ID = os.environ["KEYCLOAK_CLIENT_ID"]
KEYCLOAK_CLIENT_SECRET = os.getenv("KEYCLOAK_CLIENT_SECRET") or os.getenv(
    "GRADIAN_SEED_SECRET", ""
)

# Sign-in on this service's own pages (people arrive here by redirect from the panel).
GRADIAN_SERVICE_URL = os.environ.get("GRADIAN_SERVICE_URL", "http://localhost:8010")
GRADIAN_FRONTEND_URL = os.environ.get("GRADIAN_FRONTEND_URL", "http://localhost:5173")
GRADIAN_COOKIE_AUTH = True
GRADIAN_PUBLIC_PATHS = ("/health", "/auth")

ROOT_URLCONF = "config.urls"
WSGI_APPLICATION = "config.wsgi.application"

# Each team owns its own database.
DATABASES = {
    "default": {"ENGINE": "django.db.backends.sqlite3", "NAME": BASE_DIR / "db.sqlite3"}
}

USE_TZ = True
TIME_ZONE = "Asia/Tehran"

# Browser cookies are shared across localhost ports. Keep Django admin sessions separate.
SESSION_COOKIE_NAME = "team10_session"
CSRF_COOKIE_NAME = "team10_csrf"
TEAM_FRONTEND_URL = os.getenv("TEAM_FRONTEND_URL", "http://localhost:8110").rstrip("/")
CORS_ALLOWED_ORIGINS = [TEAM_FRONTEND_URL]
CORS_ALLOW_CREDENTIALS = True
CORS_URLS_REGEX = r"^/api/"
CSRF_TRUSTED_ORIGINS = [TEAM_FRONTEND_URL]
