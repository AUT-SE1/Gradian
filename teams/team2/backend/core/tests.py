from types import SimpleNamespace
from unittest.mock import patch

from django.conf import settings
from django.test import SimpleTestCase
from gradian_auth.principals import UserPrincipal

from .views import SERVICES, TEAM


class StarterTests(SimpleTestCase):
    def test_public_and_protected_routes(self):
        self.assertEqual(self.client.get("/health").json(), {"status": "ok"})
        for path in ("/", "/staff", "/api/me"):
            self.assertEqual(self.client.get(path).status_code, 401)
        self.assertTrue(self.client.get("/app").url.startswith("/auth/login?"))

    @patch("gradian_auth.middleware.authenticate_token")
    def test_service_role_and_redirect(self, authenticate):
        self.client.cookies["gradian_token"] = "test"
        identity = SimpleNamespace(first_name="Sara", last_name="Azadi")
        for key, title in SERVICES.items():
            role = key.split(".")[0]
            authenticate.return_value = UserPrincipal(identity, role), {}
            query = "?service=" + key
            self.assertEqual(
                self.client.get("/app" + query).url,
                settings.TEAM_FRONTEND_URL + "/" + query,
            )
            response = self.client.get(
                "/api/me" + query, HTTP_ORIGIN=settings.TEAM_FRONTEND_URL
            )
            self.assertEqual(
                response["Access-Control-Allow-Origin"], settings.TEAM_FRONTEND_URL
            )
            self.assertEqual(
                response.json(),
                {
                    "name": "Sara Azadi",
                    "role": role,
                    "team": TEAM,
                    "service": title,
                    "panel_url": settings.GRADIAN_FRONTEND_URL + "/" + role,
                },
            )
            other = "admin" if role == "student" else "student"
            authenticate.return_value = UserPrincipal(identity, other), {}
            for path in ("/app", "/api/me"):
                self.assertEqual(self.client.get(path + query).status_code, 403)

    def test_foreign_origin_has_no_access(self):
        response = self.client.get("/api/me", HTTP_ORIGIN="https://other.example")
        self.assertNotIn("Access-Control-Allow-Origin", response)
