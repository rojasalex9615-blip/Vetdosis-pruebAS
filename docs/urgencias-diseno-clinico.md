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
