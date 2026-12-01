const legalPolicyVersion = '2026-11-30';
const legalEffectiveDate = '30 de noviembre de 2026';

class LegalSection {
  const LegalSection(this.title, this.paragraphs);

  final String title;
  final List<String> paragraphs;
}

const privacySections = [
  LegalSection('Responsable y contacto', [
    'Its Gymtastic es operada por [RAZÓN SOCIAL], responsable del tratamiento de los datos personales. Para consultas sobre privacidad y para ejercer tus derechos, escribe a [CORREO-DE-CONTACTO].',
  ]),
  LegalSection('Datos que recogemos', [
    'Al registrarte recibimos tu nombre, correo electrónico, rol, datos de autenticación y estado de verificación. Si usas un proveedor de inicio de sesión, recibimos los datos que autorices, como tu identificador, nombre y correo.',
    'Al crear tu perfil puedes aportar objetivos de entrenamiento, nivel, preferencias, presupuesto, edad, ciudad o zona aproximada y fotos. También tratamos los datos profesionales, planes, videos y, si solicitas verificación como coach, los documentos que envíes. Usamos ciudad o zona aproximada para ayudarte a encontrar perfiles cercanos.',
    'Cuando usas el servicio registramos favoritos, perfiles que pasaste, solicitudes de contacto, mensajes y sus adjuntos, reseñas, reportes, bloqueos y preferencias. Los eventos de uso pueden incluir visitas a perfiles, apertura de pantallas, consultas de planes e impresiones, clics, omisiones y tiempo de visualización de anuncios.',
  ]),
  LegalSection('Finalidades y bases del tratamiento', [
    'Tratamos los datos necesarios para prestar el servicio que solicitas. Esto incluye autenticarte, administrar tu perfil, ordenar los perfiles compatibles, guardar favoritos, avisar de solicitudes de contacto y habilitar conversaciones entre usuarios.',
    'Cuando la ley lo permite, usamos datos para nuestros intereses legítimos en proteger las cuentas, moderar contenidos, atender reportes, reducir el fraude y medir y mejorar el funcionamiento de la app. También podemos tratar información para cumplir obligaciones legales o atender reclamaciones.',
    'Cuando corresponde, pedimos tu consentimiento para usos opcionales, como la publicidad personalizada y los permisos del dispositivo. Puedes retirar el consentimiento aplicable desde las preferencias de privacidad o los ajustes del sistema. En iOS, la publicidad personalizada requiere además tu autorización de seguimiento. Puedes ver anuncios sin personalizar.',
  ]),
  LegalSection('Quién recibe tus datos', [
    'Otros usuarios pueden ver los datos que compartes en la app. El perfil público del coach puede incluir su foto, ciudad, planes y reseñas. Cuando marcas un coach como favorito, ese coach recibe tu solicitud y puede ver los datos de perfil necesarios para evaluarla. Quienes participan en un chat pueden leer sus mensajes y adjuntos.',
    'Las fotos de perfil y de galería pueden estar disponibles mediante enlaces públicos. Los documentos que envías para verificarte como coach se revisan por separado.',
    'Usamos encargados de infraestructura en la nube, almacenamiento, autenticación y servicios técnicos para operar la app. La infraestructura puede alojarse en servicios como AWS. El inicio de sesión con Google o Apple y los enlaces externos también están sujetos a las políticas de los proveedores respectivos.',
    'Las campañas del feed pueden medir interacciones. Si integramos una red publicitaria, informaremos qué proveedor interviene y qué datos usa antes de activar ese tratamiento. En ese caso la red puede recibir datos de interacción y, cuando lo autorices, identificadores para personalizar anuncios. Exigimos a los encargados y demás terceros con los que compartimos datos un nivel de protección equivalente al de esta política.',
  ]),
  LegalSection('Retención y eliminación', [
    'Conservamos los datos de cuenta y perfil mientras la cuenta esté activa, y los mensajes, archivos y eventos durante el tiempo necesario para prestar el servicio y cumplir los fines descritos. Al eliminar tu cuenta retiramos los datos asociados conforme a la ley aplicable. Podemos conservar, con acceso restringido, los datos necesarios para atender obligaciones legales, prevenir abusos o resolver reclamaciones durante el plazo que corresponda.',
    'Las copias de seguridad pueden conservar temporalmente datos eliminados hasta que termine su ciclo de rotación. Las métricas que se hayan anonimizado de forma irreversible pueden conservarse para evaluar el servicio.',
  ]),
  LegalSection('Tus derechos', [
    'Puedes consultar y rectificar tus datos desde tu perfil. Puedes iniciar la eliminación de toda tu cuenta en Perfil o Mi perfil, en Ajustes, mediante «Eliminar cuenta». También puedes solicitar acceso, rectificación, supresión, portabilidad en un formato estructurado, limitación u oposición según la ley aplicable, o retirar un consentimiento sin afectar el tratamiento anterior.',
    'Para ejercer un derecho escribe a [CORREO-DE-CONTACTO]. Podemos pedir información razonable para confirmar tu identidad. Si corresponde, puedes presentar una reclamación ante la autoridad de protección de datos competente.',
  ]),
  LegalSection('Menores, seguridad y transferencias', [
    'El servicio está dirigido a personas de 18 años o más. Si detectamos una cuenta de un menor, podremos suspenderla y eliminar sus datos conforme a la ley. Si crees que un menor nos proporcionó datos, escríbenos.',
    'Aplicamos medidas técnicas y organizativas proporcionales al riesgo, como conexiones cifradas, controles de acceso y restricciones para datos privados. Los proveedores pueden procesar datos en países distintos al tuyo. Cuando la ley lo exige, usamos salvaguardas para transferencias internacionales, como cláusulas contractuales o una decisión de adecuación.',
  ]),
  LegalSection('Cambios en esta política', [
    'Publicaremos la versión vigente en la app e indicaremos su fecha de entrada en vigor. Avisaremos de los cambios relevantes y solicitaremos un nuevo consentimiento cuando corresponda.',
  ]),
];

const termsSections = [
  LegalSection('Servicio y aceptación', [
    'Estos términos rigen el uso de Its Gymtastic, operada por [RAZÓN SOCIAL]. Al crear una cuenta aceptas estos términos y declaras tener al menos 18 años. Para consultas o reportes, escribe a [CORREO-DE-CONTACTO].',
    'La app te permite descubrir coaches, consultar planes, intercambiar solicitudes y comunicarte. Los favoritos guardan un perfil y, cuando corresponde, envían una solicitud de contacto.',
  ]),
  LegalSection('Cuenta y uso permitido', [
    'Proporciona datos veraces, mantén actualizada tu información y protege tus credenciales. Eres responsable del uso de tu cuenta. Avísanos si detectas actividad que no reconozcas.',
    'Usa la app para buscar u ofrecer servicios legítimos de entrenamiento. Está prohibido suplantar identidades, acosar, discriminar, amenazar, enviar spam, publicar datos ajenos sin permiso o interferir con la seguridad y el funcionamiento del servicio.',
  ]),
  LegalSection('Coaches, servicios y pagos', [
    'Los coaches son profesionales independientes. Its Gymtastic no los emplea ni actúa como parte de los acuerdos entre coaches y estudiantes. No garantiza la disponibilidad, las credenciales declaradas, la calidad ni los resultados del entrenamiento. Verifica las condiciones y la idoneidad del coach antes de contratar. El entrenamiento no sustituye la atención médica.',
    'Los precios publicados son orientativos. Los coaches y estudiantes acuerdan el precio final, la prestación, las cancelaciones y los reembolsos directamente. Los pagos por esos servicios se realizan fuera de la app y Its Gymtastic no los procesa.',
  ]),
  LegalSection('Contenido, reportes y bloqueo', [
    'Conservas los derechos sobre el contenido que publicas y nos das permiso para alojarlo, mostrarlo y procesarlo según la visibilidad y las funciones que uses. Publica únicamente contenido que tengas derecho a compartir. Se prohíbe contenido ilegal, sexual explícito, abusivo, discriminatorio, violento o que infrinja derechos de terceros.',
    'Puedes reportar perfiles, anuncios y contenido desde la app y bloquear a otros usuarios para limitar el contacto. Revisamos los reportes y podemos restringir o retirar contenido, adoptar medidas sobre la cuenta y comunicar el resultado cuando corresponda.',
  ]),
  LegalSection('Suspensión y cierre de cuenta', [
    'Podemos restringir o suspender el acceso ante infracciones, riesgos para otras personas, fraude o exigencias legales. Puedes pedir una revisión a [CORREO-DE-CONTACTO]. Puedes cerrar y eliminar tu cuenta desde Ajustes en la app. Los compromisos acordados directamente con un coach se gestionan con ese profesional.',
  ]),
  LegalSection('Responsabilidad y ley aplicable', [
    'En la medida en que lo permita la ley, Its Gymtastic no responde por incumplimientos entre usuarios, servicios prestados por terceros ni daños indirectos derivados de su uso. Esta limitación respeta los derechos irrenunciables del consumidor y las responsabilidades que la ley no permite excluir.',
    'Se aplica la ley de [LEY-APLICABLE], con respeto a las normas imperativas y los foros que correspondan a la persona consumidora.',
  ]),
  LegalSection('Cambios en los términos', [
    'Publicaremos los cambios en la app con su fecha de vigencia y avisaremos de los que sean relevantes. Cuando se requiera una nueva aceptación, la solicitaremos antes de que se apliquen a tu cuenta.',
  ]),
];
