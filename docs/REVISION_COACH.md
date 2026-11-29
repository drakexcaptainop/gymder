# Revisión del coach y Mensajes

Base auditada: `app/final` en `7f0b4e1`. Alcance: las pantallas del coach y de Mensajes, su integración con sesión y navegación, y los casos de uso, puertos y adaptadores que las respaldan. Referencias: [PROMPT.md §6.2, §7.6, §8 y §11](../design/PROMPT.md), [prototipo](../design/prototipo/index.html) y [DATA.md](../DATA.md).

Resultado: **2 críticos, 17 importantes y 6 menores**. Los hallazgos indican si la evidencia viene de una prueba temporal o de la lectura del código. El entorno auditado usa mocks.

## Crítico

### C1. Las cuentas coach comparten la ficha, el buzón y las plantillas de Carlos

- **Qué pasa.** El registro genera un ID propio, pero el router usa las páginas sin pasar la identidad de la sesión. Onboarding, Panel, Interesados, Mi perfil y Mensajes recurren a los IDs del seed. Finalizar el onboarding de un coach nuevo sobrescribe la ficha de Carlos y compone su sesión con los interesados, planes y conversaciones de Carlos. Los mismos valores deciden la identidad de envío y de moderación. Evidencia estática. [MockAuthRepository:104](../lib/infrastructure/auth/mock_auth_repository.dart#L104) · [AppDependencies:207](../lib/core/dependencies.dart#L207) · [router:63](../lib/app/app_router.dart#L63) · [router:135](../lib/app/app_router.dart#L135) · [onboarding:58](../lib/features/coach/pages/coach_onboarding_page.dart#L58) · [Mensajes:47](../lib/features/messages/pages/messages_tab.dart#L47)
- **Reproducción propuesta.** En datos de prueba con dos altas de coach, comprobar que ambas sesiones cargan el mismo ID profesional y que el alta usa una ficha existente en vez de crear la suya.
- **Arreglo.** Resolver `profileId` y la ficha profesional desde la sesión. Provisionar una ficha de coach por perfil al registrarse. Vincular controladores y cachés a esa identidad, reservando los IDs del seed para sus cuentas demo y fixtures.
- **Estado:** corregido (commit `cd8ce60`). Queda pendiente el cableado en `lib/app/app_router.dart` al integrar.

### C2. La lectura del historial carece de autorización por participante

- **Qué pasa.** El router admite la ruta de chat para cualquier sesión autenticada. `ChatController.init` toma la existencia de la conversación como permiso de envío y se suscribe aunque el resumen de la sesión no incluya la conversación. El mock entrega el historial por ID, sin recibir al lector. Su validación de participante solo protege el envío y el marcado como leído. Evidencia estática. [router:118](../lib/app/app_router.dart#L118) · [router:215](../lib/app/app_router.dart#L215) · [ChatController:141](../lib/features/messages/controllers/chat_controller.dart#L141) · [ChatController:185](../lib/features/messages/controllers/chat_controller.dart#L185) · [ChatRepository:20](../lib/domain/repositories/chat_repository.dart#L20) · [mock:119](../lib/infrastructure/repositories/mock_chat_repository.dart#L119) · [mock:185](../lib/infrastructure/repositories/mock_chat_repository.dart#L185)
- **Reproducción propuesta.** En una prueba de autorización con datos sintéticos, afirmar que la lectura inicial y el stream deniegan el acceso a una sesión que no figura entre los participantes.
- **Arreglo.** Autorizar la apertura, el historial y las suscripciones a partir de la sesión y de los participantes, incluso en el mock. Hacer fallar el acceso antes de mostrar datos o habilitar controles. Aplicar la misma regla a selección de filas y suscripción en el futuro adaptador.
- **Estado:** corregido (commit `758106d`). Queda replicar la regla en RLS/adaptador de Supabase y propagar `profileId` desde `lib/app/app_router.dart`.

## Importante

### I1. Bloquear impide responder solo a quien ejecutó la acción

- **Qué pasa.** El chat consulta la lista de bloqueados del usuario actual y deshabilita su compositor. La contraparte conserva el acceso al envío y el repositorio solo valida participación. El diálogo promete que ninguno podrá escribir al otro. Al intentar bloquear desde un chat sin contraparte resuelta, el controlador también retorna sin cambios y la UI anuncia éxito. Evidencia estática. [ChatController:170](../lib/features/messages/controllers/chat_controller.dart#L170) · [ChatController:368](../lib/features/messages/controllers/chat_controller.dart#L368) · [diálogo:150](../lib/features/messages/pages/chat_page.dart#L150) · [mock de chat:142](../lib/infrastructure/repositories/mock_chat_repository.dart#L142) · [mock de moderación:66](../lib/infrastructure/services/mock_moderation_service.dart#L66)
- **Reproducción.** En el chat de prueba de Jorge y Carlos, bloquear como Carlos y comprobar el estado del compositor y del envío en la sesión de Jorge. Para el segundo caso, invocar la acción con la contraparte aún sin resolver.
- **Arreglo.** Usar una consulta de bloqueo bilateral, validarla al enviar y refrescar el permiso del chat y los listados al cambiar el bloqueo. Deshabilitar la acción mientras se resuelve la contraparte, comunicar fallos y confirmar solo una escritura exitosa.
- **Estado:** corregido (commit `08fb46b`).

### I2. Eliminar cuenta cierra la sesión, pero conserva el perfil público y sus planes

- **Qué pasa.** El diálogo promete borrar la cuenta, la ficha y los planes. El mock de autenticación solo elimina de su mapa la cuenta de correo, agrega el correo a una lista de borrados en memoria y cierra sesión. Los repositorios del catálogo, chat, planes y archivos conservan sus datos. Analítica se registra antes del borrado y un fallo de esa dependencia impediría la acción. Evidencia estática. [confirmación:530](../lib/features/coach/pages/coach_profile_tab.dart#L530) · [controlador:574](../lib/features/coach/controllers/coach_profile_controller.dart#L574) · [mock de autenticación:207](../lib/infrastructure/auth/mock_auth_repository.dart#L207) · [composición:223](../lib/core/dependencies.dart#L223)
- **Reproducción.** En datos desechables, confirmar la eliminación de una cuenta demo con ficha visible. Desde Estudiante, comprobar si su catálogo y planes siguen disponibles. Revisar por separado el manejo de una caída de analítica con un doble.
- **Arreglo.** Ejecutar un caso de uso idempotente que borre la identidad y coordine la eliminación de ficha, planes, datos y archivos vinculados según la política del producto. Limpiar el estado local tras éxito y desacoplar telemetría de la operación.
- **Estado:** corregido (commit `994230b`).

### I3. «Mensajes abiertos» sigue exigiendo aceptar una solicitud

- **Qué pasa.** El toggle promete que un estudiante puede escribir sin match. Al no haber conversación, la acción de estudiante crea o recupera una solicitud pendiente y el router abre una pantalla de espera. El puerto de chat carece de una operación para abrir una conversación directa. En una prueba temporal, activar la opción para Carlos y abrir el contacto desde Laura produjo un `pendingRequestId` y ninguna conversación. [ajustes:1405](../lib/features/coach/pages/coach_profile_tab.dart#L1405) · [acción:46](../lib/features/student/student_actions.dart#L46) · [router:118](../lib/app/app_router.dart#L118) · [puerto de chat:4](../lib/domain/repositories/chat_repository.dart#L4)
- **Reproducción.** Activar «Mensajes abiertos» como coach. Como estudiante sin match con ese coach, pulsar «Contactar» y tratar de enviar el primer mensaje.
- **Arreglo.** Incorporar «abrir o reutilizar conversación directa» por pareja con autorización y bloqueo bilateral. Registrar su origen para distinguirla de un match aceptado. Mantener el título del plan y el borrador si la entrada fue una consulta. Acordar explícitamente cómo encaja ese origen con la elegibilidad para reseñar en `DATA.md`.
- **Estado:** corregido (commit `1807f42`). Puerto `openDirectConversation`, origen `ConversationOrigin`, soporte en `ChatController`, regla de reseñas y `DATA.md` actualizados; falta invocar `openDirectConversation` desde `lib/features/student/student_actions.dart` y `lib/app/app_router.dart` (fuera del alcance de coach).

### I4. «Terminar después» descarta el borrador que debe poder continuarse

- **Qué pasa.** `finish(false)` guarda una ficha oculta, elimina el borrador y marca como completado el onboarding. El router ya envía al coach al Panel. La ficha solo conserva la tarifa mínima, aunque el formulario pide y guarda temporalmente ambos extremos. La prueba temporal confirmó que el máximo desaparece al terminar después. La secuencia elimina el borrador antes de confirmar el cambio de sesión. Los autosaves usan una clave global, se lanzan sin esperar y silencian errores aunque la cabecera afirme «Borrador guardado». [controlador:219](../lib/features/coach/controllers/coach_onboarding_controller.dart#L219) · [controlador:273](../lib/features/coach/controllers/coach_onboarding_controller.dart#L273) · [controlador:309](../lib/features/coach/controllers/coach_onboarding_controller.dart#L309) · [controlador:591](../lib/features/coach/controllers/coach_onboarding_controller.dart#L591) · [cabecera:166](../lib/features/coach/pages/coach_onboarding_page.dart#L166)
- **Reproducción.** Introducir 50–150 en el paso 4, pasar al paso 5 y tocar «Terminar después». Volver a abrir la app y buscar cómo retomar el paso y el límite superior. Añadir un fallo de preferencias o de sesión con un doble para cubrir los caminos parciales.
- **Arreglo.** Persistir un borrador por `profileId` con escrituras serializadas y un estado de guardado real. Ofrecer reanudación desde el Panel con todos los campos. Limpiar el borrador después de confirmar el guardado final y la sesión. Hacer que «Terminar después» espere también a que acabe cualquier subida activa.
- **Estado:** corregido (commit `00b35ce`).

### I5. Al quitar una certificación la siguiente muestra el texto anterior

- **Qué pasa.** Las tarjetas de certificación se montan por posición y los campos usan `initialValue`. Flutter reutiliza el estado del primer campo tras borrar esa tarjeta. Una prueba temporal mostró la certificación A en pantalla cuando el borrador ya contenía únicamente B. [tarjetas:383](../lib/features/coach/pages/coach_onboarding_page.dart#L383) · [campos:674](../lib/features/coach/pages/coach_onboarding_page.dart#L674) · [borrado:365](../lib/features/coach/controllers/coach_onboarding_controller.dart#L365)
- **Reproducción.** Crear dos certificaciones distintas en el paso 3 y quitar la primera. Comparar el nombre mostrado con el guardado y editar el campo que quedó.
- **Arreglo.** Dar a cada certificación un identificador estable que se serialice con el borrador y utilizarlo como clave de su tarjeta.
- **Estado:** corregido (commit `eb41213`).

### I6. El Panel y los filtros permiten que una respuesta tardía sustituya la vigente

- **Qué pasa.** Una prueba con futuros controlados dejó seleccionado 90 días con métricas de 30 días. `setRange` y `load` escriben las mismas métricas sin comprobar si la consulta sigue vigente. Cuando falla el cambio de rango, el Panel solo presenta error si aún no había métricas, de modo que conserva el rango nuevo con las cifras previas y sin acción de reintento. Interesados tiene la misma falta de protección al cambiar filtros y usa el filtro de «algún plan» después del `await`. [Panel controlador:69](../lib/features/coach/controllers/coach_dashboard_controller.dart#L69) · [Panel controlador:91](../lib/features/coach/controllers/coach_dashboard_controller.dart#L91) · [Panel UI:153](../lib/features/coach/pages/coach_dashboard_tab.dart#L153) · [Interesados controlador:65](../lib/features/coach/controllers/coach_interested_controller.dart#L65) · [filtros:278](../lib/features/coach/pages/coach_interested_tab.dart#L278)
- **Reproducción.** Con un doble, arrancar dos consultas y resolver primero la más reciente. Para el error visible, cargar 7 días y hacer fallar la consulta de 30. En Interesados, alternar dos filtros con latencias invertidas.
- **Arreglo.** Capturar rango y filtros al lanzar la consulta y aplicar resultados, errores y banderas únicamente a la generación más reciente. Mostrar el error de la sección con «Reintentar» o restaurar la selección anterior junto con sus cifras.
- **Estado:** corregido (commit `52834f5`).

### I7. El chat se queda cargando si el stream cierra y permite escribir durante carga o error

- **Qué pasa.** `init` espera un `Completer` que solo resuelven `onData` y `onError`. Un stream que cierre antes de emitir deja el esqueleto indefinidamente. Si se sale antes de que terminen los awaits de inicialización, `dispose` cancela solo la suscripción que exista entonces y puede crearse otra después. Un evento válido tras un error tampoco limpia `_errorMessage`. El compositor comienza habilitado y sigue igual si falla la consulta inicial. La prueba temporal confirmó el cierre sin primera emisión y el compositor habilitado ante error. [ChatController:87](../lib/features/messages/controllers/chat_controller.dart#L87) · [ChatController:175](../lib/features/messages/controllers/chat_controller.dart#L175) · [ChatController:380](../lib/features/messages/controllers/chat_controller.dart#L380) · [ChatPage:311](../lib/features/messages/pages/chat_page.dart#L311)
- **Reproducción.** Inyectar un stream que termine sin emitir o hacer fallar `getConversation`. Para el ciclo de vida, salir de la vista mientras la consulta está pendiente y dejar que llegue la respuesta.
- **Arreglo.** Invalidar la inicialización en reintentos y al destruir el controlador. Manejar `onDone` y un plazo de conexión con estado recuperable, y limpiar el error al recibir datos válidos. Habilitar los controles solo tras resolver autorización y carga. Aislar también el fallo de carga de plantillas del historial.
- **Estado:** corregido (commit `0cbf877`).

### I8. El selector de verificación puede llamar a `setState` después de cerrar la hoja

- **Qué pasa.** Tras esperar el selector de identidad o certificación, ambos callbacks llaman a `setSheetState` si se obtuvo un archivo. Solo el envío de la hoja comprueba que su contexto siga montado. La prueba temporal de identidad produjo `setState() called after dispose()` en la línea 398. [hoja de verificación:389](../lib/features/coach/pages/coach_profile_tab.dart#L389) · [envío:443](../lib/features/coach/pages/coach_profile_tab.dart#L443)
- **Reproducción.** Inyectar un picker pendiente en un coach con verificación sin enviar. Abrir la hoja, tocar «Subir documento de identidad», cerrar la hoja y resolver el picker con un archivo.
- **Arreglo.** Tras cada picker, exigir `sheetCtx.mounted` antes de cualquier cambio. Aplicar el mismo patrón a la certificación y serializar la selección si se deshabilitan ambas acciones durante el picker.
- **Estado:** corregido (commit `8414850`).

### I9. Una pestaña conserva estados caducados y puede revertir cambios de la otra

- **Qué pasa.** El shell preserva ramas independientes. Panel y Mi perfil cargan una ficha por separado al montarse. Mi perfil escribe una copia completa de la ficha que cargó, incluso cuando se edita un único campo. Un cambio de visibilidad en Panel puede perderse al guardar la bio mediante la copia anterior. La bandeja de Mensajes carga al montarse o al volver de un chat que ella abrió y no recibe invalidación al crear un match desde Interesados. Con la bandeja vacía tampoco existe el gesto de recarga. Evidencia estática. [router:135](../lib/app/app_router.dart#L135) · [Panel:43](../lib/features/coach/pages/coach_dashboard_tab.dart#L43) · [Mi perfil:65](../lib/features/coach/pages/coach_profile_tab.dart#L65) · [guardado:151](../lib/features/coach/controllers/coach_profile_controller.dart#L151) · [Mensajes:46](../lib/features/messages/pages/messages_tab.dart#L46) · [Mensajes:127](../lib/features/messages/pages/messages_tab.dart#L127)
- **Reproducción.** Abrir Mi perfil, ocultar desde Panel y volver a editar la bio. Revisar la visibilidad persistida. Abrir primero Mensajes, aceptar un interesado y volver a la bandeja para comprobar si aparece el nuevo chat.
- **Arreglo.** Usar una proyección observable por cuenta o invalidar consultas tras mutaciones y al reactivar la pestaña. Persistir cambios de perfil por campos, con control de versión si existe concurrencia remota. Mantener la recarga accesible también en vacío.
- **Estado:** corregido (commit `3491403`).

### I10. Un match confirmado puede presentarse como un fallo al aceptar

- **Qué pasa.** Ambos controladores esperan primero la resolución, luego analítica y luego otra consulta por pareja. Si falla un efecto posterior, la solicitud ya está aceptada y reintentar la transición termina en «La solicitud ya fue resuelta». En Interesados queda la fila antigua y se muestra «No pudimos aceptar»; desde Panel la hoja se cierra y la excepción no tiene feedback. La pantalla de estado del perfil tiene un patrón parecido: cierra tras «Mostrar» aunque el callback descarte el error devuelto por el controlador. Evidencia estática. [Interesados:115](../lib/features/coach/controllers/coach_interested_controller.dart#L115) · [Panel:128](../lib/features/coach/controllers/coach_dashboard_controller.dart#L128) · [hoja:51](../lib/features/coach/widgets/interested_student_sheet.dart#L51) · [mock de solicitudes:117](../lib/infrastructure/repositories/mock_contact_request_repository.dart#L117) · [estado:191](../lib/features/coach/pages/coach_profile_review_page.dart#L191)
- **Reproducción.** Hacer que la escritura de aceptación funcione y que analítica o la búsqueda de conversación fallen. Volver a intentar. Para visibilidad, simular un fallo al mostrar un perfil oculto elegible.
- **Arreglo.** Entregar el identificador de conversación como parte del resultado de aceptar y reconciliar el estado si llega una respuesta incierta. Actualizar filas tras éxito del cambio, ejecutar analítica aparte y dar estado pendiente, error y reintento a las hojas. Propagar un resultado explícito al confirmar la visibilidad.
- **Estado:** corregido (commit `10511eb`).

### I11. La galería cambia la foto de identidad al reordenarse

- **Qué pasa.** El mock sincroniza la portada asignando además la primera foto a `avatarUrl`. El dominio ya calcula la portada a partir de `gallery.first`. Una prueba temporal con el seed confirmó que ambas propiedades cambiaron al reordenar. [repositorio:110](../lib/infrastructure/repositories/mock_coach_profile_repository.dart#L110) · [modelo:71](../lib/domain/models/coach_profile.dart#L71)
- **Reproducción.** Cargar una foto de identidad y mover otra foto de la galería a portada. Volver a «Datos públicos» y comparar la foto de identidad con la guardada.
- **Arreglo.** Actualizar solo el orden de las fotos. Mantener el avatar como dato independiente y reutilizar `coverPhotoUrl` en la tarjeta.
- **Estado:** corregido (commit `ed39a6c`).

### I12. El escalado de texto desborda el Panel y Mi perfil a 320 px

- **Qué pasa.** La cuadrícula de métricas fija su relación ancho/alto. A 320 px y 1,5× desbordó 22 px en vertical. La cabecera de Mi perfil reserva su fila para el título y un botón no flexible y desbordó 6,4 px en horizontal. Las pruebas con Inter empaquetada y 390 px completaron esas mismas vistas sin excepción de layout. [cuadrícula:336](../lib/features/coach/pages/coach_dashboard_tab.dart#L336) · [tarjeta de métrica:509](../lib/features/coach/pages/coach_dashboard_tab.dart#L509) · [cabecera de Mi perfil:591](../lib/features/coach/pages/coach_profile_tab.dart#L591)
- **Reproducción.** Abrir ambas pantallas con `TextScaler.linear(1.5)` en una superficie de 320×780 y 390×780. Desplazar el Panel hasta sus métricas.
- **Arreglo.** Dar altura según el contenido y pasar a una columna cuando el ancho efectivo sea pequeño. Usar `Wrap` o colocar el CTA debajo del título cuando no quepan juntos. Comprobar etiquetas, cifras y controles completos a esos tamaños.
- **Estado:** corregido (commit `b6e4beb`).

### I13. Los archivos subidos en el mock se reemplazan por marcadores en chat y perfil

- **Qué pasa.** El storage devuelve `local://media/…` y conserva metadatos, pero no los bytes. La galería y el chat solo renderizan URLs HTTP(S). El test existente de imagen valida el texto «Imagen adjunta», por lo que una prueba verde acredita el registro del adjunto, sin acreditar que alguien pueda ver la foto. El picker también devuelve el mismo resultado para cancelar y para errores de plataforma. [storage:23](../lib/infrastructure/services/mock_media_storage.dart#L23) · [foto:23](../lib/features/coach/widgets/coach_photo_box.dart#L23) · [chat:760](../lib/features/messages/pages/chat_page.dart#L760) · [picker:25](../lib/features/messages/utils/media_picker_helper.dart#L25) · [test:185](../test/features/messages/messages_widgets_test.dart#L185)
- **Reproducción.** Seleccionar una foto en un chat y otra para la galería. Volver a abrir las vistas y comprobar que se ve un marcador. Simular que el picker falla para comprobar que la UI actúa como si se hubiese cancelado.
- **Arreglo.** Mantener los bytes accesibles mediante un puerto de resolución multimedia del mock y un componente común que pueda dibujarlos. Para almacenamiento remoto, resolver URLs privadas mediante el adaptador. Diferenciar selección, cancelación y fallo y presentar un reintento.
- **Estado:** corregido (commit `b3190b7`).

### I14. El reporte de chat identifica un perfil como si fuera un mensaje

- **Qué pasa.** `reportConversation` envía `targetType: message` con el ID del otro perfil o el de la conversación. La UI no permite elegir qué burbuja se reporta y el mock acepta el identificador sin verificar que corresponda al tipo. Además, el mismo perfil del estudiante ofrece moderación desde Interesados, pero la hoja abierta desde Panel no recibe esos callbacks. Evidencia estática. [ChatController:354](../lib/features/messages/controllers/chat_controller.dart#L354) · [burbuja:367](../lib/features/messages/pages/chat_page.dart#L367) · [mock de moderación:13](../lib/infrastructure/services/mock_moderation_service.dart#L13) · [Panel:108](../lib/features/coach/pages/coach_dashboard_tab.dart#L108) · [Interesados:110](../lib/features/coach/pages/coach_interested_tab.dart#L110)
- **Reproducción.** En un chat de prueba, enviar un reporte y verificar qué entidad identifica el registro. Abrir un perfil de estudiante desde Panel e Interesados y comparar sus opciones.
- **Arreglo.** Enviar `ChatMessage.id` para un reporte de mensaje. Si se ofrece reporte global de chat, modelar y verificar explícitamente ese tipo de entidad. Reutilizar las acciones de moderación en ambas entradas del perfil y mostrar error si falla el bloqueo.
- **Estado:** corregido (commit `e80c871`).

### I15. Las migraciones no soportan las reglas actuales del catálogo ni los datos del chat

- **Qué pasa.** SQL impone un plan por `(coach_id,tier)` con tres tiers. El editor fija `plus` al crear y el mock permite hasta cinco activos; un plan nuevo puede colisionar con el Plus existente. SQL tampoco almacena la marca «Más popular», los campos extendidos, el adjunto de chat, el plan de origen ni la respuesta del coach. El cuerpo de mensaje SQL exige texto, mientras el dominio acepta solo imagen. El esquema carece también de los campos para la visibilidad por completitud y las tablas de plantillas y moderación descritas en `DATA.md`. Evidencia estática de las dos migraciones locales. [planes SQL:55](../migrations/0001_init_schema.sql#L55) · [chat y reseñas SQL:108](../migrations/0001_init_schema.sql#L108) · [trigger de match:119](../migrations/0002_triggers.sql#L119) · [formulario:99](../lib/features/coach/pages/coach_plan_form_page.dart#L99)
- **Reproducción.** Comparar el resultado esperado del mock al crear planes del mismo tier, enviar una imagen sin texto, guardar una plantilla y responder una reseña con las columnas y restricciones existentes en SQL.
- **Arreglo.** Escribir migraciones de evolución para los contratos actuales. Cambiar la unicidad de tier por reglas transaccionales de máximo cinco activos y un índice parcial para el único popular. Añadir metadatos y relaciones faltantes y pruebas de paridad sobre el adaptador real.
- **Estado:** pendiente de Supabase (las migraciones evolutivas SQL y pruebas de paridad de esquema dependen del proyecto y adaptadores reales de Supabase).

### I16. Un fallo al recargar tras guardar puede duplicar planes o plantillas

- **Qué pasa.** La creación de un plan o plantilla se confirma en el repositorio y luego el controlador espera otra lectura para actualizar la lista. Si esa lectura falla, el formulario informa que el guardado falló; repetir crea otra fila. El envío de imágenes también sube antes de guardar el mensaje y pierde el pie de foto en `retryLastSend` si se suministró al controlador. Evidencia estática con fallos parciales de adaptador. [planes:346](../lib/features/coach/controllers/coach_profile_controller.dart#L346) · [plantillas:312](../lib/features/messages/controllers/chat_controller.dart#L312) · [reintento:265](../lib/features/messages/controllers/chat_controller.dart#L265) · [subida:94](../lib/application/chat/chat_use_cases.dart#L94)
- **Reproducción.** Con dobles, hacer exitosa la creación y fallar la lectura posterior. Reintentar el formulario y contar las filas. Para adjuntos, enviar con pie desde el controlador, fallar la escritura del mensaje y reintentar.
- **Arreglo.** Aplicar localmente el resultado de la mutación y tratar el refresco como un fallo independiente. Usar operaciones idempotentes para reintentos ambiguos. En adjuntos, conservar archivo, referencia subida y pie, y limpiar subidas abandonadas.
- **Estado:** corregido (commit `e020a54`).

### I17. La composición está acoplada a repositorios mock concretos

- **Qué pasa.** Los overrides de pruebas cambian el puerto que ve la UI, pero Contactos y Reseñas siguen usando la instancia local de Chat. El perfil sincroniza un `MockCoachRepository` concreto, Chat compone nombres y avatares desde mapas estáticos, e Interesados obtiene la distancia de una tabla indexada solo por estudiante. La raíz permite inyectar Auth, mientras `AppDependencies` se resuelve como singleton mock. Esto impide sustituir un puerto de forma aislada conservando los efectos entre módulos. Evidencia estática. [raíz:24](../lib/app/its_gymtastic_app.dart#L24) · [composición:212](../lib/core/dependencies.dart#L212) · [distancia:310](../lib/core/dependencies.dart#L310) · [chat mock:80](../lib/infrastructure/repositories/mock_chat_repository.dart#L80) · [sincronización de perfil:42](../lib/infrastructure/repositories/mock_coach_profile_repository.dart#L42)
- **Reproducción.** Inyectar un repositorio de chat alternativo, aceptar una solicitud y comparar dónde se creó la conversación con el puerto usado para consultarla. Cambiar el nombre público del coach y revisar si cambia en el resumen de chat.
- **Arreglo.** Inyectar un conjunto coherente de puertos en la raíz y encapsular los efectos de las escrituras dentro del adaptador o sus transacciones. Derivar los resúmenes desde perfiles actuales y la distancia de una proyección por pareja. En remoto, obtener interesados enriquecidos con una lectura agrupada para evitar las consultas secuenciales por estudiante.
- **Estado:** pendiente de Supabase (seam `AppDependencies.withPorts`, propagación de overrides y derivación viva de nombres/avatares en `MockChatRepository` listos en commit `5c4f50a`; la sustitución completa del conjunto mock por adaptadores transaccionales y su inyección en `lib/app/its_gymtastic_app.dart` quedan para Supabase).

## Menor

### M1. Controles de galería y orden tienen objetivos táctiles pequeños

- **Qué pasa.** Quitar una foto en onboarding ocupa 32×32. El agarre de galería usa un icono de 18 con padding 8, y «Mover a portada» solo cubre el movimiento a primera posición. Faltan acciones equivalentes para elegir un orden intermedio con teclado o lector. Evidencia estática. [onboarding:548](../lib/features/coach/pages/coach_onboarding_page.dart#L548) · [orden de galería:832](../lib/features/coach/pages/coach_profile_tab.dart#L832)
- **Reproducción.** Medir el área del botón de quitar y recorrer una galería de cuatro fotos con teclado para intercambiar dos posiciones intermedias.
- **Arreglo.** Usar `AppSpacing.minTouch` y botones con foco visible para subir y bajar cada elemento válido. Añadir etiquetas en español con la posición y conservar el orden por arrastre.
- **Estado:** corregido (commit `d65c59f`).

### M2. Los indicadores de lectura y el envío omiten partes del kit accesible

- **Qué pasa.** Las marcas de enviado y leído son iconos sin etiqueta de estado. El compositor usa un spinner propio en vez de `BusyIndicator`, que sí lee «reducir movimiento». La navegación imperativa de estas pantallas tampoco pasa por el constructor de rutas con la opción explícita de no animar. Evidencia estática para los widgets. La duración de la transición según plataforma queda pendiente de comprobar. [marcas:722](../lib/features/messages/pages/chat_page.dart#L722) · [spinner:648](../lib/features/messages/pages/chat_page.dart#L648) · [kit:14](../lib/ui/busy_indicator.dart#L14) · [apertura de chat:69](../lib/features/messages/pages/messages_tab.dart#L69) · [router:244](../lib/app/app_router.dart#L244)
- **Reproducción.** Inspeccionar semántica de una burbuja propia leída y activar «reducir movimiento» durante un envío lento.
- **Arreglo.** Añadir un estado semántico «Enviado» o «Leído», usar el spinner del kit y aplicar la misma política de transición a las rutas abiertas desde coach y Mensajes.
- **Estado:** corregido (commit `7c3f55e`).

### M3. Colores y radios locales duplican el tema

- **Qué pasa.** El fondo `#33496A` se repite en foto y adjunto, el onboarding introduce `#F5F7FA`, y los controles segmentados y etiquetas de consulta usan radios literales de 9 o 10. El contador de bio vuelve a montar su propia cifra aunque el campo ya recibe `maxLength`. Evidencia estática. [foto:30](../lib/features/coach/widgets/coach_photo_box.dart#L30) · [burbuja:767](../lib/features/messages/pages/chat_page.dart#L767) · [onboarding:368](../lib/features/coach/pages/coach_onboarding_page.dart#L368) · [onboarding:577](../lib/features/coach/pages/coach_onboarding_page.dart#L577) · [selector:85](../lib/features/coach/widgets/segmented_selector.dart#L85) · [Interesados:437](../lib/features/coach/pages/coach_interested_tab.dart#L437)
- **Reproducción.** Abrir galería vacía, chat con imagen y filtros. Comparar sus superficies, radios y contador con el tema y el prototipo.
- **Arreglo.** Reusar tokens de fondo y `AppRadii`, compartir el marcador multimedia y utilizar un solo contador accesible de bio.
- **Estado:** corregido (commit `52dd627`).

### M4. «Interés reciente» toma las tres primeras filas por prioridad

- **Qué pasa.** Panel aplica `take(3)` al mismo resultado que ordena primero por super interés y compatibilidad. Un super interés antiguo puede desplazar a un estudiante que llegó hoy. Evidencia estática. [Panel:79](../lib/features/coach/controllers/coach_dashboard_controller.dart#L79) · [orden de Interesados:130](../lib/application/coach_dashboard/coach_dashboard_use_cases.dart#L130)
- **Reproducción.** Con cuatro solicitudes pendientes, añadir una reciente con menor compatibilidad que las demás y comparar el Panel con sus fechas.
- **Arreglo.** Ordenar el subconjunto del Panel por `createdAt` descendente antes del límite. Mantener la prioridad en la pestaña Interesados.
- **Estado:** corregido (commit `7976815`).

### M5. El formulario sigue habilitando una activación imposible y permite guardar sin ítems

- **Qué pasa.** Ante el tope de cinco, un plan nuevo se inicia inactivo, pero el toggle se puede activar y el error aparece al guardar. El texto «3–6 ítems» no se aplica al validar: el formulario guarda si hay título y precio válido aunque todas las líneas de «Qué incluye» estén vacías. Evidencia estática. [formulario:75](../lib/features/coach/pages/coach_plan_form_page.dart#L75) · [guardado:150](../lib/features/coach/pages/coach_plan_form_page.dart#L150) · [ítems:306](../lib/features/coach/pages/coach_plan_form_page.dart#L306) · [toggle:381](../lib/features/coach/pages/coach_plan_form_page.dart#L381)
- **Reproducción.** Con cinco activos, abrir un plan nuevo y activar su toggle. En otro caso, guardar un plan dejando vacía la lista «Qué incluye».
- **Arreglo.** Deshabilitar la activación de un plan inactivo si el cupo está completo, con texto de motivo. Validar los ítems no vacíos y decidir cómo conservar planes antiguos que ya incumplen el mínimo.
- **Estado:** corregido (commit `415806d`).

### M6. «Ver como estudiante» no refleja cambios en edición y mantiene una vista separada

- **Qué pasa.** La vista previa toma `controller.profile`, mientras bio, nombre y otros valores en edición viven en campos locales hasta pulsar «Guardar». Mantiene además sus propios widgets de tarjeta, perfil y plan, con una galería que solo usa fotos. Evidencia estática. [editor:135](../lib/features/coach/pages/coach_profile_tab.dart#L135) · [apertura de vista previa:179](../lib/features/coach/pages/coach_profile_tab.dart#L179) · [tarjeta previa:88](../lib/features/coach/pages/coach_student_preview_page.dart#L88) · [perfil estudiante:603](../lib/features/student/coach/student_coach_detail.dart#L603)
- **Reproducción.** Editar la bio sin guardarla, abrir «Ver como estudiante» y comparar el texto. Contrastar también un perfil con video en ambas vistas.
- **Arreglo.** Construir la proyección de vista previa con los valores del formulario y renderizarla con los mismos componentes de estudiante en modo de solo lectura.
- **Estado:** corregido (commit `6eae9ca`). La proyección refleja los campos en edición en vivo y añade soporte de video corto a `CoachStudentPreviewPage`; compartir los widgets privados de `lib/features/student/coach/student_coach_detail.dart` queda pendiente de extraer un componente público fuera del alcance de coach.

## Cobertura de estados y huecos

| Pantalla | Estados presentes | Huecos concretos |
| --- | --- | --- |
| Onboarding | Formulario inicial, esqueleto, error de carga con reintento, errores de validación, CTA ocupado | «Borrador guardado» sin confirmación de escritura; «Terminar después» habilitado durante subida; fallo de picker indistinguible de cancelación (I4, I13). El borrador nuevo se representa con el formulario vacío. |
| Panel y estado del perfil | Panel normal, esqueleto inicial, vacío de interesados, error inicial con reintento, selector ocupado | Ficha nula sin estado propio, error de métricas oculto con datos previos, hoja de estado sin feedback de operación ni reintento (I6, I10). |
| Interesados y hoja del estudiante | Lista, esqueleto, vacíos con y sin filtros, reintento inicial, acciones de fila deshabilitadas al resolver | Filtros activos durante consultas concurrentes; fallos de bloqueo sin feedback; acciones del Panel sin estado visible tras cerrar la hoja (I1, I6, I10, I14). |
| Mi perfil | Carga, error inicial con reintento, planes/reseñas/galería vacíos, controles deshabilitados en guardados | Reordenar sigue disponible durante una escritura de perfil/planes. Activación imposible aún editable en el formulario. Verificación carece de estado de selección de archivo y error del picker (I8, I13, M5). |
| Formulario y vistas previas | Validación y error de guardar con el CTA conservado, guardado ocupado, vista local de datos | La vista previa usa el último guardado (M6). Las vistas locales reciben una proyección ya cargada y los estados de red corresponden a su pantalla de origen. |
| Bandeja de Mensajes | Lista, no leídos, esqueleto, vacío, error con reintento | El vacío no se puede refrescar y una pestaña conservada queda desactualizada tras acciones externas. La lista previa sigue operable en recarga (I9). |
| Chat y plantillas | Historial, esqueleto, vacío, error inicial con reintento, error de envío, bloqueo local, gestión y vacío de plantillas | Faltan fin de stream recuperable, deshabilitado en carga y error y fallo independiente de plantillas. El bloqueo de la contraparte y el fallo del picker requieren estados explícitos (I1, I7, I13, I16). |

## Qué sí funciona y límites de la comprobación

- `flutter analyze` terminó con `No issues found!`. `flutter test --reporter expanded` terminó con `+265: All tests passed!`. Los tests originales cubren los rangos del Panel, orden de super interés y filtros, aceptar y rechazar, orden de galería, verificación, plantillas y reseñas. [pruebas de coach](../test/features/coach/coach_controllers_test.dart) · [pruebas de Mensajes](../test/features/messages/messages_controllers_test.dart)
- En el camino normal del mock, aceptar crea o reutiliza la conversación y notifica al estudiante. Rechazar oculta la solicitud y notifica sin abrir chat, según `DATA.md`. El mock rechaza el sexto plan activo y desmarca al popular anterior. La sincronización del perfil exige visibilidad, ausencia de pausa y pasos 1–3 más tres fotos para entrar en el feed. [solicitudes](../lib/infrastructure/repositories/mock_contact_request_repository.dart#L127) · [planes](../lib/infrastructure/repositories/mock_plan_repository.dart#L30) · [perfil](../lib/domain/models/coach_profile.dart#L141)
- Hay estados de carga y reintento iniciales en Panel, Interesados, Mi perfil y Mensajes. La suite cubre el aviso inicial de no compartir datos bancarios, el envío de texto con actualización del historial en tiempo real, la marca de leído y la etiqueta del plan consultado. También cubre la presencia del diálogo de confirmación para eliminar cuenta. [pruebas de widgets del coach](../test/features/coach/coach_widgets_test.dart) · [pruebas de widgets de Mensajes](../test/features/messages/messages_widgets_test.dart)
- Los seis colores base coinciden con el diseño. Los CTA lima revisados usan texto o icono navy. La interfaz usa Lucide, componentes del kit y copy principalmente en español. La bandeja etiqueta semánticamente conversaciones y no leídos. Las tarjetas, botones, chips, hojas y esqueletos del kit ya incluyen tratamiento de foco o de movimiento según corresponda. [paleta](../lib/core/theme/app_colors.dart) · [CTA](../lib/ui/primary_button.dart) · [bandeja](../lib/features/messages/pages/messages_tab.dart#L231) · [esqueleto](../lib/ui/skeleton_box.dart#L30)
- Coach y Mensajes consumen casos de uso y servicios por `AppDependencies`. Sus archivos no importan `infrastructure/` ni leen los datasets mock; el dominio revisado no importa Flutter, Supabase ni SQLite. La búsqueda estática en el alcance auditado no encontró llamadas de log que imprimieran contenido de chat, documentos o datos de verificación.
- Las pruebas temporales se ejecutaron con widgets y dobles en una copia del commit. Siete caracterizaciones comprobaron los comportamientos descritos en I3–I7 e I11. Tres pruebas dejaron expuestos el error al cerrar la hoja de verificación y los dos desbordes a 320 px (I8, I12). Con `TextScaler.linear(1.5)`, Inter empaquetada y animaciones desactivadas, las otras diez combinaciones de pantalla y ancho no lanzaron excepción de layout en las vistas ejercitadas. Esto incluye las vistas iniciales de Interesados, Onboarding, Bandeja y Chat a 320 y 390 px, más Panel y Mi perfil a 390 px.
- La comprobación práctica se hizo con widget tests. Quedaron sin verificar un build web o nativo, el picker nativo, VoiceOver/TalkBack, el contraste de cada combinación y un adaptador Supabase real.

## Resumen de correcciones e integración con el router (Fase 4)

### Tabla de hallazgos

| Hallazgo | Estado | Commit | Notas |
| --- | --- | --- | --- |
| C1 | Corregido | `cd8ce60` | Casos de uso `ensureCoachProfile` y `getCoachIdForProfile`; falta cablear parámetros en `lib/app/app_router.dart` |
| C2 | Corregido | `758106d` | Autorización por `readerId` en `getConversation`, `getMessages`, `watchMessages` y `ChatController.init` |
| I1 | Corregido | `08fb46b` | Bloqueo bilateral en `ModerationService`, `MockChatRepository`, `MessagesListController` y `ChatController` |
| I2 | Corregido | `994230b` | `DeleteCoachAccountData` idempotente; retira ficha, planes, plantillas, solicitudes y chats; analítica desacoplada |
| I3 | Corregido | `1807f42` | `openDirectConversation` + `ConversationOrigin` + regla de reseñas en `DATA.md`; falta invocación en flujo estudiante/router |
| I4 | Corregido | `00b35ce` | Borrador por `profileId`, escrituras serializadas, estado real y tarjeta «Continuar registro» en Panel |
| I5 | Corregido | `eb41213` | `DraftCertification.id` estable como `ValueKey` |
| I6 | Corregido | `52834f5` | Tokens de generación en Panel e Interesados y `ErrorState` recuperable en métricas |
| I7 | Corregido | `0cbf877` | Ciclo de vida por generación, `onDone`, timeout, compositor bloqueado en carga/error y plantillas aisladas |
| I8 | Corregido | `8414850` | Comprobación `sheetCtx.mounted` y serialización de pickers en hoja de verificación |
| I9 | Corregido | `3491403` | Streams `onProfileChanged`/`onConversationsChanged`, parcheo por sección y recarga en bandeja vacía |
| I10 | Corregido | `10511eb` | `ContactRequest.conversationId`, analítica aparte y estado/error/reintento en hojas |
| I11 | Corregido | `ed39a6c` | `reorderGallery` ya no sobrescribe `avatarUrl` |
| I12 | Corregido | `b6e4beb` | Layout adaptable sin overflows a 320 px y 390 px con texto 1,5× |
| I13 | Corregido | `b3190b7` | `MediaStorage.resolveLocalBytes` + `CoachPhotoBox` compartido + `MediaPickResult` con error/reintento |
| I14 | Corregido | `e80c871` | `ReportTargetType.conversation`, reporte de mensaje por ID, validadores y moderación en Panel |
| I15 | Pendiente de Supabase | — | Migraciones evolutivas SQL dependen del esquema y adaptador real de Supabase |
| I16 | Corregido | `e020a54` | Mutaciones aplicadas localmente y reutilización de subida + pie de foto al reintentar adjunto |
| I17 | Pendiente de Supabase | `5c4f50a` | Seam `AppDependencies.withPorts` y resúmenes vivos preparados; DI remota completa pendiente de Supabase |
| M1 | Corregido | `d65c59f` | Objetivos táctiles ≥44 y botones accesibles Subir/Bajar con posición en galería |
| M2 | Corregido | `7c3f55e` | Semántica «Leído»/«Enviado», `BusyIndicator` y `adaptivePageRoute` para reducir movimiento |
| M3 | Corregido | `52dd627` | Tokens `AppColors`/`AppRadii` y contador único de bio |
| M4 | Corregido | `7976815` | «Interés reciente» en Panel ordenado por `createdAt` descendente |
| M5 | Corregido | `415806d` | Toggle «Plan activo» bloqueado al tope de 5 y validación de «Qué incluye» (3–6 nuevos, preservando legados) |
| M6 | Corregido | `6eae9ca` | Proyección en vivo desde campos en edición y video corto en `CoachStudentPreviewPage`; unificar con widgets privados de estudiante queda fuera del alcance de coach |

### Validación

- `flutter analyze`: `No issues found!`
- `flutter test`: `325/326` tests en verde (`+52` regresiones nuevas de coach y Mensajes). El único fallo corresponde a la prueba de caracterización previa del auditor de estudiante (`test/review/student_auth_review_test.dart:123`), que esperaba el comportamiento anterior a C2 (permitir abrir y escribir en un chat ajeno cuando el router no pasa `profileId`); se dejó intacta por indicación del coordinador para integrarla con la rama `arreglos-estudiante`.

### Firmas exactas para cablear en `lib/app/app_router.dart`

Casos de uso en `AppDependencies`:
- `Future<String?> deps.getCoachIdForProfile(String profileId)`
- `Future<String> deps.ensureCoachProfile({required String profileId, required String displayName, String? city})`
- `Future<Conversation> deps.openDirectConversation({required String studentId, required String coachId, String? inquiredPlanId, String? inquiredPlanTitle})`

Widgets del coach y Mensajes (para la sesión `user = auth.currentUser`):
- `CoachOnboardingPage(profileId: user.id, displayName: user.name, coachId: coachIdOpcional, onCompleted: ..., preferences: prefs)`
- `CoachDashboardTab(coachProfileId: user.id, displayName: user.name, coachId: coachIdOpcional, preferences: prefs, onViewAllInterested: ..., onOpenProfileEditor: ...)`
- `CoachInterestedTab(coachProfileId: user.id, displayName: user.name, coachId: coachIdOpcional, preferences: prefs)`
- `CoachProfileTab(coachProfileId: user.id, displayName: user.name, coachId: coachIdOpcional, preferences: prefs, onSignedOut: ..., onAccountDeleted: ...)`
- `MessagesTab(role: UserRole.coach, profileId: user.id, coachId: coachIdOpcional, preferences: prefs, onOpenChat: ...)`
- `ChatPage(conversationId: convId, role: UserRole.coach, profileId: user.id, coachId: coachIdOpcional, inquiredPlanId: ..., inquiredPlanTitle: ..., initialDraft: ..., otherDisplayName: ..., otherAvatarPath: ..., otherProfileId: ..., preferences: prefs)`

Nota: cuando se pasa `profileId` / `coachProfileId` sin `coachId`, cada controlador del coach resuelve o provisiona automáticamente su ficha propia mediante `ensureCoachProfile` (y `ChatController` resuelve `coachId` vía `getCoachIdForProfile` para cargar sus plantillas rápidas), sin recurrir nunca al seed de Carlos. Si no se pasa ni `coachId` ni `profileId`/`coachProfileId`, se mantiene el fallback al seed únicamente para demos/tests heredados.
