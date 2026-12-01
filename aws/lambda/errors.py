"""Errores del contrato, con detalles estables y mensajes aptos para la app."""

class ApiError(Exception):
    def __init__(self, status, code, message, detail):
        super().__init__(detail)
        self.status = status
        self.body = {"error": {"code": code, "message": message, "detail": detail}}


def invalid(detail="invalid_arguments", message="Los argumentos no son válidos."):
    return ApiError(400, "argument_error", message, detail)


def state(detail, message):
    return ApiError(409, "state_error", message, detail)


def unauthenticated():
    return ApiError(401, "unauthenticated", "La sesión es inválida o expiró.", "authentication_required")


def unavailable():
    return ApiError(503, "internal", "La base de datos se está iniciando. Intenta nuevamente.", "database_resuming")


def missing():
    return ApiError(404, "not_found", "La ruta no existe.", "route_not_found")


STATES = {
    "actor_mismatch": "El identificador no coincide con la sesión.",
    "plan_limit_reached": "El coach ya tiene cinco planes activos.",
    "blocked_pair": "Un bloqueo impide esta operación.",
    "coach_unavailable": "El coach no está disponible.",
    "direct_chat_unavailable": "El coach no tiene habilitados los mensajes directos.",
    "accepted_request_required": "Se necesita una solicitud aceptada.",
    "invalid_contact_participants": "Los participantes de la solicitud no son válidos.",
    "undo_limit": "Ya deshiciste un swipe en esta sesión.",
    "coach_not_owned": "No tienes acceso de edición a esa ficha.",
    "plan_not_found": "El plan no está disponible.",
    "review_not_found": "La reseña no está disponible.",
    "profile_not_found": "No se encontró el perfil.",
    "request_not_pending": "La solicitud ya no está pendiente o no existe.",
    "conversation_not_found": "La conversación no está disponible.",
    "notification_not_found": "La notificación no está disponible.",
    "template_not_found": "La respuesta rápida no está disponible.",
    "ad_not_found": "El anuncio no existe.",
    "uq_reviews_student_coach": "Ya escribiste una reseña para este coach.",
    "uq_contact_requests_pending_pair": "Ya tienes una solicitud pendiente con este coach.",
}
ARGUMENTS = {
    "invalid_swipe": "El swipe debe ser favorite o pass.",
    "invalid_session": "El identificador de la sesión es obligatorio.",
    "invalid_review_reply": "La respuesta debe tener entre 1 y 1000 caracteres.",
    "verification_documents_required": "Se requieren ambos documentos de verificación.",
    "invalid_document_path": "La ruta del archivo no es válida.",
    "invalid_dashboard_range": "El período debe ser de 7, 30 o 90 días.",
    "invalid_report_target": "El contenido seleccionado no se puede reportar.",
    "invalid_block_target": "No puedes bloquear tu propio perfil.",
    "invalid_gallery": "La galería admite hasta seis URLs HTTP o HTTPS.",
    "invalid_public_name": "El nombre debe tener entre 1 y 150 caracteres.",
    "gallery_limit_reached": "La galería admite hasta seis fotos.",
    "invalid_inquired_plan": "El plan consultado no pertenece al coach.",
    "invalid_plan_order": "El orden de planes contiene IDs duplicados.",
}


def database_error(payload):
    code, detail = payload["code"], payload.get("message")
    constraint = payload.get("constraint")
    if code == "P0002" and detail == "route_not_found":
        return missing()
    if code == "P0001" and detail == "authentication_required":
        return unauthenticated()
    if code == "P0001" and detail in STATES:
        return state(detail, STATES[detail])
    if code == "23505" and constraint in (
        "uq_reviews_student_coach", "uq_contact_requests_pending_pair", "uq_plans_coach_popular",
    ):
        return state(constraint, STATES.get(constraint, "Ya existe un recurso con ese identificador."))
    if code in ("22023", "23514", "P0001") and detail in ARGUMENTS:
        return invalid(detail, ARGUMENTS[detail])
    if code in ("22P02", "22003", "22001", "22023", "23502", "23514"):
        return invalid(constraint or "invalid_arguments")
    if code in ("23503", "42501"):
        return state("resource_unavailable", "El recurso no existe o no está disponible.")
    if code in ("40001", "40P01"):
        return ApiError(503, "internal", "Hubo una operación simultánea. Intenta nuevamente.", "concurrent_update")
    return ApiError(500, "internal", "No se pudo completar la operación.", "database_error")
