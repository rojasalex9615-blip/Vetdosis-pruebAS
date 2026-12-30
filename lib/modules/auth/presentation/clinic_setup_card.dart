import '../../../core/widgets/brand_progress.dart';
import 'package:flutter/material.dart';
import '../../../vet_ui/vet_components.dart';
import '../domain/clinic_setup.dart';
import '../domain/personal_profile.dart';

class ClinicSetupCard extends StatefulWidget {
  const ClinicSetupCard({
    super.key,
    required this.userId,
    required this.setup,
    required this.busy,
    required this.submit,
  });
  final String userId;
  final ClinicSetup setup;
  final bool busy;
  final Future<void> Function(
    ClinicDetails,
    PersonalProfile,
    void Function(List<String>),
  )
  submit;
  @override
  State<ClinicSetupCard> createState() => _ClinicSetupCardState();
}

class _ClinicSetupCardState extends State<ClinicSetupCard>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final form = GlobalKey<FormState>();
  final clinic = TextEditingController(),
      name = TextEditingController(),
      city = TextEditingController(),
      phone = TextEditingController();
  final areas = <String>{};
  bool choosing = false, admin = true, failed = false, created = false;
  bool skipProfile = false;
  PersonalProfile? profile;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final saved = await widget.setup.profiles.read(widget.userId);
      if (!mounted) return;
      profile = saved ?? PersonalProfile(userId: widget.userId);
      name.text = profile!.displayName.isEmpty
          ? widget.setup.accountName() ?? ''
          : profile!.displayName;
      setState(() {});
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  void dispose() {
    for (final field in [clinic, name, city, phone]) {
      field.dispose();
    }
    super.dispose();
  }

  String get number => phone.text.replaceAll(RegExp(r'[\s()-]'), '');
  String? validatePhone(String? raw) {
    if (phone.text.trim().isEmpty) return null;
    if (RegExp(r'^\d{10}$').hasMatch(number) ||
        RegExp(r'^\+(?:52\d{10}|(?!52)[1-9]\d{7,14})$').hasMatch(number)) {
      return null;
    }
    return 'Usa 10 dígitos de México o incluye + y código de país';
  }

  Future<void> finish() async {
    final messenger = ScaffoldMessenger.of(context);
    await widget.submit(
      (
        clinic: clinic.text.trim(),
        name: name.text.trim(),
        city: city.text.trim(),
        whatsapp: number.isEmpty || number.startsWith('+')
            ? number
            : '+52$number',
        areas: {...areas},
        admin: !areas.contains('production') || admin,
      ),
      profile!,
      (pending) {
        if (!mounted) return;
        setState(() => created = true);
        messenger.showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 9),
            content: Text(
              pending.isEmpty
                  ? 'Clínica creada. Puedes cambiar las áreas desde Ajustes.'
                  : 'Clínica creada. Quedó pendiente guardar: ${pending.join(', ')}.',
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final busy = widget.busy || created;
    return VetCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            choosing
                ? 'Paso 2 de 2 · Áreas de trabajo'
                : 'Paso 1 de 2 · Tu clínica',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          BrandProgressBar(value: choosing ? 1 : 0.5),
          const SizedBox(height: 16),
          Text(
            choosing
                ? '¿Qué áreas atiendes en ${clinic.text.trim()}?'
                : '¿Cómo se llama tu veterinaria?',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          if (!choosing) ...[
            Form(
              key: form,
              child: Column(
                children: [
                  TextFormField(
                    controller: clinic,
                    enabled: !busy,
                    maxLength: 120,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Nombre de la nueva clínica',
                    ),
                    validator: (v) => v!.trim().length < 2
                        ? 'Escribe al menos dos caracteres'
                        : null,
                  ),
                  if (failed) ...[
                    const Text(
                      'No pudimos leer tu perfil. Reintenta para conservar tus datos.',
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() => failed = false);
                        load();
                      },
                      child: const Text('Reintentar'),
                    ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => setState(() {
                              profile = PersonalProfile(userId: widget.userId);
                              failed = false;
                              skipProfile = true;
                            }),
                      child: const Text('Completar mi perfil después'),
                    ),
                  ] else if (skipProfile)
                    const Text('Podrás agregar tu nombre desde Mi perfil.')
                  else if (profile == null)
                    const PawProgress()
                  else
                    TextFormField(
                      controller: name,
                      enabled: !busy,
                      maxLength: 120,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Tu nombre',
                        helperText: 'Tu equipo verá este nombre en tu perfil.',
                        helperMaxLines: 3,
                      ),
                      validator: (v) =>
                          v!.trim().isEmpty ? 'Escribe tu nombre' : null,
                    ),
                  const SizedBox(height: 16),
                  const Text(
                    'Los datos opcionales aparecerán en el membrete de nuevos documentos. No se enviarán mensajes.',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: city,
                    enabled: !busy,
                    maxLength: 100,
                    decoration: const InputDecoration(
                      labelText: 'Ciudad (opcional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: phone,
                    enabled: !busy,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'WhatsApp (opcional)',
                      hintText: '+52 33 1234 5678',
                      errorMaxLines: 3,
                    ),
                    validator: validatePhone,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: busy || profile == null
                  ? null
                  : () {
                      if (form.currentState!.validate()) {
                        FocusScope.of(context).unfocus();
                        setState(() => choosing = true);
                      }
                    },
              child: const Text('Continuar'),
            ),
          ] else ...[
            const Text(
              'Elige al menos un área. En esta versión la selección puede quedar solo en este dispositivo. Puedes cambiarla en Ajustes.',
            ),
            for (final (id, label) in [
              ('small', 'Pequeñas especies'),
              ('production', 'Producción'),
              ('exotic', 'Exóticos y silvestres'),
            ])
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(label),
                value: areas.contains(id),
                onChanged: busy
                    ? null
                    : (v) => setState(() {
                        if (v == true) {
                          areas.add(id);
                        } else {
                          areas.remove(id);
                        }
                      }),
              ),
            if (areas.contains('production'))
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Incluir administración clínica en producción',
                ),
                value: admin,
                onChanged: busy ? null : (v) => setState(() => admin = v!),
              ),
            FilledButton(
              onPressed: busy || areas.isEmpty ? null : finish,
              child: Text(created ? 'Clínica creada' : 'Crear clínica'),
            ),
            TextButton(
              onPressed: busy ? null : () => setState(() => choosing = false),
              child: const Text('Editar datos'),
            ),
          ],
        ],
      ),
    );
  }
}
