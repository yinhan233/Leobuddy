from __future__ import annotations

import base64
import os
from urllib.parse import parse_qs

import httpx
import pytest
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa
from fastapi.testclient import TestClient

os.environ.setdefault("DATABASE_URL", "sqlite:///./data/test_leobuddy.db")

from app.main import app  # noqa: E402
from app.services.hzau import client as campus  # noqa: E402


TEST_STUDENT_A = "9988000000001"
TEST_STUDENT_B = "9988000000002"
TEST_PASSWORD = "synthetic-campus-password"

# A small PNG for the fixture login challenge.
CAPTCHA_PNG = base64.b64decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aVioAAAAASUVORK5CYII="
)


def make_campus_client():
    private_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    public_key = private_key.public_key().public_bytes(
        serialization.Encoding.PEM,
        serialization.PublicFormat.SubjectPublicKeyInfo,
    )
    login_page = '<input name="execution" value="fixture"><script>var casServerCaptchaShow = true</script>'

    def upstream(request: httpx.Request) -> httpx.Response:
        path = request.url.path
        host = request.url.host
        student = request.headers.get("cookie", "").partition("fixture-user=")[2].split(";")[0]
        if path == "/cas/jwt/publicKey":
            return httpx.Response(200, content=public_key)
        if path == "/cas/captcha.jpg":
            return httpx.Response(200, content=CAPTCHA_PNG, headers={"content-type": "image/png"})
        if path == "/cas/login" and request.method == "GET":
            return httpx.Response(200, text=login_page)
        if path == "/cas/login" and request.method == "POST":
            form = parse_qs(request.content.decode())
            cipher = form["password"][0].removeprefix("__RSA__")
            password = private_key.decrypt(base64.b64decode(cipher), padding.PKCS1v15()).decode()
            if password != TEST_PASSWORD or form.get("captcha") != ["1234"]:
                return httpx.Response(200, text=f"{login_page} 用户名或密码错误")
            student = form["username"][0]
            return httpx.Response(302, headers={
                "location": "https://portal-paas.hzau.edu.cn/?ticket=ST-fixture",
                "set-cookie": f"fixture-user={student}; Domain=hzau.edu.cn; Path=/",
            })
        if host == "portal-paas.hzau.edu.cn":
            return httpx.Response(200, text="Campus portal")
        if path.endswith("/getSection"):
            return httpx.Response(200, json={"data": {}})
        if not student:
            return httpx.Response(302, headers={"location": f"{campus.CAS_BASE}/login"})
        surname = "甲" if student == TEST_STUDENT_A else "乙"
        if path == "/swlogin":
            return httpx.Response(200, text='<input id="dqxnm" value="2026"><input id="dqxqm" value="3">')
        if path.startswith("/kbcx"):
            return httpx.Response(200, json={
                "xsxx": {"XM": f"验收账号{surname}", "JGMC": "测试学院", "ZYMC": "测试专业"},
                "kbList": [
                    {"kcmc": f"课表课程{surname}", "xqj": "1", "jcs": "3-4",
                     "zcd": "1-16周(双)", "cdmc": "三教A203", "xm": "测试教师"},
                ],
            })
        if path.startswith("/cjcx"):
            page = parse_qs(request.content.decode())["queryModel.currentPage"][0]
            return httpx.Response(200, json={
                "items": [{"kcmc": f"成绩课程{surname}{page}", "xf": "3", "cj": "96", "jd": "4.0"}],
                "totalPage": 2,
            })
        if path.startswith("/kwgl"):
            return httpx.Response(200, json={"items": [
                {"kcmc": f"考试课程{surname}", "kssj": "12-23 09:00", "cdmc": "三教A203", "zwh": "12"},
            ]})
        return httpx.Response(404)

    transport = httpx.MockTransport(upstream)

    def client(cookies=None):
        return httpx.AsyncClient(transport=transport, cookies=cookies, follow_redirects=True)

    return client


@pytest.fixture
def campus_workspace(monkeypatch):
    monkeypatch.setattr(campus, "_make_client", make_campus_client())
    with TestClient(app) as client:
        yield client


def portal_login(client, student_no: str, password: str = TEST_PASSWORD):
    challenge = client.get("/api/hzau/login-init").json()
    assert challenge["captcha_required"] is True
    assert client.get("/api/hzau/captcha", params={"session_id": challenge["session_id"]}).status_code == 200
    return client.post("/api/hzau/portal-login", json={
        "username": student_no, "password": password,
        "session_id": challenge["session_id"], "captcha": "1234",
    })


def test_personal_campus_queries_follow_the_verified_account(campus_workspace):
    client = campus_workspace
    assert portal_login(client, TEST_STUDENT_A, "bad-password").status_code == 401
    data_a = portal_login(client, TEST_STUDENT_A).json()
    data_b = portal_login(client, TEST_STUDENT_B).json()
    headers_a = {"Authorization": f"Bearer {data_a['access_token']}"}
    headers_b = {"Authorization": f"Bearer {data_b['access_token']}"}
    assert data_a["user"]["is_demo"] is False
    assert client.get("/api/auth/me", headers=headers_a).json()["username"] == "验收账号甲"

    assert client.get("/api/schedule/weekly?week_no=14", headers=headers_a).json()["courses"][0]["course_name"] == "课表课程甲"
    assert client.get("/api/schedule/weekly?week_no=15", headers=headers_a).json()["courses"] == []
    assert client.post("/api/schedule/sync", headers=headers_a, json={"mode": "CAS"}).json()["synced_count"] == 1
    assert client.post("/api/schedule/sync", headers=headers_a, json={"mode": "MOCK"}).status_code == 400

    grades_a = client.get("/api/hzau/grades", headers=headers_a).json()
    assert grades_a["source"] == "HZAU_BYJXYT"
    assert [row["course_name"] for row in grades_a["grades"]] == ["成绩课程甲1", "成绩课程甲2"]
    assert client.get("/api/hzau/exams", headers=headers_b).json()["exams"][0]["course_name"] == "考试课程乙"

    foreign = client.get("/api/hzau/grades", headers=headers_a, params={"session_id": data_b["hzau_session_id"]})
    assert foreign.status_code == 401
    no_bearer = client.get("/api/hzau/grades", params={"session_id": data_b["hzau_session_id"]})
    assert no_bearer.status_code == 401
    assert client.post("/api/auth/login", json={"student_no": TEST_STUDENT_A, "password": TEST_PASSWORD}).status_code == 401

    assert client.post("/api/auth/logout", headers=headers_a).status_code == 200
    assert client.get("/api/auth/me", headers=headers_a).status_code == 401
    assert client.get("/api/hzau/grades?allow_mock=true", headers=headers_a).status_code == 401
    assert client.get("/api/hzau/grades", headers=headers_b).json()["grades"][0]["course_name"] == "成绩课程乙1"
