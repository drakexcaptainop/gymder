# Its Gymtastic · Monetización con publicidad

Investigación de noviembre de 2026 para resolver la decisión pendiente «Red publicitaria» de `docs/PENDIENTES.md` (§6 y §7). Las cifras salen de fuentes públicas, casi todas de proveedores o blogs del sector: sirven para comparar, no para proyectar ingresos. El dato válido será el de nuestro propio tráfico.

## 1. Punto de partida en la app

- El feed de Descubrir ya inserta un **anuncio cada 7 tarjetas** (`AdFeedInserter`) con la tarjeta propia `Ad` (título, imagen, enlace, ventana `startsAt`/`endsAt`) y eventos `impression`, `click` y `skipped`.
- Existe el puerto `AdRepository` (hoy `MockAdRepository`) y la bandera `adFree` para un futuro plan «Sin anuncios».
- iOS ya tiene el puente de ATT (`lib/app/tracking_transparency.dart`) y `PrivacyInfo.xcprivacy`.

Conclusión: el formato natural es el **anuncio nativo dentro del feed**. Encaja en la tarjeta existente sin romper el diseño y paga más que un banner.

## 2. Redes que pagan por mostrar anuncios

| Red | Qué es | Formatos útiles aquí | Integración Flutter | A favor | En contra |
|---|---|---|---|---|---|
| **Google AdMob** | Red de Google, la más usada en apps | Nativo, banner, intersticial, recompensado | Plugin oficial `google_mobile_ads` | Mejor relleno en Latinoamérica y mercados emergentes. Trae mediación y el formulario de consentimiento (UMP). Plugin oficial y mantenido | eCPM por debajo de MAX en mercados de nivel 1 |
| **AppLovin MAX** | Mediación por subasta (bidding) entre muchas redes | Nativo, banner, intersticial, recompensado | Plugin `applovin_max` o adaptador dentro de AdMob | Suele tener el eCPM más alto en EE. UU. y Europa | Más orientado a juegos. Más configuración |
| **Unity LevelPlay** (ex ironSource) | Mediación de Unity tras fusionarse con ironSource | Intersticial, recompensado, banner | Plugin `unity_levelplay_mediation` o adaptador en AdMob | Fuerte en recompensados | Muy orientado a juegos. Poco valor para nativos en una app como esta |
| **Meta Audience Network** | Demanda de anunciantes de Facebook e Instagram | Nativo, intersticial, banner | Solo como adaptador de mediación (`gma_mediation_meta`) | Buena demanda nativa | Solo subasta (bidding) desde 2021. Sin banners adaptativos |
| **Patrocinios directos** | Vender el espacio a gimnasios, marcas de suplementos o ropa deportiva | La tarjeta `Ad` que ya existe | Ninguna SDK: `AdRepository` contra la API de AWS | Nicho fitness: el anunciante paga más por público segmentado. Sin SDK de terceros ni rastreo | Hay que vender la campaña. Pocos anunciantes al principio |

Referencias de eCPM (anuncio recompensado en mercados de nivel 1, una de las fuentes): AppLovin MAX unos 22 a 28 USD, AdMob y LevelPlay unos 20 USD, Unity Ads unos 18 USD. Los nativos y banners pagan bastante menos, y en Latinoamérica la cifra baja mucho. Sin plataforma de consentimiento (CMP) configurada, el eCPM cae notablemente.

## 3. Cobros

- **AdMob** paga una vez al mes, alrededor del día 21, si el saldo supera el umbral (**100 USD**, o su equivalente en la moneda de la cuenta; por ejemplo 60 000 CLP). Por debajo del umbral, el saldo se acumula al mes siguiente. Hay que verificar identidad y dirección, y elegir método de pago a partir de 10 USD.
- Según una nota de junio de 2026 (ppc.land), Google habilitó cobros por **PayPal Hyperwallet** en 21 países de Latinoamérica y el Caribe para AdSense, AdMob y Ad Manager. Confirmarlo en el centro de ayuda de Google antes de contar con ello.
- AppLovin y Unity tienen sus propios umbrales y condiciones: no los encontré publicados en esta investigación. Revisarlos al abrir la cuenta.

## 4. Recomendación

1. **Fase 1 · AdMob nativo.** Implementar un `AdMobAdRepository` (o un adaptador de tarjeta) con `google_mobile_ads` y el formato **Native Advanced**, que se muestra en la posición 7 del feed con el mismo marco de la tarjeta actual y la etiqueta «Anuncio». Usar el formulario **UMP** de Google para el consentimiento (GDPR y estados de EE. UU.) y pedir ATT en iOS **antes** de inicializar el SDK. Mantener el anuncio propio como **relleno** cuando AdMob no entregue.
2. **Fase 2 · Mediación.** Con tráfico estable, activar la mediación de AdMob con **Meta Audience Network** y **AppLovin** (adaptadores `gma_mediation_meta` y `gma_mediation_applovin`) y medir con pruebas A/B. Los proveedores hablan de un 20 a 40 % más de eCPM al mediar; es una cifra de marketing y hay que comprobarla con datos propios.
3. **En paralelo · Patrocinios directos.** Vender la tarjeta del feed a gimnasios y marcas locales. Es el canal con más margen para una app de nicho fitness, y la infraestructura (`Ad`, ventana de fechas, eventos) ya existe.
4. **Plan «Sin anuncios».** Cobrarlo con compra dentro de la app (StoreKit y Google Play Billing) y activar la bandera `adFree`. Apple exige pago in-app para eliminar anuncios.

Evitar los **intersticiales** en medio del swipe y los **recompensados**: interrumpen el flujo principal y encajan mejor en juegos.

## 5. Requisitos antes de publicar con anuncios

- Cuenta de AdMob, app registrada e IDs de bloque de anuncios por plataforma. Usar los **IDs de prueba** durante el desarrollo: hacer clic en anuncios reales propios puede suspender la cuenta.
- Archivo `app-ads.txt` en el dominio del desarrollador declarado en las tiendas.
- `Info.plist`: `GADApplicationIdentifier`, `SKAdNetworkItems` y el texto de `NSUserTrackingUsageDescription` (ya existe). `AndroidManifest.xml`: el `meta-data` `com.google.android.gms.ads.APPLICATION_ID`.
- Actualizar `PrivacyInfo.xcprivacy`, la etiqueta de privacidad de App Store y la sección «Seguridad de los datos» de Google Play: el SDK recopila identificadores de publicidad.
- Términos y Privacidad: declarar anuncios personalizados y cómo desactivarlos (ya figura como pendiente).

## Fuentes

- [Top AdMob Alternatives for App Monetization 2026 (metacto)](https://www.metacto.com/blogs/admob-competitors-and-alternatives-in-2024-comprehensive-guide)
- [6 Best Mobile Ad Networks for App Monetization in 2026 (elo.ad)](https://elo.ad/blog/posts/best-mobile-ad-networks-for-app-monetization/)
- [The State of Mobile Ad Networks in 2026 (GameBiz Consulting)](https://www.gamebizconsulting.com/newsletter/admon-newsletter-12-mobile-ad-networks-2026)
- [Mobile Ad eCPM Benchmarks 2026 (appadrevenue.com)](https://www.appadrevenue.com/guides/mobile-ad-ecpm-benchmarks)
- [How Much Do Mobile Ads Pay? (appadrevenue.com)](https://www.appadrevenue.com/guides/how-much-do-mobile-ads-pay)
- [Unity Ads vs AdMob vs AppLovin MAX (Medium)](https://medium.com/@unitysourcecode2026/unity-ads-vs-aafb948756ca)
- [AdMob Flutter · Mediación con Meta Audience Network](https://developers.google.com/admob/flutter/mediation/meta)
- [AdMob Flutter · Mediación con AppLovin](https://developers.google.com/admob/flutter/mediation/applovin?hl=en)
- [AdMob · Umbrales de pago](https://support.google.com/admob/answer/2772208?hl=en)
- [Google brings PayPal Hyperwallet payouts to 21 LATAM territories (ppc.land)](https://ppc.land/google-brings-paypal-hyperwallet-payouts-to-21-latam-territories/)
