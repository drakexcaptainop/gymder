# Its Gymtastic — Front versión 1 (diseño)

Diseño y prototipo de la versión "Tinder de coaches". La especificación completa está en `PROMPT.md`.

## Contenido

- `prototipo/index.html` — prototipo navegable completo en un solo archivo (HTML + CSS + JS, sin dependencias). Ábrelo en el navegador.
  - Flujos: bienvenida, login, registro (3 pasos), onboarding de estudiante (4) y de coach (5).
  - Estudiante: Descubrir con swipe y un anuncio cada 7 coaches, Filtros, perfil del coach, detalle del plan, Favoritos, Mensajes, match y Perfil.
  - Coach: Panel, Favoritos recibidos, Mensajes con respuestas rápidas y editor de perfil y planes.
  - Datos mock en la capa `DB` / `API`, separada de las vistas, para conectar un backend después.
  - Demo: un correo que empiece con `coach` entra como coach; la contraseña `error` muestra el estado de error.
- `claude-design/` — artboards del lienzo de Claude Design (`*.dc.html`) y su índice `canvas.json`.

## Paleta

| Uso | Hex |
|---|---|
| Navy | `#0B1F3A` |
| Lima (CTA) | `#B6F23A` |
| Cian | `#22D3EE` |
| Gris claro | `#E5E9F0` |
| Gris azulado | `#5B6B82` |

Tipografía: Inter 400/500/600/700.
