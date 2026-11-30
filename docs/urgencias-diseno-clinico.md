# Urgencias y cuidados críticos — diseño inicial

Estado: diseño, no protocolo clínico validado. Base: candidata anestesia 857a984.

## Fuentes contrastadas parcialmente
- Torrente y Bosch, Medicina de urgencia en pequeños animales, tomo II, capítulo 4, pp. impresas 107–108, 123, 134: evaluación primaria ABCD, estabilización, evaluación secundaria y monitorización en politrauma. Escala de conciencia A/D/E/C (alerta, deprimido, estuporoso, coma). El tomo I no está disponible en esta revisión.
- Natalia Valderrama Falla, Protocolos médicos en primeros auxilios y RCP en la Clínica Veterinaria Punto Vet, 2023, pp. impresas 35–36: prioridad SET-MAT I–V, seguimiento y parámetros hemodinámicos; conciencia A/S/D/N (alerta, sonido, tacto, ninguna respuesta). Trabajo de grado, no guía universal.

## Flujo propuesto
1. Ingreso: paciente, especie, motivo, hora, peso registrado, prioridad elegida por profesional con escala identificada.
2. Evaluación primaria: vía aérea, respiración, circulación, estado neurológico; exposición como campo adicional de diseño, no atribuido a las fuentes anteriores.
3. Estabilización: registrar intervenciones y respuesta, sin prescripción automática.
4. Evaluación secundaria por sistemas.
5. Monitorización: reutilizar constantes clínicas, conservar hora observada y registrada, autor, unidad y procedencia; tendencias sin clasificación automática.
6. Disposición: hospitalización, traslado, alta u otro desenlace registrado por profesional.

## Integración y límites
Reutilizar ClinicalRepository, peso persistido y validación vigente, dosis, CRI, fluidoterapia, biblioteca de referencias y permisos explícitos. No duplicar observaciones ni catálogos. Separar escalas por identificador y versión; no convertir automáticamente A/D/E/C a A/S/D/N. Valores ausentes no equivalen a normalidad. No incorporar dosis, umbrales ni algoritmos RCP hasta contrastar páginas originales y guía RECOVER vigente. Mantener historial y correcciones auditables; no ampliar permisos ni desplegar Supabase desde esta rama sin pruebas específicas. Primero modelo de dominio y pruebas; después interfaz y persistencia.

## Extensión multiespecie
- CUAS, Manual de supervivencia veterinario clínico, PDF pp. 2–5: índice, exploración, hidratación y conciencia; revisión parcial visual. No importar tablas sin contraste individual.
- Solanes-Vilanova, Torres-Lopez y Dominguez, Manejo de urgencias y cuidados intensivos en reptiles, Clin Vet Peq Anim 2026;46(2):99–109, pp. 99–102 y tabla 1 p. 101: evaluación ambiental, temperatura corporal y ambiental, humedad, UVB, dieta, observación previa a manipulación, método de medición y tendencias. Cabecera p. 99 discordante con cita y p. 101; verificar edición. No extrapolar RCP de mamíferos.
- Tema 18 Urgencias en mamíferos exóticos, apuntes Wuolah, PDF pp. 2–6: shock, transfusión, fluidos y RCP; fuente auxiliar, no protocolo. Fórmula p. 5 presenta discordancia L/mL; no importar.
- Pendientes de auditoría: manuales de anestesia, textos de exóticos y toxicología previamente aportados. Aves, equinos y producción: estructura disponible sin protocolos extrapolados.

## Modelo inicial
Eventos de ingreso, evaluación, intervención, reevaluación y disposición; referencia a observaciones clínicas existentes, no duplicación de valores. Identificador de episodio, caso y especie; autor y tiempo de observación/captura. Escala y código de prioridad explícitos, sin clasificación automática. Persistencia y permisos pendientes; el servidor deberá asignar autor y hora de registro.
