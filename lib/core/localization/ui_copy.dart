import 'package:flutter/material.dart';

/// Deliberately limited to reviewed interface copy. Domain identifiers, clinical
/// text, user records, legal content and payment values are never translated.
const uiEnglishScopeNotice =
    'English preview: welcome and access are translated. Clinical workspaces, plans, legal documents and other screens remain in Spanish.';

const _englishUi = <String, String>{
  'Ajustes': 'Settings',
  'Personaliza la interfaz visual, gestiona tu cuenta y configura tus herramientas.': 'Customize the interface, manage your account and configure your tools.',
  'No se pudo guardar la apariencia en este dispositivo.': 'Could not save settings on this device.',
  'Idioma': 'Language',
  'Bienvenido a VetDosis': 'Welcome to VetDosis',
  'Dosis, expedientes y equipo de tu clínica, en un solo lugar.': 'Doses, medical records and your clinic team in one place.',
  'Iniciar sesión': 'Sign in',
  'Crear cuenta': 'Create account',
  'Anterior': 'Back',
  'Siguiente': 'Next',
  'Las referencias y respuestas asistidas requieren revisión veterinaria.': 'References and assisted responses require veterinary review.',
  'Qué incluye VetDosis Pro': 'What VetDosis Pro includes',
  'Lo que ya puedes usar en la beta cerrada.': 'What you can already use in the closed beta.',
  'Especies': 'Species',
  'Pequeñas especies': 'Small animals',
  'Perro y gato, con dosis por peso y por especie.': 'Dogs and cats, with doses by weight and species.',
  'Producción animal': 'Livestock and production',
  'Aves, bovinos, ovinos/caprinos, porcinos, peces, abejas y equinos, con herramientas por especie.': 'Birds, cattle, sheep/goats, pigs, fish, bees and horses, with species-specific tools.',
  'Exóticos': 'Exotics',
  'Herramientas y registros para exóticos y silvestres, según permisos.': 'Tools and records for exotic and wild animals, subject to permissions.',
  'Administración clínica': 'Clinic management',
  'Próximamente': 'Coming soon',
  'Cálculos con criterio': 'Clinical calculations',
  'Dosis por especie y por kg, fluidoterapia y productos comerciales. Vademécum con fuentes. Tú validas, la app te ahorra el error.': 'Doses by species and kg, fluid therapy and commercial products. A formulary with references. You validate the result.',
  'Pacientes y hospitalización': 'Patients and inpatient care',
  'Expedientes, agenda, recetas y consentimientos en PDF. Seguimiento de hospitalizados con recordatorios.': 'Records, scheduling, prescriptions and consent forms in PDF. Inpatient follow-up with reminders.',
  'Urgencias y control de RPBI': 'Emergency care and infectious waste records',
  'Retoma un episodio de urgencias desde el expediente. Registra residuos biológico-infecciosos en la bitácora de la clínica, según tus permisos.': 'Resume an emergency episode from the patient record. Record infectious biological waste in the clinic log, subject to permissions.',
  'Inventario y caja': 'Inventory and checkout',
  'Escáner de códigos y lectura de etiquetas. Ventas, crédito, abonos y promociones.': 'Barcode scanner and label reading. Sales, credit, repayments and promotions.',
  'Tu clínica como negocio': 'Your clinic as a business',
  'Dashboard, planeación financiera en pesos, punto de equilibrio. Equipo con permisos, asistencia, horarios, mensajes, avisos, tablón de notas y comisiones.': 'Dashboard, financial planning in Mexican pesos and break-even point. Team permissions, attendance, schedules, messages, notices, notes and commissions.',
  'IA que asiste, no decide': 'AI that assists, not decides',
  'Borradores, dictado por voz y lectura de etiquetas. Siempre con tu revisión profesional.': 'Drafts, voice dictation and label reading, always under professional review.',
  'Automatizaciones del asistente IA': 'AI assistant automations',
  'Pasarela de pagos': 'Payment gateway',
  'Pagos por transferencia': 'Bank transfer payments',
  'Mensajes programados por WhatsApp': 'Scheduled WhatsApp messages',
  'Página online gratis': 'Free online page',
  'Planes por especialidad': 'Specialty plans',
  'Tu espacio veterinario': 'Your veterinary workspace',
  'Recuperar acceso': 'Recover access',
  'Tu clínica': 'Your clinic',
  'Registro de usuario': 'User registration',
  'Inicio de sesión': 'Sign in',
  'Escribe tu correo y te enviaremos un enlace.': 'Enter your email and we will send you a link.',
  'Elige cómo empezar en VetDosis.': 'Choose how to get started with VetDosis.',
  'Crea tu cuenta para empezar a usar VetDosis Pro.': 'Create your account to start using VetDosis Pro.',
  'Ingresa tu correo y contraseña': 'Enter your email and password',
  'El acceso estará disponible cuando conectemos tu clínica.': 'Access will be available when your clinic is connected.',
  'Conexión pendiente. Tus datos aún no se envían a ningún servidor.': 'Connection pending. Your data has not been sent to a server.',
  'Elige una nueva contraseña.': 'Choose a new password.',
  'Nueva contraseña': 'New password',
  'Usa al menos 8 caracteres': 'Use at least 8 characters',
  'Confirma la contraseña': 'Confirm password',
  'Las contraseñas no coinciden': 'Passwords do not match',
  '¿Cómo encontró la app? (opcional)': 'How did you find the app? (optional)',
  'Actualizar contraseña': 'Update password',
  'Cancelar y cerrar sesión': 'Cancel and sign out',
  'Ingresa con tu cuenta para acceder a las clínicas de tu equipo.': 'Sign in to access your team’s clinics.',
  'Correo electrónico': 'Email',
  'nombre@correo.com': 'name@example.com',
  'Tu contraseña': 'Your password',
  'Mínimo 8 caracteres': 'At least 8 characters',
  'Ingresa un correo válido': 'Enter a valid email',
  'Contraseña': 'Password',
  'Ocultar contraseña': 'Hide password',
  'Mostrar contraseña': 'Show password',
  'Revisa la contraseña (mínimo 8 caracteres al registrarte)': 'Check your password (minimum 8 characters for registration)',
  'Enviar enlace de recuperación': 'Send recovery link',
  'Ingresar': 'Sign in',
  'O ingresa con': 'Or sign in with',
  'Continuar con Google': 'Continue with Google',
  'Volver al ingreso': 'Back to sign in',
  'Ya tengo cuenta': 'I already have an account',
  'Crear una cuenta': 'Create an account',
  'Olvidé mi contraseña': 'Forgot password',
  'Usar mi área de trabajo personal': 'Use my personal workspace',
  'Tengo un código de invitación': 'I have an invitation code',
  'Código de invitación': 'Invitation code',
  'Unirme a una clínica': 'Join a clinic',
  'Nombre de la nueva clínica': 'New clinic name',
  'Crear clínica': 'Create clinic',
  'Volver a verificar acceso': 'Check access again',
  'Cerrar sesión': 'Sign out',
  'El correo o la contraseña no son correctos.': 'Incorrect email or password.',
  'Confirma tu correo electrónico antes de iniciar sesión.': 'Confirm your email before signing in.',
  'Esta cuenta no puede iniciar sesión. Contacta al soporte.': 'This account cannot sign in. Contact support.',
  'Hay demasiados intentos. Espera unos minutos e inténtalo de nuevo.': 'Too many attempts. Wait a few minutes and try again.',
  'La app no está bien conectada con el servidor (clave de acceso inválida). Vuelve a compilar la APK con la clave correcta.': 'The app cannot connect to the server (invalid access key). Rebuild the APK with the correct key.',
  'No se pudo conectar con el servicio. Revisa tu conexión e inténtalo de nuevo.': 'Could not connect to the service. Check your connection and try again.',
  'El servicio de acceso devolvió un error. Inténtalo más tarde.': 'The sign-in service returned an error. Try again later.',
  'No se pudo completar la operación. Verifica los datos y la conexión.': 'Could not complete the operation. Check your details and connection.',
  'Conéctate para gestionar cuentas, clínicas o invitaciones.': 'Connect to manage accounts, clinics or invitations.',
  'No se pudo guardar el acceso para usarlo sin conexión.': 'Could not save access for offline use.',
  'Hay cambios pendientes de sincronizar o revisar. Conéctate antes de cerrar sesión.': 'There are changes pending synchronization or review. Connect before signing out.',
  'Si existe una cuenta con ese correo, recibirás un enlace para cambiar la contraseña.': 'If an account exists for that email, you will receive a password reset link.',
  'Contraseña actualizada.': 'Password updated.',
  'Revisa tu correo para confirmar la cuenta antes de ingresar.': 'Check your email to confirm the account before signing in.',
  'Al usar VetDosis Pro: ': 'When using VetDosis Pro: ',
  'Términos de uso': 'Terms of use',
  'Aviso de privacidad': 'Privacy notice',
};

/// The product's language is explicit. Standalone/test MaterialApp widgets
/// may default to English even though the product defaults to Mexican Spanish.
class UiLanguageScope extends InheritedWidget {
  const UiLanguageScope({
    super.key,
    required this.language,
    required super.child,
  });
  final String language;

  static String of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UiLanguageScope>()?.language ??
      'es';

  @override
  bool updateShouldNotify(UiLanguageScope oldWidget) =>
      language != oldWidget.language;
}

extension UiCopy on BuildContext {
  bool get uiEnglish => UiLanguageScope.of(this) == 'en';
  String ui(String original) => uiEnglish ? _englishUi[original] ?? original : original;
}

class UiLanguageSelector extends StatelessWidget {
  const UiLanguageSelector({super.key, required this.onChanged});
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    runSpacing: 4,
    children: [
      Text(context.ui('Idioma')),
      ChoiceChip(
        label: const Text('Español'),
        selected: !context.uiEnglish,
        onSelected: (_) => onChanged('es'),
      ),
      ChoiceChip(
        label: const Text('English'),
        selected: context.uiEnglish,
        onSelected: (_) => onChanged('en'),
      ),
    ],
  );
}
