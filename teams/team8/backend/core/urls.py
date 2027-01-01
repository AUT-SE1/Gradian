from django.urls import path

from . import views

urlpatterns = [
    path("health", views.health),
    path("app", views.app),
    path("api/me", views.me),
    path("staff", views.staff),
    path("", views.index),
]
