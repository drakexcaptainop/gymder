# PROMPT: Its Gymtastic (versión "Tinder de coaches")

Construye una app móvil (mobile-first, 390×844 como referencia) llamada **Its Gymtastic**. En esta primera versión la app es **únicamente un buscador de coaches con mecánica de swipe tipo Tinder**. Los estudiantes descubren coaches deslizando tarjetas, ven el perfil completo y los planes de cada coach. Los coaches se registran, arman su perfil y sus planes, y ven quién se interesó en ellos. La app se financia con **publicidad**.

**Fuera de alcance en esta versión:** rutinas, alimentación, seguimiento, calendario, evaluaciones, pagos in-app. No construir nada de eso, ni dejar pantallas vacías o botones que lo sugieran.

Idioma de la interfaz: **español**. Los datos pueden ser mock (sin backend) pero la arquitectura debe permitir conectar uno después (capa de datos separada de las vistas).

---

## 1. Roles

Hay dos roles, elegidos en el registro. Cada rol tiene navegación y vistas completamente separadas.

- **Estudiante:** busca coaches, desliza tarjetas, guarda favoritos, ve perfiles y planes, contacta.
- **Coach:** crea y edita su perfil público, publica planes, ve el interés recibido.

---

## 2. Paleta de colores

| Uso | Nombre | Hex |
|---|---|---|
| Color principal, textos, barras, botones oscuros | Navy | `#0B1F3A` |
| Acento, CTA principal, estados activos, badges | Lima | `#B6F23A` |
| Hover de enlaces, detalles secundarios, foco | Cian | `#22D3EE` |
| Fondos de superficie, bordes, chips inactivos | Gris claro | `#E5E9F0` |
| Texto secundario, placeholders, iconos inactivos | Gris azulado | `#5B6B82` |
| Fondo de pantallas y tarjetas | Blanco | `#FFFFFF` |

Reglas de uso:
- Texto principal `#0B1F3A` sobre blanco. Texto secundario `#5B6B82`.
- CTA primario: fondo `#B6F23A`, texto `#0B1F3A` (nunca texto blanco sobre lima).
- Botón secundario: fondo blanco, borde 1px `#E5E9F0`, texto navy.
- Superficies oscuras (banners, cabeceras de plan destacado): fondo navy, texto blanco, acento lima.
- Semánticos (solo cuando hagan falta): error `#D64545`, éxito = lima con texto navy.
- Swipe: "Me interesa" = lima, "Pasar" = gris `#E5E9F0` con icono navy, "Super interés" = cian.
- Contraste mínimo 4.5:1 en texto. Sin gradientes agresivos.

## 3. Tipografía y estilo

- Fuente: **Inter** (400, 500, 600, 700). Títulos 26–30px/600 con letter-spacing -0.02em; cuerpo 15–16px; secundario 13px; etiquetas 11–12px.
- Radios: 12px botones e inputs, 16px tarjetas, 28px tarjeta de swipe, pill (999px) chips.
- Bordes 1px `#E5E9F0`; sombras muy suaves solo en la tarjeta de swipe.
- Alturas táctiles mínimas 44px. Iconos de línea (stroke 1.75px), un solo set consistente. Sin emojis.
- Estados obligatorios en todo componente: normal, hover, activo/pressed, foco visible (anillo cian), deshabilitado, cargando, vacío, error.

---

## 4. Flujo general

1. **Splash** → 2. **Bienvenida** (Iniciar sesión / Crear cuenta) → 3. **Login o Registro** → 4. **Onboarding** según rol → 5. **App principal** del rol.

Sesión persistente. Cerrar sesión desde Perfil/Ajustes.

---

## 5. Autenticación

### 5.1 Bienvenida
Logo/wordmark "Its Gymtastic" en navy, frase corta de valor ("Encuentra al coach que va contigo"), botón lima "Crear cuenta", botón secundario "Iniciar sesión". Enlaces a Términos y Privacidad.

### 5.2 Iniciar sesión
- Campos: correo, contraseña (con mostrar/ocultar).
- Enlace "¿Olvidaste tu contraseña?" → pantalla de recuperación (correo → confirmación "Te enviamos un enlace").
- Botón principal "Entrar". Acceso opcional con Google / Apple.
- Validación en línea: correo con formato válido, contraseña requerida. Mensaje de error claro bajo el campo y estado de error genérico si las credenciales fallan.
- Estado cargando en el botón.

### 5.3 Registro (3 pasos con indicador de progreso)
1. **Rol:** dos tarjetas grandes seleccionables: "Soy estudiante, busco coach" / "Soy coach, quiero conseguir estudiantes".
2. **Cuenta:** nombre completo, correo, contraseña (mínimo 8 caracteres, indicador de fuerza), aceptar términos (checkbox obligatorio).
3. **Verificación:** código de 6 dígitos enviado al correo (campo segmentado, reenviar código con cuenta regresiva de 30 s).

Luego pasa al onboarding del rol elegido.

---

## 6. Onboarding

### 6.1 Estudiante (4 pantallas, se puede saltar el último)
1. **Objetivo** (selección múltiple de chips): bajar de peso, ganar músculo, fuerza, resistencia, movilidad, rehabilitación, preparación para competencia, salud general.
2. **Nivel:** principiante / intermedio / avanzado.
3. **Preferencias de entrenamiento:** modalidad (presencial / online / ambas), ciudad (autocompletar) y radio en km si es presencial, presupuesto mensual (slider con rango).
4. **Foto y datos básicos** (opcional): foto, edad, género (opcional).

Estas respuestas alimentan el feed y el "% de compatibilidad".

### 6.2 Coach (5 pasos, guardado de borrador)
1. **Identidad:** foto de perfil, nombre público, ciudad, años de experiencia.
2. **Especialidades** (chips, máx. 5): fuerza, hipertrofia, pérdida de grasa, funcional, crossfit, running, yoga, pilates, calistenia, rehabilitación, deportes específicos, adulto mayor, embarazo.
3. **Bio y credenciales:** bio (máx. 300 caracteres con contador), certificaciones (lista con nombre + institución + año), idiomas.
4. **Modalidad y tarifas:** presencial / online / ambas, lugar de entrenamiento, rango de precio.
5. **Galería:** de 3 a 6 fotos o un video corto (máx. 30 s) que se mostrarán en la tarjeta y el perfil.

El perfil del coach no aparece en el feed hasta completar los pasos 1–3 y subir al menos 3 fotos.

---

## 7. Vistas del ESTUDIANTE

Barra inferior fija con 4 pestañas: **Descubrir** · **Favoritos** · **Mensajes** · **Perfil**. Pestaña activa: icono navy con indicador lima; inactiva `#5B6B82`.

### 7.1 Descubrir (pantalla principal, mecánica swipe)

**Cabecera:** wordmark a la izquierda, botón de filtros a la derecha (con punto lima si hay filtros activos).

**Pila de tarjetas:** una tarjeta principal visible, con la siguiente asomando detrás (escala 0.95, desplazada 12px abajo).

**Contenido de la tarjeta de coach** (ocupa casi toda la pantalla, radio 28px):
- Foto a sangre completa (carrusel por toques en los lados izquierdo/derecho; indicadores en barritas arriba).
- Capa oscura inferior (degradado navy → transparente, solo para legibilidad del texto).
- Nombre y edad/experiencia, ciudad y distancia ("a 3 km" o "Online").
- Chips de especialidades (máx. 3 visibles).
- Calificación (estrella + promedio + n.º de reseñas) y precio "desde $X / mes".
- Badge de compatibilidad (pill lima, texto navy): "92% compatible".
- Botón de información (i) que abre el perfil completo.

**Gestos:**
- Deslizar derecha = "Me interesa" (se guarda en Favoritos y se notifica al coach). Sello "ME INTERESA" lima rota -12° sobre la tarjeta.
- Deslizar izquierda = "Pasar". Sello "PASAR" gris.
- Deslizar arriba = "Super interés" (cian, limitado a 1 por día en cuenta gratis).
- Toque en la tarjeta (no en los lados de foto) o en (i) = abrir perfil.
- Física: la tarjeta rota según el arrastre, umbral de decisión al 35% del ancho, vuelve con resorte si no se supera; animación de salida 250 ms.

**Botones de acción bajo la pila (equivalentes accesibles a los gestos):**
Deshacer (gris, 1 por sesión en gratis) · Pasar (círculo grande blanco con borde) · Super interés (cian, pequeño) · Me interesa (círculo grande lima).

**Publicidad (regla central):**
- **Cada 7 tarjetas de coach aparece 1 tarjeta de publicidad.** Contador: coaches 1–7 → anuncio → coaches 8–14 → anuncio, y así sucesivamente. El contador cuenta tarjetas de coach vistas (con swipe a la derecha o izquierda), no los anuncios.
- La tarjeta de anuncio tiene exactamente el mismo tamaño y posición que una de coach, para que se perciba como parte de la pila, pero debe estar **claramente rotulada con "Publicidad"** (pill en la esquina superior izquierda, fondo blanco, texto navy).
- Contenido: imagen o video (hasta 15 s, sin sonido por defecto), título del anunciante, texto corto y un botón CTA ("Conocer más" por defecto, configurable).
- Comportamiento: se puede deslizar a cualquier lado para descartarla (no cuenta como "me interesa" ni "pasar"). El botón "Omitir" aparece a los 3 segundos con una cuenta regresiva circular. El toque en el CTA abre el enlace del anunciante en navegador interno.
- Los botones Me interesa / Pasar / Super interés / Deshacer se desactivan visualmente mientras se muestra un anuncio y aparece solo "Continuar".
- Registrar eventos de anuncio: impresión, clic, omitido, tiempo visto.
- Slot de anuncios conectable a una red publicitaria (ej. Google AdMob, formato nativo) o a un servidor propio de campañas; con un anuncio de relleno (house ad) si no hay inventario.
- No mostrar anuncio en la primera tarjeta de la sesión, ni dos seguidos.
- Opcional futuro: plan "Sin anuncios" (suscripción). Dejar el flag `adFree` en el modelo de usuario.

**Estados de la pantalla:**
- Cargando: tarjeta esqueleto con shimmer.
- Sin más coaches: "Ya viste todos los coaches de tu zona" + botones "Ampliar distancia" y "Revisar los que pasaste".
- Sin conexión: mensaje con botón "Reintentar".
- Primer uso: overlay breve de 3 pasos explicando los gestos (descartable, se guarda).

### 7.2 Filtros (hoja inferior)
- Modalidad (presencial / online / ambas), distancia (slider 1–100 km), especialidades (chips), precio (rango doble), calificación mínima (3+, 4+, 4.5+), género del coach (opcional), idioma.
- Botones: "Limpiar" y "Aplicar (N resultados)".

### 7.3 Perfil completo del coach (vista de detalle)
Se abre como pantalla completa desde la tarjeta. Botón de volver, compartir y reportar/bloquear en menú (⋯).

Secciones en orden:
1. **Galería** (carrusel de fotos/video, 4:5).
2. **Encabezado:** nombre, ciudad, años de experiencia, badge "Verificado" si aplica, calificación y n.º de reseñas.
3. **Compatibilidad:** pill lima con % y 2–3 razones ("Entrena fuerza como buscas", "A 3 km de ti", "Dentro de tu presupuesto").
4. **Sobre mí:** bio.
5. **Especialidades** (chips).
6. **Certificaciones** (lista con institución y año).
7. **Modalidad y ubicación:** presencial/online, zona de entrenamiento (mapa estático pequeño, sin dirección exacta), horarios generales.
8. **Planes** (ver 7.4), tarjetas horizontales deslizables.
9. **Reseñas:** promedio, distribución por estrellas, 3 reseñas recientes y "Ver todas".
10. **Resultados / transformaciones** (opcional, galería de antes/después con consentimiento).

**Barra de acción fija inferior:** botón secundario "Guardar" (corazón) y botón lima "Contactar" (si ambos hicieron match o el coach permite mensajes directos) o "Me interesa" si aún no ha dado swipe.

### 7.4 Planes del coach (visualización)
Cada plan es una tarjeta con:
- Nombre (ej. "Plan Fuerza 12 semanas"), duración, precio (mensual o total), modalidad.
- Qué incluye (lista de 3–6 ítems con check): sesiones por semana, seguimiento por chat, ajustes de plan, videollamadas, etc.
- Etiqueta "Más popular" (lima) si el coach lo marca.
- Botón "Ver detalle" → pantalla del plan con descripción completa, requisitos, a quién va dirigido, política de cancelación y botón "Consultar este plan" (abre chat con el coach y pre-llena el mensaje con el plan).
- **No hay pago ni contratación dentro de la app en esta versión**; el estudiante solo consulta. Dejar claro en el copy ("El pago se acuerda directamente con el coach").

### 7.5 Favoritos
- Grilla de 2 columnas con los coaches a los que dio "Me interesa" o "Super interés" (foto, nombre, especialidad, precio).
- Pestañas: "Me interesa" · "Match" (el coach también mostró interés) · "Pasados" (para reconsiderar).
- Acciones: quitar, abrir perfil, contactar si hay match.
- Estado vacío con botón "Ir a Descubrir".

### 7.6 Mensajes
- Lista de conversaciones (foto, nombre, último mensaje, hora, indicador de no leído lima).
- Chat de texto simple (envío de texto e imagen). Solo se habilita con match o si el coach tiene "mensajes abiertos".
- Estado vacío: "Cuando haya match podrás escribir aquí".
- Aviso de seguridad fijo la primera vez: no compartir datos bancarios ni pagar fuera de canales seguros.

### 7.7 Perfil del estudiante
- Foto, nombre, objetivos, nivel, ciudad (editables).
- Preferencias de búsqueda (las del onboarding).
- Ajustes: notificaciones, privacidad (quién puede escribirme), idioma, cuenta (cambiar correo/contraseña), "Quitar anuncios" (futuro, deshabilitado con etiqueta "Próximamente"), ayuda, términos, cerrar sesión, eliminar cuenta.

---

## 8. Vistas del COACH

Barra inferior fija con 4 pestañas: **Panel** · **Interesados** · **Mensajes** · **Mi perfil**.

### 8.1 Panel
- Saludo y estado del perfil: barra de completitud (% con lista de pendientes: "Sube 2 fotos más", "Agrega una certificación").
- Métricas simples (rango 7 / 30 / 90 días): visitas al perfil, "me interesa" recibidos, matches, consultas de planes. Cada una con número y variación vs. periodo anterior. Sin gráficos complejos: una sola gráfica de barras de interés por día.
- Interés reciente: últimos 3 estudiantes interesados (foto, nombre, objetivo) con "Ver todos".
- Aviso si el perfil está oculto (incompleto o pausado).
- Interruptor "Perfil visible en el feed".

### 8.2 Interesados
- Lista de estudiantes que dieron "Me interesa"/"Super interés" (el super interés va arriba con indicador cian).
- Tarjeta de estudiante: foto, nombre, edad, objetivo, nivel, modalidad, presupuesto, distancia, compatibilidad.
- Acciones: "Aceptar" (crea match y abre chat), "Ahora no" (lo oculta). Ver perfil del estudiante en hoja inferior.
- Filtro por objetivo y por plan consultado.
- Estado vacío con consejos para mejorar el perfil.

### 8.3 Mensajes
Igual que el estudiante, con respuestas rápidas guardadas (plantillas editables) y etiqueta del plan consultado en la cabecera del chat.

### 8.4 Mi perfil (editor)
Vista previa en vivo de cómo se ve la tarjeta de swipe y el perfil público ("Ver como estudiante").

Secciones editables:
- **Datos públicos:** foto, nombre, ciudad, bio, años de experiencia, idiomas.
- **Galería:** ordenar (arrastrar), eliminar, subir; la primera foto es la portada de la tarjeta.
- **Especialidades y certificaciones.**
- **Modalidad, zona y horarios.**
- **Planes (CRUD):**
  - Lista de planes con orden, activar/desactivar y marcar "Más popular" (solo uno).
  - Formulario: nombre, descripción, duración (semanas), precio, modalidad, sesiones por semana, qué incluye (ítems repetibles), a quién va dirigido, política de cancelación.
  - Máx. 5 planes activos.
  - Vista previa del plan tal como lo ve el estudiante.
- **Reseñas:** ver y responder (no se pueden borrar).
- **Ajustes:** notificaciones, mensajes abiertos o solo match, pausar perfil, cuenta, cerrar sesión, eliminar cuenta.
- **Verificación:** subir documento de identidad y certificación para obtener el badge "Verificado" (estado: sin enviar / en revisión / verificado / rechazado).

---

## 9. Lógica de matching y feed

- El feed se ordena por compatibilidad: puntaje = objetivos vs. especialidades (40%) + distancia/modalidad (25%) + presupuesto vs. tarifa (20%) + calificación (10%) + actividad reciente del coach (5%).
- No repetir coaches ya vistos en la sesión; los pasados reaparecen solo tras "Revisar los que pasaste".
- **Match** = el estudiante dio interés y el coach aceptó. Notificación push y pantalla de match: fondo navy, dos fotos que se unen, texto "¡Es un match!", botones lima "Enviar mensaje" y secundario "Seguir explorando".
- Límites cuenta gratuita estudiante: super interés 1/día, deshacer 1/sesión. Ilimitado el "Me interesa".
- Límites coach: aceptar interesados ilimitado en esta versión.

## 10. Modelo de datos mínimo

- **User:** id, rol, nombre, correo, foto, ciudad, geo, adFree, createdAt.
- **StudentProfile:** userId, objetivos[], nivel, modalidad, radioKm, presupuestoMin/Max, edad, género.
- **CoachProfile:** userId, bio, experiencia, especialidades[], certificaciones[], idiomas[], modalidad, zona, galería[], precioDesde, rating, nReseñas, verificado, visible, completitud.
- **Plan:** id, coachId, nombre, descripción, semanas, precio, modalidad, sesionesSemana, incluye[], dirigidoA, cancelación, popular, activo.
- **Swipe:** studentId, coachId, tipo (like | pass | super), fecha.
- **Match:** id, studentId, coachId, estado (pendiente | aceptado | rechazado), fecha.
- **Message / Conversation.**
- **Review:** id, coachId, studentId, estrellas, texto, respuesta.
- **AdImpression:** id, adId, userId, evento (impresión | clic | omitido), segundosVistos, posiciónEnFeed.
- **Ad:** id, anunciante, media, título, texto, cta, url, activo.

## 11. Requisitos no funcionales

- Imágenes optimizadas y precargadas (precargar las 3 siguientes tarjetas).
- Gestos a 60 fps; usar transformaciones (translate/rotate), no layout.
- Accesibilidad: todos los gestos tienen botón equivalente, etiquetas ARIA, foco visible, contraste AA, tamaño de texto escalable, respeta "reducir movimiento".
- Privacidad: ubicación aproximada (no exacta), consentimiento de datos y de publicidad personalizada, reportar y bloquear usuarios.
- Moderación: reportes de perfiles y de anuncios.
- Analítica de eventos: registro, onboarding completo, swipes, matches, planes vistos, consultas, impresiones y clics de anuncios.

## 12. Entregables esperados

1. Flujos completos navegables: Bienvenida → Registro/Login → Onboarding → App de estudiante y App de coach.
2. Pantallas listadas en las secciones 5–8, con todos sus estados.
3. Mecánica de swipe funcional con inserción de anuncio cada 7 tarjetas de coach.
4. Datos mock: al menos 20 coaches, 5 planes variados, 8 estudiantes interesados, 3 anuncios.
5. Componentes reutilizables (botones, chips, tarjetas, hoja inferior, campos, barra inferior) con la paleta y reglas de arriba.
