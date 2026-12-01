"""Pruebas locales del contrato Lambda con dobles de AWS."""

from contextlib import redirect_stdout
import io
import json
from pathlib import Path
import sys
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "lambda"))
sys.path.insert(0, str(ROOT / "scripts"))

from contract import ROUTES
from data import DataApi
from handler import handle_http, request_body, rpc_dispatch, cognito_trigger
from errors import ApiError
from identity import Identity, PublicTokens
from media import Media
import smoke

ACTOR = "90000000-0000-4000-8000-000000000001"
OTHER = "90000000-0000-4000-8000-000000000002"
COACH = "20000000-0000-4000-8000-000000000001"
PERSON = Identity(ACTOR, "Perfil de prueba", "student", "cognito-prueba")


class Resuming(Exception):
    response = {"Error": {"Code": "DatabaseResumingException"}}


class FakeData:
    def __init__(self):
        self.calls = []
        self.result = {"data": None}
        self.resumes = 0

    def execute_statement(self, **request):
        self.calls.append(request)
        if self.resumes:
            self.resumes -= 1
            raise Resuming()
        half = len(raw := json.dumps(self.result)) // 2
        return {"formattedRecords": json.dumps([{"fragment": raw[:half]}, {"fragment": raw[half:]}])}


def event(route, body, *, actor=ACTOR, token_use="id"):
    request = {"http": {"method": "POST"}}
    if actor is not None:
        request["authorizer"] = {"jwt": {"claims": {
            "sub": actor, "name": "Perfil de prueba", "token_use": token_use, "cognito:username": "cognito-prueba",
        }}}
    return {"rawPath": "/v1/" + route, "requestContext": request, "body": json.dumps(body)}


class BackendTests(unittest.TestCase):
    def setUp(self):
        self.aws = FakeData()
        self.sleep = Mock()
        self.data = DataApi(self.aws, "cluster", "secret", "gymtastic", sleep=self.sleep)
        self.jwt = PublicTokens("https://issuer.example", "audience")

    def request(self, route, body, **options):
        with patch("handler.database", return_value=self.data):
            response = handle_http(event(route, body, **options), None, rpc_dispatch, identity_loader=lambda: self.jwt)
        return response["statusCode"], json.loads(response["body"])

    def test_route_inventory_matches_documentation_and_gateway(self):
        import re

        contract = (ROOT / "API.md").read_text()
        rows = re.findall(r"^\| ([a-z-]+/[A-Za-z]+) \|.*$", contract, flags=re.MULTILINE)
        self.assertCountEqual(rows, ROUTES)
        public = {name for name, spec in ROUTES.items() if spec.public}
        cloudformation = (ROOT / "iac" / "api.yaml").read_text()
        configured = re.findall(r"RouteKey: 'POST /v1/([^']+)'\n\s+AuthorizationType: NONE", cloudformation)
        self.assertCountEqual(public, configured)

    def test_only_sub_is_actor_and_mismatch_never_reaches_data_api(self):
        route = "favorites/addFavorite"
        self.assertEqual(self.request(route, {"studentId": OTHER, "coachId": COACH})[1]["error"]["detail"], "actor_mismatch")
        self.assertFalse(self.aws.calls)
        status, result = self.request(route, {"studentId": ACTOR, "coachId": COACH})
        self.assertEqual((status, result), (200, {"data": None}))
        params = {item["name"]: item["value"] for item in self.aws.calls[0]["parameters"]}
        self.assertEqual(params["actor"], {"stringValue": ACTOR})
        self.assertEqual(json.loads(params["body"]["stringValue"]), {"student_id": ACTOR, "coach_id": COACH})
        self.assertNotIn(ACTOR, self.aws.calls[0]["sql"])

    def test_ids_in_body_cannot_authenticate_or_override_token_use(self):
        route = "chat/getConversations"
        self.assertEqual(self.request(route, {"studentId": ACTOR}, actor=None)[0], 401)
        self.assertEqual(self.request(route, {"studentId": ACTOR}, token_use="access")[0], 401)
        self.assertFalse(self.aws.calls)

    def test_nested_profile_identity_is_checked(self):
        profile = {
            "userId": OTHER, "goals": [], "level": "beginner", "modality": "hybrid", "radiusKm": 10,
            "budgetMin": 0, "budgetMax": 100, "currencyCode": "BOB", "onboardingCompleted": False,
        }
        self.assertEqual(self.request("student-profile/updateStudentProfile", {"profile": profile})[0], 409)
        self.assertFalse(self.aws.calls)

    def test_public_anonymous_event_remains_anonymous_with_token(self):
        route = "analytics/track"
        body = {"name": "signUp", "userId": None, "properties": {"CustomKey": [1]}}
        for actor in (None, ACTOR):
            self.assertEqual(self.request(route, body, actor=actor)[0], 200)
            params = {item["name"]: item["value"] for item in self.aws.calls[-1]["parameters"]}
            self.assertEqual(json.loads(params["body"]["stringValue"]), {"name": "sign_up", "properties": {"CustomKey": [1]}})
        self.assertEqual(self.request(route, {"name": "signUp", "userId": OTHER}, actor=None)[0], 409)

    def test_plan_limits_and_blocked_pair_map_to_state_error(self):
        for route, body, error in (
            ("plans/setPlanActive", {"coachId": COACH, "planId": OTHER, "isActive": True}, "plan_limit_reached"),
            ("chat/getMessages", {"conversationId": COACH}, "blocked_pair"),
            ("swipes/recordSwipe", {"coachId": COACH, "studentId": ACTOR, "type": "favorite", "sessionId": "s"}, "blocked_pair"),
        ):
            with self.subTest(route=route):
                self.aws.result = {"db_error": {"code": "P0001", "message": error}}
                status, result = self.request(route, body)
                self.assertEqual(status, 409)
                self.assertEqual(result["error"]["code"], "state_error")
                self.assertEqual(result["error"]["detail"], error)

    def test_constraint_errors_and_unexpected_sql(self):
        route, body = "reviews/createReview", {"coachId": COACH, "studentId": ACTOR, "rating": 5}
        for db_error, status, expected in (
            ({"code": "23505", "constraint": "uq_reviews_student_coach"}, 409, "uq_reviews_student_coach"),
            ({"code": "23514", "constraint": "reviews_rating_check"}, 400, "reviews_rating_check"),
            ({"code": "P0001", "message": "unexpected"}, 500, "database_error"),
        ):
            self.aws.result = {"db_error": db_error}
            actual_status, result = self.request(route, body)
            self.assertEqual((actual_status, result["error"]["detail"]), (status, expected))

    def test_swipe_alias_and_result_have_current_product_shape(self):
        self.aws.result = {"data": {
            "swipe": {"id": OTHER, "student_id": ACTOR, "coach_id": COACH, "created_at": "2026-11-30T10:00:00+00:00",
                      "type": "favorite", "session_id": "s"},
            "is_match": False, "limits": {"undos_used_in_session": 0, "has_undoable_swipe": True},
        }}
        route = "swipes/recordSwipe"
        status, result = self.request(route, {"studentId": ACTOR, "coachId": COACH, "type": "like", "sessionId": "s"})
        self.assertEqual(status, 200)
        self.assertEqual(result["data"]["swipe"]["createdAt"], "2026-11-30T10:00:00Z")
        self.assertEqual(set(result["data"]["limits"]), {"undosUsedInSession", "hasUndoableSwipe"})
        params = {item["name"]: item["value"] for item in self.aws.calls[0]["parameters"]}
        self.assertEqual(json.loads(params["body"]["stringValue"])["type"], "favorite")

    def test_resuming_is_retried_without_retrying_ambiguous_failures(self):
        self.aws.resumes = 2
        self.aws.result = {"data": []}
        self.assertEqual(self.request("ads/getActiveAds", {}, actor=None), (200, {"data": []}))
        self.assertEqual(self.sleep.call_count, 2)
        self.assertEqual(len(self.aws.calls), 3)
        self.aws.resumes = 30
        self.assertEqual(self.request("ads/getActiveAds", {}, actor=None)[0], 503)

    def test_invalid_json_values(self):
        for raw in ('{"properties":{"number":NaN}}', '{"properties":{"number":1e999}}', '{"x":'):
            with self.subTest(raw=raw), self.assertRaises(ApiError):
                request_body({"body": raw})


class MediaTests(unittest.TestCase):
    def setUp(self):
        self.s3 = Mock()
        self.s3.generate_presigned_url.return_value = "https://signed.example/"
        self.data = Mock()
        self.media = Media(self.s3, self.data, "public", "private", "https://cdn.example")

    def test_presign_enforces_owner_mime_and_signed_length(self):
        url = self.media.presign(PERSON, "avatars", f"avatars/{ACTOR}/x.png", "image/png", 200)
        self.assertEqual(url["publicUrl"], f"https://cdn.example/avatars/{ACTOR}/x.png")
        request = self.s3.generate_presigned_url.call_args.kwargs
        self.assertEqual((request["HttpMethod"], request["Params"]["ContentLength"]), ("PUT", 200))
        self.assertEqual(request["Params"]["ContentType"], "image/png")
        self.assertEqual(request["ExpiresIn"], 300)
        for path, mime, size, detail in (
            (f"avatars/{OTHER}/x.png", "image/png", 200, "invalid_document_path"),
            (f"avatars/{ACTOR}/x.png", "image/png", 5 * 1024 * 1024 + 1, "invalid_media_size"),
            (f"avatars/{ACTOR}/x.png", "image/jpeg", 200, "invalid_media_type"),
            (f"avatars/{ACTOR}/../x.png", "image/png", 200, "invalid_document_path"),
        ):
            with self.assertRaises(ApiError) as error:
                self.media.presign(PERSON, "avatars", path, mime, size)
            self.assertEqual(error.exception.body["error"]["detail"], detail)
        self.assertEqual(self.s3.generate_presigned_url.call_count, 1)

    def test_gallery_checks_coach_ownership_in_database(self):
        self.media.presign(PERSON, "coach-gallery", f"gallery/{COACH}/photo.webp", "image/webp", 200)
        self.data.rpc.assert_called_once_with(PERSON, "media/presignAuth", {"owner": COACH})

    def test_private_signed_read_requires_relationship(self):
        reference = f"storage://chat-media/chat/{OTHER}/x.png"
        self.data.rpc.return_value = False
        with self.assertRaises(ApiError) as error:
            self.media.resolve(PERSON, reference)
        self.assertEqual(error.exception.status, 403)
        self.data.rpc.assert_called_once_with(PERSON, "media/readAuth", {"owner": OTHER, "reference": reference})
        self.data.rpc.return_value = True
        self.assertEqual(self.media.resolve(PERSON, reference), "https://signed.example/")
        self.assertEqual(self.s3.generate_presigned_url.call_args.kwargs["ExpiresIn"], 60)

    def test_late_upload_deleted_only_in_matching_bucket_after_tombstone(self):
        self.data.deleted_media_owner.return_value = True
        self.media.remove_late_upload("public", f"chat/{ACTOR}/x.png")
        self.s3.delete_object.assert_not_called()
        self.media.remove_late_upload("private", f"chat/{ACTOR}/x.png")
        self.s3.delete_object.assert_called_once_with(Bucket="private", Key=f"chat/{ACTOR}/x.png")


class CognitoTests(unittest.TestCase):
    def test_pre_signup_rejects_roles_outside_contract(self):
        event = {"triggerSource": "PreSignUp_SignUp", "request": {"userAttributes": {"custom:role": "admin"}}}
        with self.assertRaises(ValueError):
            cognito_trigger(event, None)

    def test_confirmation_and_recovery_enqueue_without_database_or_tokens(self):
        attrs = {"sub": ACTOR, "name": "Nombre", "custom:role": "coach", "email": "persona@example.test", "extra": "dato"}
        for source in ("PostConfirmation_ConfirmSignUp", "PostConfirmation_ConfirmForgotPassword"):
            event = {"triggerSource": source, "request": {"userAttributes": attrs}}
            with patch("handler.enqueue_self") as queue, patch("handler.database") as data:
                self.assertIs(cognito_trigger(event, None), event)
                queue.assert_called_once_with(None, {"provisionProfile": {key: attrs[key] for key in attrs if key != "extra"}})
                data.assert_not_called()

    def test_background_profile_provision_uses_cognito_sub(self):
        with patch("handler.database") as db:
            cognito_trigger({"provisionProfile": {"sub": ACTOR, "custom:role": "coach"}}, None)
            profile = db.return_value.provision.call_args.args[0]
            self.assertEqual((profile.sub, profile.role), (ACTOR, "coach"))

    def test_smoke_flow_with_double_confirms_and_recovers_then_cleans_up(self):
        operations = []
        args = SimpleNamespace(region="local", stage="dev", email="persona@example.test",
                               admin_confirm=False, check_recovery=True, keep_account=False)

        def fake_aws(_region, service, operation, payload):
            operations.append(operation)
            if service == "cloudformation":
                values = {"UserPoolClientId": "client", "UserPoolId": "pool", "ApiUrl": "https://api.example"}
                return {"Stacks": [{"Outputs": [{"OutputKey": k, "OutputValue": v} for k, v in values.items()]}]}
            if operation == "initiate-auth":
                return {"AuthenticationResult": {"IdToken": "fake"}}
            if operation.startswith("confirm-"):
                self.assertEqual(payload["ConfirmationCode"], "123456")
            return {}

        def fake_http(url, method, headers=None, data=None):
            if method == "PUT":
                self.assertEqual(len(data), int(headers["Content-Length"]))
            if method == "GET":
                return smoke.png()
            if url.endswith("/getProfile"):
                return b'{"data":{"role":"student","id":"' + ACTOR.encode() + b'"}}'
            if url.endswith("/presign"):
                self.assertEqual(json.loads(data)["sizeBytes"], len(smoke.png()))
                return b'{"data":{"uploadUrl":"https://signed.example","publicUrl":"https://cdn.example"}}'
            return b'{"data":null}'

        with patch("smoke.aws", side_effect=fake_aws), patch("smoke.request", side_effect=fake_http), \
                patch("smoke.getpass", return_value="123456"), redirect_stdout(io.StringIO()):
            smoke.run(args)
        self.assertEqual(operations[2:], [
            "sign-up", "confirm-sign-up", "initiate-auth", "forgot-password", "confirm-forgot-password", "initiate-auth",
        ])


if __name__ == "__main__":
    unittest.main()
