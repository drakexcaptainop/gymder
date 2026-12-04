#!/usr/bin/env python3
"""Carga coaches y estudiantes ficticios en el stack dev ya desplegado.

Usa los mismos caminos que la app (Cognito, API y subida prefirmada). La única
operación administrativa es confirmar las cuentas. Los correos apuntan al
simulador de buzones de Amazon SES, así que no llegan a ninguna persona.
Se puede repetir: lo que ya existe se conserva.

    DEMO_PASSWORD='...' python3 aws/scripts/seed_demo.py --profile gymder-deployer
"""

import argparse
import json
import os
import subprocess
import time
from urllib.error import HTTPError
from urllib.request import Request, urlopen
from uuid import uuid4

REGION = "us-east-1"
STAGE = "dev"
# Fotos de Unsplash (https://unsplash.com/license), solo para datos de demostración.
PHOTO = "https://images.unsplash.com/photo-{}?w={}&h={}&fit=crop&fm=jpg&q=80"
CANCEL = "Plan de demostración: puedes cancelar avisando con 48 horas de anticipación."


def email(handle):
    return f"success+{handle}@simulator.amazonses.com"


def coach(handle, name, city, zone, years, specialties, modality, price, bio, schedule, avatar, gallery, languages=("Español",)):
    return dict(handle=handle, name=name, city=city, zone=zone, years=years, specialties=specialties, modality=modality,
                price=price, bio=bio, schedule=schedule, avatar=avatar, gallery=gallery, languages=list(languages))


COACHES = [
    coach("coach.mateo", "Mateo Rojas", "Cochabamba", "Cala Cala", 7, ["Fuerza", "Hipertrofia"], "hybrid", 350,
          "Perfil de demostración. Entreno fuerza e hipertrofia con técnica primero y progresión medible.",
          "Lunes a viernes de 06:00 a 12:00 y de 17:00 a 21:00", "1500648767791-00dcc994a43e",
          ["1581009146145-b5ef050c2e1e", "1517836357463-d25dfeac3438", "1583454110551-21f2fa2afe61"], ("Español", "Inglés")),
    coach("coach.valeria", "Valeria Quispe", "La Paz", "Sopocachi", 5, ["Yoga", "Pilates"], "online", 220,
          "Perfil de demostración. Yoga y pilates para ganar movilidad y dormir mejor, a tu ritmo.",
          "Lunes, miércoles y viernes de 07:00 a 19:00", "1544005313-94ddf0286df2",
          ["1544367567-0f2fcb009e0b", "1506126613408-eca07ce68773", "1518611012118-696072aa579a"], ("Español", "Quechua")),
    coach("coach.diego", "Diego Flores", "Cochabamba", "Recoleta", 4, ["Running", "Funcional", "Pérdida de grasa"], "inPerson", 280,
          "Perfil de demostración. Preparo desde tus primeros 5K hasta tu media maratón.",
          "Martes a sábado de 05:30 a 10:00", "1507003211169-0a1dd7228f2d",
          ["1552674605-db6ffd4facb5", "1476480862126-209bfaa8edc8", "1599058917212-d750089bc07e"]),
    coach("coach.camila", "Camila Vargas", "Santa Cruz", "Equipetrol", 6, ["Crossfit", "Funcional", "Fuerza"], "hybrid", 420,
          "Perfil de demostración. Entrenamientos funcionales intensos, escalados a tu nivel.",
          "Lunes a sábado de 08:00 a 20:00", "1494790108377-be9c29b29330",
          ["1548690312-e3b507d8c110", "1594381898411-846e7d193883", "1541534741688-6078c6bfb5c5"], ("Español", "Portugués")),
    coach("coach.andres", "Andrés Mamani", "La Paz", "Calacoto", 8, ["Calistenia", "Fuerza"], "inPerson", 300,
          "Perfil de demostración. De cero a tu primera dominada, y después mucho más.",
          "Lunes a viernes de 15:00 a 21:00", "1506794778202-cad84cf45f1d",
          ["1526506118085-60ce8714f8c5", "1532029837206-abbe2b7620e3", "1605296867304-46d5465a13f1"]),
    coach("coach.lucia", "Lucía Fernández", "Santa Cruz", "Las Palmas", 10, ["Rehabilitación", "Adulto mayor", "Pilates"], "hybrid", 380,
          "Perfil de demostración. Vuelve a moverte sin dolor con un plan cuidadoso y constante.",
          "Lunes a viernes de 09:00 a 17:00", "1534528741775-53994a69daeb",
          ["1571019614242-c5c5dee9f50b", "1571019613454-1cb2f99b2d8b", "1518310383802-640c2de311b2"], ("Español", "Inglés")),
]

STUDENTS = [
    dict(handle="alumno.sofia", name="Sofía Gutiérrez", city="Cochabamba", goals=["Fuerza", "Ganar músculo"], level="beginner",
         modality="hybrid", age=24, avatar="1438761681033-6461ffad8d80", likes=["coach.mateo", "coach.camila", "coach.andres"],
         talks=[("coach.mateo", "accepted", 5, "Explica la técnica con paciencia. Muy recomendado."),
                ("coach.diego", "pending", None, None)]),
    dict(handle="alumno.roberto", name="Roberto Salazar", city="La Paz", goals=["Rehabilitación", "Movilidad"], level="beginner",
         modality="online", age=52, avatar="1472099645785-5658abf4ff4e", likes=["coach.lucia", "coach.valeria"],
         talks=[("coach.lucia", "accepted", 5, "Recuperé movilidad sin forzar. Excelente acompañamiento."),
                ("coach.valeria", "accepted", 4, "Clases claras y tranquilas.")]),
    dict(handle="alumno.karen", name="Karen Mendoza", city="Santa Cruz", goals=["Bajar de peso", "Resistencia"], level="intermediate",
         modality="inPerson", age=31, avatar="1574680096145-d05b474e2155", likes=["coach.camila", "coach.diego"],
         talks=[("coach.camila", "accepted", 4, "Sesiones exigentes y bien organizadas."),
                ("coach.mateo", "pending", None, None)]),
    dict(handle="alumno.bruno", name="Bruno Pereira", city="Cochabamba", goals=["Preparación para competencia", "Fuerza"], level="advanced",
         modality="inPerson", age=27, avatar="1567013127542-490d757e51fc", likes=["coach.andres", "coach.mateo"],
         talks=[("coach.andres", "accepted", 5, "Mis dominadas mejoraron muchísimo."),
                ("coach.mateo", "accepted", 5, "Buena planificación de cargas.")]),
]


def plans(item):
    base, mode = item["price"], item["modality"]
    focus = item["specialties"][0]
    rows = [
        ("start", "Inicio", base, "online" if mode != "inPerson" else mode, 2, False, None,
         ["Rutina personalizada", "Seguimiento semanal por chat", "Videos de técnica"]),
        ("plus", "Progreso", round(base * 1.5), mode, 3, True, None,
         ["Tres sesiones guiadas por semana", "Plan de alimentación orientativo", "Chat de seguimiento"]),
        ("pro", "Transformación", round(base * 2.2), mode, 5, False, 12,
         ["Cinco sesiones por semana", "Evaluación inicial y mensual", "Plan de alimentación orientativo", "Chat prioritario"]),
    ]
    for order, (tier, label, price, modality, sessions, popular, weeks, includes) in enumerate(rows, 1):
        yield dict(tier=tier, title=f"{label} · {focus}", description=f"Plan {label.lower()} de {focus.lower()} con {item['name']}.",
                   durationWeeks=weeks, price=price, currencyCode="BOB", billingPeriod="monthly", modality=modality,
                   sessionsPerWeek=sessions, includes=includes, targetAudience="Personas con ganas de ser constantes.",
                   requirements="Ropa deportiva.", cancellationPolicy=CANCEL, isPopular=popular, sortOrder=order, isActive=True)


class ApiFailure(RuntimeError):
    def __init__(self, what, status, body):
        super().__init__(f"{what}: HTTP {status} {body}")
        self.body = body


def http(url, method="POST", headers=None, data=None):
    try:
        with urlopen(Request(url, data, headers or {}, method=method), timeout=45) as result:
            return result.status, result.read()
    except HTTPError as error:
        return error.code, error.read()


class Seeder:
    def __init__(self, profile, password):
        self.profile = profile
        self.password = password
        auth = self.outputs("auth")
        self.pool, self.client = auth["UserPoolId"], auth["UserPoolClientId"]
        self.api = self.outputs("api")["ApiUrl"]

    def aws(self, *args):
        result = subprocess.run(["aws", *args, "--profile", self.profile, "--region", REGION, "--output", "json"],
                                capture_output=True, text=True)
        if result.returncode:
            raise RuntimeError(result.stderr.strip()[-300:])
        return json.loads(result.stdout or "{}")

    def outputs(self, name):
        stack, = self.aws("cloudformation", "describe-stacks", "--stack-name", f"gymder-{STAGE}-{name}")["Stacks"]
        return {item["OutputKey"]: item["OutputValue"] for item in stack["Outputs"]}

    def cognito(self, operation, payload):
        status, body = http(f"https://cognito-idp.{REGION}.amazonaws.com/", headers={
            "X-Amz-Target": f"AWSCognitoIdentityProviderService.{operation}",
            "Content-Type": "application/x-amz-json-1.0",
        }, data=json.dumps(payload).encode())
        parsed = json.loads(body or b"{}")
        if status != 200:
            raise ApiFailure(operation, status, parsed.get("__type", ""))
        return parsed

    def account(self, handle, name, role):
        """Crea la cuenta si falta y devuelve (llamada autenticada, id de perfil)."""
        address = email(handle)
        try:
            self.cognito("SignUp", {"ClientId": self.client, "Username": address, "Password": self.password,
                                    "UserAttributes": [{"Name": "email", "Value": address}, {"Name": "name", "Value": name},
                                                       {"Name": "custom:role", "Value": role}]})
        except ApiFailure as error:
            if "UsernameExists" not in str(error.body):
                raise
        else:
            self.aws("cognito-idp", "admin-confirm-sign-up", "--user-pool-id", self.pool, "--username", address)
        token = self.cognito("InitiateAuth", {"ClientId": self.client, "AuthFlow": "USER_PASSWORD_AUTH",
                                              "AuthParameters": {"USERNAME": address, "PASSWORD": self.password}})[
            "AuthenticationResult"]["IdToken"]

        def call(route, body=None):
            for attempt in range(6):
                status, raw = http(f"{self.api}/v1/{route}", headers={
                    "Authorization": "Bearer " + token, "Content-Type": "application/json"},
                    data=json.dumps(body or {}).encode())
                parsed = json.loads(raw or b"{}")
                if status < 300:
                    return parsed.get("data")
                # La base puede estar despertando y el perfil se crea en segundo plano.
                waking = status in (502, 503, 504)
                provisioning = route == "account/getProfile" and "profile_not_found" in json.dumps(parsed)
                if attempt < 5 and (waking or provisioning):
                    time.sleep(6)
                    continue
                raise ApiFailure(route, status, parsed)

        return call, call("account/getProfile")["id"]

    def upload(self, call, bucket, prefix, owner, photo, width, height):
        status, image = http(PHOTO.format(photo, width, height), "GET", {"User-Agent": "gymder-demo-seed"})
        if status != 200:
            raise RuntimeError(f"No se pudo descargar la foto {photo} (HTTP {status}).")
        signed = call("media/presign", {"bucket": bucket, "path": f"{prefix}/{owner}/{uuid4().hex}.jpg",
                                        "contentType": "image/jpeg", "sizeBytes": len(image)})
        status, _ = http(signed["uploadUrl"], "PUT", {"Content-Type": "image/jpeg", "Content-Length": str(len(image))}, image)
        if status != 200:
            raise RuntimeError(f"S3 rechazó la foto {photo} (HTTP {status}).")
        return signed["publicUrl"]

    def coach(self, item):
        call, me = self.account(item["handle"], item["name"], "coach")
        coach_id = call("coach-profile/ensureCoachProfile", {"profileId": me, "displayName": item["name"], "city": item["city"]})
        profile = call("coach-profile/getCoachProfile", {"coachId": coach_id})
        if len(profile["gallery"]) < 3:
            avatar = self.upload(call, "avatars", "avatars", me, item["avatar"], 600, 600)
            gallery = [self.upload(call, "coach-gallery", "gallery", coach_id, photo, 900, 1200) for photo in item["gallery"]]
            profile.update(
                publicName=item["name"], avatarUrl=avatar, gallery=gallery, bio=item["bio"], experienceYears=item["years"],
                specialties=item["specialties"], languages=item["languages"], modality=item["modality"], city=item["city"],
                zone=item["zone"], schedule=item["schedule"], startingPrice=item["price"], currencyCode="BOB",
                visible=True, isPaused=False, openMessages=True,
                certifications=[{"name": "Certificación de demostración", "institution": "Institución ficticia", "year": 2023}])
            call("coach-profile/updateCoachProfile", {"profile": profile})
        if not call("plans/getAllCoachPlans", {"coachId": coach_id}):
            for plan in plans(item):
                call("plans/createPlan", {"plan": {**plan, "coachId": coach_id}})
        call("account/markOnboardingCompleted")
        print("coach     ", item["name"])
        return call, me, coach_id

    def student(self, item, coaches):
        call, me = self.account(item["handle"], item["name"], "student")
        current = call("student-profile/getStudentProfile", {"userId": me})
        if not current or not current.get("photoUrl"):
            photo = self.upload(call, "avatars", "avatars", me, item["avatar"], 600, 600)
            call("student-profile/updateStudentProfile", {"profile": {
                "userId": me, "name": item["name"], "goals": item["goals"], "level": item["level"], "modality": item["modality"],
                "radiusKm": 15, "budgetMin": 150, "budgetMax": 900, "currencyCode": "BOB", "age": item["age"], "gender": None,
                "city": item["city"], "photoUrl": photo, "adFree": False, "onboardingCompleted": True}})
        call("account/markOnboardingCompleted")
        for handle in item["likes"]:
            call("favorites/addFavorite", {"studentId": me, "coachId": coaches[handle][2]})
        # Marcar favorito ya puede haber abierto la solicitud: se reutiliza.
        requests = {row["coachId"]: row for row in call("contact-requests/getStudentRequests", {"studentId": me})}
        for handle, outcome, rating, comment in item["talks"]:
            coach_call, coach_profile, coach_id = coaches[handle]
            request = requests.get(coach_id) or call("contact-requests/createRequest", {
                "studentId": me, "coachId": coach_id, "message": "Hola, me interesan tus planes. ¿Tienes cupo?",
                "studentGoal": item["goals"][0]})
            if outcome != "accepted":
                continue
            if request["status"] == "pending":
                coach_call("contact-requests/resolveRequest", {"requestId": request["id"], "coachId": coach_id, "status": "accepted"})
            talk = call("chat/findConversationBetween", {"studentId": me, "coachId": coach_id})
            if not call("chat/getMessages", {"conversationId": talk["id"], "readerId": me}):
                coach_call("chat/sendMessage", {"conversationId": talk["id"], "senderId": coach_profile,
                                                "text": "¡Hola! Sí, tengo cupo. ¿Qué días te quedan mejor?"})
                call("chat/sendMessage", {"conversationId": talk["id"], "senderId": me, "text": "Lunes y miércoles por la tarde."})
            if not any(row["studentId"] == me for row in call("reviews/getCoachReviews", {"coachId": coach_id})):
                call("reviews/createReview", {"studentId": me, "coachId": coach_id, "rating": rating, "comment": comment})
        print("estudiante", item["name"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--profile", default="gymder-deployer", help="Perfil de AWS CLI.")
    args = parser.parse_args()
    password = os.environ.get("DEMO_PASSWORD", "")
    if len(password) < 8:
        raise SystemExit("Define DEMO_PASSWORD con al menos 8 caracteres.")
    seeder = Seeder(args.profile, password)
    coaches = {item["handle"]: seeder.coach(item) for item in COACHES}
    for item in STUDENTS:
        seeder.student(item, coaches)
    print("\nCuentas (misma contraseña):")
    for item in COACHES + STUDENTS:
        print(f"  {item['name']:18} {email(item['handle'])}")


if __name__ == "__main__":
    main()
