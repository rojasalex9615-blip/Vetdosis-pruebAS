/// Etiquetas legibles para las claves técnicas del catálogo avícola.
///
/// Presentación pura: convierte claves de datos (`sin_verificar`,
/// `lados_abiertos_ventilacion_natural`, `kg_por_m2`, `semana_1_a_5`) en
/// texto para personas, conservando unidades, fuente y estado de revisión.
/// No altera campos internos, datos ni fórmulas: solo lo que se muestra.
library;

/// Estado de revisión → etiqueta legible (misma semántica del CSV).
String aviEstado(String estado) => switch (estado) {
  'verificada' => 'Verificada',
  'sin_verificar' => 'Sin verificar',
  'alternativa' => 'Alternativa',
  '' => 'Pendiente',
  _ => aviClave(estado),
};

/// Unidades técnicas → notación legible (el valor y la unidad no cambian).
String aviUnidad(String unidad) => switch (unidad) {
  'kg_por_m2' => 'kg/m²',
  'pollitos_por_m2' => 'pollitos/m²',
  'aves_por_m2' => 'aves/m²',
  'cm_por_ave' => 'cm/ave',
  'mg_por_m3' => 'mg/m³',
  'ppm_(<0.3%)' => 'ppm (<0.3 %)',
  '%_minimo' => '% (mínimo)',
  'ancho/largo_x100' => 'ancho/largo × 100',
  'min_por_semana_o_cada_2_semanas' => 'min por semana o cada 2 semanas',
  'cm2' => 'cm²',
  'C' => '°C',
  'g/ml' => 'g/mL',
  '' => '',
  _ => aviClave(unidad),
};

/// Etapas → texto legible (edades, fases y grupos de referencia).
String aviEtapa(String etapa) => switch (etapa) {
  'dias_1_3' => 'Días 1 a 3',
  'dias_4_6' => 'Días 4 a 6',
  'dias_7_9' => 'Días 7 a 9',
  'dias_10_12' => 'Días 10 a 12',
  'dias_13_15' => 'Días 13 a 15',
  'dias_16_19' => 'Días 16 a 19',
  'dias_21_adelante' => 'Días 21 en adelante',
  'dia_1' => 'Día 1',
  'inicio_primeros_8_12_dias' => 'Inicio (primeros 8 a 12 días)',
  'semana_1_a_5' => 'Semana 1 a 5',
  'desde_semana_5' => 'Desde la semana 5',
  'mes_1' => 'Mes 1',
  'mes_5' => 'Mes 5',
  'mes_12' => 'Mes 12',
  'huevo_1_a_4_semanas' => 'Huevo (1 a 4 semanas)',
  'huevo_6_semanas_a_4_meses' => 'Huevo (6 semanas a 4 meses)',
  'huevo_4_meses_o_mas' => 'Huevo (4 meses o más)',
  'huevo_fresco' => 'Huevo fresco',
  'categoria_A' => 'Categoría A',
  'categoria_B' => 'Categoría B',
  'promedio_ciclo' => 'Promedio del ciclo',
  'preparacion_caseta' => 'Preparación de caseta',
  'calendario' => 'Calendario',
  'clase_peso' => 'Clase de peso',
  'preiniciador' => 'Preiniciador',
  'iniciador' => 'Iniciador',
  'preinicio' => 'Preinicio',
  'inicio' => 'Inicio',
  'crecimiento' => 'Crecimiento',
  'finalizador' => 'Finalizador',
  'engorde' => 'Engorde',
  'engorde_finalizado' => 'Engorde finalizado',
  'crianza' => 'Crianza',
  'crianza_postura' => 'Crianza-postura',
  'desarrollo' => 'Desarrollo',
  'postura' => 'Postura',
  'recepcion' => 'Recepción',
  'transporte_matadero' => 'Transporte a matadero',
  '' => '',
  _ => aviClave(etapa),
};

/// Sistemas (ventilación, alojamiento, cama) → texto legible.
String aviSistema(String sistema) => switch (sistema) {
  'lados_abiertos_ventilacion_natural' => 'Lados abiertos (ventilación natural)',
  'lados_abiertos_presion_positiva' => 'Lados abiertos (presión positiva)',
  'paredes_solidas_ventilacion_cruzada' => 'Paredes sólidas (ventilación cruzada)',
  'paredes_solidas_tunel_nebulizadores' =>
    'Paredes sólidas, túnel con nebulizadores',
  'paredes_solidas_tunel_enfriamiento_evaporativo' =>
    'Paredes sólidas, túnel con enfriamiento evaporativo',
  'intensivo_jaula' => 'Intensivo en jaula',
  'semiintensivo_piso' => 'Semiintensivo en piso',
  'extensivo_pastoreo' => 'Extensivo con pastoreo',
  'jaula_bateria' => 'Jaula en batería',
  'galpon_hasta_12.8m' => 'Galpón hasta 12.8 m',
  'galpon_13_a_15m' => 'Galpón de 13 a 15 m',
  'galpon_16_a_20m' => 'Galpón de 16 a 20 m',
  'galpon_21_a_25m' => 'Galpón de 21 a 25 m',
  'aserrin_seco' => 'Aserrín seco',
  'cascarilla_arroz' => 'Cascarilla de arroz',
  'cascarilla_girasol' => 'Cascarilla de girasol',
  'viruta_madera' => 'Viruta de madera',
  'paja' => 'Paja',
  'piso' => 'Piso',
  'ambos' => 'Ambos',
  'todos' => 'Todos',
  '' => '',
  _ => aviClave(sistema),
};

/// Parámetros técnicos → texto legible (solo presentación).
String aviParametro(String parametro) => switch (parametro) {
  'densidad_maxima_lote' => 'Densidad máxima del lote',
  'cama_cantidad_minima' => 'Cantidad mínima de cama',
  'cama_profundidad_minima' => 'Profundidad mínima de cama',
  'cama_profundidad_promedio' => 'Profundidad promedio de cama',
  'calidad_aire_amoniaco' => 'Amoniaco (calidad del aire)',
  'calidad_aire_co2' => 'Dióxido de carbono (calidad del aire)',
  'calidad_aire_oxigeno' => 'Oxígeno (calidad del aire)',
  'calidad_aire_monoxido_carbono' => 'Monóxido de carbono (calidad del aire)',
  'calidad_aire_polvo_respirable' => 'Polvo respirable (calidad del aire)',
  'calidad_aire_humedad_relativa_guia_aire' =>
    'Humedad relativa (guía de aire)',
  'horas_luz_meta' => 'Horas luz meta',
  'intensidad_luz_a_nivel_comedero' => 'Intensidad de luz a nivel del comedero',
  'aumento_inicial_luz_minimo' => 'Aumento inicial de luz (mínimo)',
  'incremento_luz' => 'Incremento de luz',
  'inicio_estimulo_luz' => 'Inicio del estímulo luminoso',
  'huevos_por_ave_mes' => 'Huevos por ave al mes',
  'huevos_por_ave_por_ano' => 'Huevos por ave al año',
  'parametro_eficiente_huevos_por_ave_periodo' =>
    'Huevos por ave en el periodo (referencia eficiente)',
  'parametro_eficiente_masa_huevo_por_ave_periodo' =>
    'Masa de huevo por ave en el periodo (referencia eficiente)',
  'parametro_eficiente_periodo_puesta' =>
    'Periodo de puesta (referencia eficiente)',
  'parametro_eficiente_peso_corporal_ave' =>
    'Peso corporal del ave (referencia eficiente)',
  'parametro_eficiente_peso_huevo_promedio' =>
    'Peso promedio del huevo (referencia eficiente)',
  'parametro_eficiente_viabilidad' => 'Viabilidad (referencia eficiente)',
  'gravedad_especifica_cascara_buena' =>
    'Gravedad específica de cáscara buena',
  'grosor_cascara_medio' => 'Grosor medio de cáscara',
  'peso_huevo_L_grande' => 'Peso de huevo L (grande)',
  'peso_huevo_M_mediano' => 'Peso de huevo M (mediano)',
  'peso_huevo_S_pequeno' => 'Peso de huevo S (pequeño)',
  'peso_huevo_XL_super_grande' => 'Peso de huevo XL (súper grande)',
  'peso_pollito_100_aves_bascula' => 'Peso de pollito (báscula de 100 aves)',
  'zona_termoneutral' => 'Zona termoneutral',
  'zona_termoneutral_alt_Salvador2017' =>
    'Zona termoneutral (alt. Salvador 2017)',
  'temperatura_corporal_pollito_llegada' =>
    'Temperatura corporal del pollito a la llegada',
  'temperatura_corporal_ave' => 'Temperatura corporal del ave',
  'desinfeccion_cama_formol_antes_llegada' =>
    'Desinfección de cama con formol antes de la llegada',
  'primer_alimento_tras_llegada' => 'Primer alimento tras la llegada',
  'cambio_a_pienso_inicio' => 'Cambio a pienso de inicio',
  'cambio_a_pienso_engorde' => 'Cambio a pienso de engorde',
  'cambio_a_pienso_final' => 'Cambio a pienso final',
  'crisis_18_35_semanas' => 'Crisis de 18 a 35 semanas',
  'espacio_por_ave_alternativa' => 'Espacio por ave (alternativa)',
  'etapa_dias_post_nacimiento' => 'Etapa (días posnacimiento)',
  'bebedero_lineal' => 'Bebedero lineal',
  'comedero_lineal' => 'Comedero lineal',
  'lineas_alimentacion' => 'Líneas de alimentación',
  'altura_camara_aire' => 'Altura de cámara de aire',
  'camara_aire_fraccion_del_huevo' => 'Cámara de aire (fracción del huevo)',
  'camara_aire_maxima' => 'Cámara de aire (máxima)',
  'humedad_relativa_caseta' => 'Humedad relativa de la caseta',
  'proteina_cruda_dieta' => 'Proteína cruda de la dieta',
  'reduccion_temperatura_por_semana' => 'Reducción de temperatura por semana',
  'indice_forma' => 'Índice de forma',
  '' => '',
  _ => aviClave(parametro),
};

/// Rango desde valores numéricos opcionales (p. ej. `AviReference`);
/// sin valores devuelve [respaldo] sin inventar nada.
String aviRangoNum({
  num? min,
  num? max,
  required String unidad,
  String respaldo = '',
}) {
  if (min == null && max == null) return respaldo;
  String formato(num v) => v == v.roundToDouble() ? v.toInt().toString() : '$v';
  return aviRango(
    min: min == null ? '' : formato(min),
    max: max == null ? '' : formato(max),
    unidad: unidad,
  );
}

/// Clase de peso del huevo (S/M/L/XL) → etiqueta corta legible para el
/// resultado de «Clasificar» en Postura (no cambia la clase, solo el texto).
String aviClaseHuevo(String parametro) => switch (parametro) {
  'peso_huevo_S_pequeno' => 'S (pequeño)',
  'peso_huevo_M_mediano' => 'M (mediano)',
  'peso_huevo_L_grande' => 'L (grande)',
  'peso_huevo_XL_super_grande' => 'XL (súper grande)',
  _ => aviParametro(parametro),
};

/// Un clavo de resguardo: si llega una clave sin mapa, se humaniza
/// (guion bajo por espacio, sin acentos inventados) para no mostrar
/// claves crudas, sin afirmar un término que no está verificado.
String aviClave(String clave) {
  if (clave.isEmpty) return '';
  final texto = clave.replaceAll('_', ' ').trim();
  if (texto.isEmpty) return clave;
  return texto[0].toUpperCase() + texto.substring(1);
}

/// Rango legible con unidad presentable: «50–60 pollitos/m²», «≥ 19.6 %».
/// El contenido numérico y la unidad de origen NO cambian.
String aviRango({
  required String min,
  required String max,
  required String unidad,
}) {
  final unidadLegible = aviUnidad(unidad);
  if (max.isEmpty) return '≥ $min $unidadLegible';
  if (min == max) return '$min $unidadLegible';
  return '$min–$max $unidadLegible';
}
