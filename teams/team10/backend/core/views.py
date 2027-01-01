from urllib.parse import urlencode

from django.conf import settings
from django.core.exceptions import PermissionDenied
from django.http import HttpRequest, HttpResponse, JsonResponse
from django.shortcuts import redirect
from django.views.decorators.cache import never_cache
from gradian_auth.decorators import current_principal, require_page_user, require_user
from gradian_auth.oidc import panel_url
from gradian_auth.principals import UserPrincipal
from rest_framework.decorators import api_view
from rest_framework.response import Response

TEAM = 10
SERVICE = "other-services"


def health(request: HttpRequest) -> JsonResponse:
    return JsonResponse({"status": "ok"})


@require_user()
def index(request: HttpRequest) -> JsonResponse:
    """Who is calling, from the validated Keycloak token. Authorize by `principal.panel`."""
    principal = current_principal(request)
    if not isinstance(principal, UserPrincipal):
        raise PermissionDenied
    return JsonResponse(
        {
            "team": TEAM,
            "service": SERVICE,
            "sub": principal.sub,
            "mobile": principal.identity.mobile,
            "role": principal.panel,
        }
    )


@require_user("professor", "admin")
def staff(request: HttpRequest) -> JsonResponse:
    """Example of an endpoint restricted to some roles: anyone else gets 403."""
    return JsonResponse({"team": TEAM, "area": "staff"})


SERVICES = {
    "student.top-ranker-experiences": "تجارب رتبه\u200cهای برتر و رفع اشکال درسی",
    "student.experience-exchange": "شبکه اجتماعی تبادل تجربیات",
    "consultant.profile": "تکمیل پروفایل حرفه\u200cای",
    "consultant.add-experiences": "اضافه کردن تجربیات",
    "professor.profile": "تکمیل پروفایل حرفه\u200cای",
    "professor.create-course": "ایجاد دوره آموزشی",
}


def selected_service(request, role):
    key = request.GET.get("service")
    if key is not None and (key not in SERVICES or key.split(".")[0] != role):
        raise PermissionDenied
    return key


@never_cache
@require_page_user()
def app(request: HttpRequest) -> HttpResponse:
    principal = current_principal(request)
    key = selected_service(request, principal.panel)
    query = "?" + urlencode({"service": key}) if key else ""
    return redirect(settings.TEAM_FRONTEND_URL + "/" + query)


@never_cache
@api_view(["GET"])
def me(request):
    """Return the authenticated user's display data for this team."""
    user = request.user
    key = selected_service(request, user.panel)
    return Response(
        {
            "name": f"{user.identity.first_name} {user.identity.last_name}",
            "role": user.panel,
            "team": TEAM,
            "service": SERVICES[key] if key else SERVICE,
            "panel_url": panel_url(user),
        }
    )
