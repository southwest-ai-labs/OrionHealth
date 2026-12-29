# ADR-ORION-003: Niveles de Modelos LLM Locales por RAM y Cumplimiento HAI-DEF

- **Estado:** Borrador propuesto — 2026-12-29
- **Ámbito:** `apps/OrionHealth` (Flutter `lib/features/local_agent/` y Web PWA `src-astro/`) + puente desktop/WSL `xavier` (`orion-health-local-bridge`)
- **Complementa a:** `docs/architecture/ADR-ORION-002-agentic-safety.md`

## Contexto

`ADR-ORION-002` fija que la Capa 2 de OrionHealth (`aiOptIn: false` por defecto) ejecuta síntesis generativa 100 % local, subordinada al cortocircuito determinista `evaluateRedFlags()` (Capa 1) y a la verificación *fail-closed* de `verifyCitations()` (`CitationGate`), con cero envío de PHI a nube.

Con la disponibilidad de modelos on-device sobre **LiteRT-LM** (ya soportado vía `flutter_gemma: ^0.13.6` y la interfaz `LlmAdapter`), aparecen dos familias con requisitos de hardware y licencia incompatibles entre sí:

1. **Gemma 4 E2B** (~2.58 GB en `.litertlm`, <1.5 GB de RAM en uso, licencia **Apache 2.0**): corre en teléfonos de gama media (4–8 GB de RAM) sin restricciones regulatorias adicionales de distribución.
2. **MedGemma 2 E4B** (`google/medgemma-2-E4B-it`, lanzado el 3 de diciembre de 2026, ~8B parámetros totales / 4.5B efectivos, ~4.7 GB en build oficial `.litertlm` INT4 de precisión mixta, licencia **HAI-DEF Terms of Use**): aporta comprensión multimodal de imágenes médicas 2D, notas FHIR/EHR, audio clínico (≤30 s a 16 kHz) y ventana de 128K, pero exige **12 GB+ de RAM** en móvil e impone cláusulas contractuales y regulatorias obligatorias.

**Med-Gemini** queda formalmente descartado: es una familia cerrada de investigación sin pesos descargables ni API local.

Imponer un único modelo médico pesado degradaría la estabilidad (OOM y *thermal throttling*) en la mayoría de teléfonos Android en Colombia y LATAM (4–8 GB de RAM) y contaminaría el binario base con obligaciones de redistribución HAI-DEF para usuarios que nunca activan la Capa 2.

## Decisión arquitectónica

Adoptar una **arquitectura escalonada en 4 niveles (Tiers 0–3)** determinada por la RAM física disponible, la plataforma y el consentimiento explícito del usuario, manteniendo la Capa 1 determinista como núcleo invariante.

### Matriz de niveles de inferencia local

| Tier | Dispositivo / RAM mínima | Motor / Modelo | Peso descarga | Licencia | Rol en Capa 2 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Tier 0** | Cualquier dispositivo (por defecto) | Sin LLM (Capa 1 determinista + `GOS` + `_offlineFallback()`) | 0 MB | Propia / abierta | Banderas rojas, analítica longitudinal, balance energético y tarjetas extractivas. |
| **Tier 1** | Móvil **6–8 GB RAM** (o ≤8 GB libre limitado) | **Gemma 4 E2B** (`.litertlm`) — opcional avanzado: **MedGemma 1.5 4B** cuantizado (solo 8 GB+ RAM) | ~2.58 GB (`E2B`) / ~2.8 GB (`1.5 4B`) | **Apache 2.0** (`Gemma 4`) / **HAI-DEF** (`MedGemma`) | Resúmenes anti-nocebo y redacción de preguntas de consulta sobre bloques RAG locales. |
| **Tier 2** | Móvil **12 GB+ RAM** (gama alta) | **MedGemma 2 E4B** (`.litertlm`, INT4 mixto oficial) | ~4.7 GB | **HAI-DEF Terms of Use** | Síntesis clínica-nutricional local, lectura de PDFs de laboratorio, notas FHIR/EHR y contexto multimodal 100 % offline. |
| **Tier 3** | Desktop / WSL (`localhost` vía `xavier` + Ollama) | **MedGemma 2 E4B** o **MedGemma 2 26B MoE** (4-bit, 18–19 GB VRAM/RAM) | ~5 GB / ~19 GB | **HAI-DEF Terms of Use** | Análisis profundo local sin restricciones de batería ni RAM móvil; sincronización E2EE local-first. |

### Reglas de selección, descarga y ejecución en `local_agent`

1. **Cero pesos empaquetados en el instalador:** Ni el APK/AAB ni el IPA de OrionHealth incluirán pesos de Gemma ni de MedGemma. Todo modelo se gestiona bajo demanda mediante `LlmAdapter.installModel(modelId, url)` y `LocalModelDescriptor`.
2. **Detección de hardware y compuertas previas a descarga:**
   - **RAM física:** `MedGemma 2 E4B` solo se habilita como opción recomendada en dispositivos con **≥12 GB de RAM**; en dispositivos de 6–8 GB se ofrece **Gemma 4 E2B** por defecto (bloqueando la instalación de `MedGemma 2 E4B` para evitar cierres por OOM).
   - **Almacenamiento y red:** exigir al menos **1.5× el tamaño del paquete** libre en disco (~7 GB libres para `MedGemma 2 E4B`) y descarga restringida a **Wi-Fi** por defecto con soporte de cancelación (`cancelDownload`) y desinstalación completa (`uninstallModel`).
3. **Invariantes de seguridad (`ADR-ORION-002`):**
   - `GemmaLlmService.generate()` ejecuta `evaluateRedFlags(prompt)` antes de inicializar o invocar cualquier modelo de Tier 1–3.
   - Toda salida generada por `Gemma 4 E2B` o `MedGemma 2 E4B` pasa obligatoriamente por `verifyCitations(response, contextDocs)`. Si falla cualquier cifra, unidad o denominador, degrada en modo *fail-closed* a `_offlineFallback()`.
   - Ante error de memoria, sobrecalentamiento o modelo no disponible, el sistema degrada silenciosamente a **Tier 0** y **nunca** redirige PHI a un endpoint en la nube.
4. **Extensión de metadatos en `LocalModelDescriptor`:** cada descriptor declara `tier`, `minRamMb`, `estimatedFootprintMb`, `requiredDiskMb`, `licenseType` (`apache2` vs `haiDef`), `requiresTermsAcceptance`, `termsUrl` y `sha256` para verificación de integridad post-descarga.

## Requisitos obligatorios de cumplimiento HAI-DEF

Aplica a cualquier descarga o ejecución de **MedGemma 2 E4B**, **MedGemma 1.5 4B** o **MedGemma 2 26B MoE** (no aplica a Tier 0 ni a `Gemma 4 E2B` bajo Apache 2.0):

1. **Separación de licencias y flujo *opt-in* explícito:**
   - Antes de iniciar `installModel()` para un modelo con `licenseType == haiDef`, la UI debe mostrar un diálogo bloqueante con: (a) enlace o copia legible de los [Términos de Uso de HAI-DEF](https://developers.google.com/health-ai-developer-foundations/terms), (b) aviso de que el modelo **no es un dispositivo médico aprobado** ni reemplaza criterio clínico, y (c) aceptación explícita registrada localmente con marca de tiempo y versión del acuerdo.
2. **Cláusulas obligatorias en los Términos de Servicio de OrionHealth (Sección 3.1 y 3.2 HAI-DEF):**
   - Si OrionHealth distribuye o espeja pesos/derivados (por ejemplo vía CDN propio), los Términos de Servicio de OrionHealth deben incorporar las restricciones de uso de la Sección 3.2 como obligación exigible al usuario final, incluir copia del acuerdo HAI-DEF y documentar cualquier modificación realizada a los pesos.
   - Mientras no exista un acuerdo de redistribución propio revisado legalmente, preferir la descarga directa *opt-in* controlada por el usuario desde origen autorizado tras aceptación de HAI-DEF.
3. **Límite regulatorio (INVIMA / FDA / EMA):**
   - Prohibido posicionar, etiquetar o comercializar OrionHealth o sus módulos con MedGemma como herramienta de diagnóstico, triaje clínico certificado o prescripción terapéutica.
   - Mantener estrictamente la frontera de **no fabricante de dispositivo médico** (Sección 3.2): ningún flujo de UI, prompt o documentación puede sugerir respaldo clínico de Google ni delegar decisiones médicas al modelo.
   - SWAL / OrionHealth asume la responsabilidad operativa y las obligaciones de indemnización (Sección 4.5), mitigadas técnicamente manteniendo a MedGemma confinado a Capa 2 (organización de evidencia, resúmenes anti-nocebo y preparación de consulta).

## Consecuencias

### Positivas
- **Accesibilidad universal:** cualquier usuario en Colombia o LATAM usa OrionHealth al 100 % offline desde el primer minuto (Tier 0) sin descargas masivas.
- **Cero fricción legal por defecto:** los usuarios de Tier 0 y Tier 1 (`Gemma 4 E2B`) no requieren aceptar HAI-DEF.
- **Ruta limpia a IA médica local de última generación:** teléfonos de 12 GB+ RAM y equipos desktop/WSL aprovechan `MedGemma 2 E4B` (y `26B MoE` en Ollama) sin alterar el contrato de seguridad de `ADR-ORION-002`.

### Riesgos y mitigaciones
- **OOM o degradación térmica en móviles cercanos al umbral de 12 GB:** mitigar midiendo RAM disponible al arranque de sesión, limitando el contexto activo en móvil (ventana acotada sobre bloques RAG en lugar de 128K completos) y degradando automáticamente a Tier 0 ante fallo.
- **Alucinación clínica plausible ("autoridad médica" de MedGemma):** el tono clínico de MedGemma puede sonar más convincente que un modelo general; `CitationGate` (*fail-closed* sobre cifras y unidades) y el *system prompt* anti-diagnóstico siguen siendo obligatorios sin excepciones.

## Criterios de verificación para pasar a estado Aprobado

1. Extender `LocalModelDescriptor` con `minRamMb`, `estimatedFootprintMb`, `requiredDiskMb`, `tier`, `licenseType`, `requiresTermsAcceptance`, `termsUrl` y `sha256`.
2. Implementar `LocalModelPolicy` por RAM en `local_agent` con pruebas unitarias para umbrales `<6 GB`, `6–11 GB` y `≥12 GB`.
3. Implementar `HaiDefConsentGate` y reforzar `GemmaLlmService` con degradación *fail-closed* ante falta de consentimiento HAI-DEF o RAM insuficiente.
4. Añadir compuerta de aceptación HAI-DEF en UI (`LlmSettingsPage` / `LlmSettingsCubit`) antes de `installModel()` para modelos `haiDef`.
5. Validar un set de pruebas *golden* de `CitationGate` + `RedFlagRouter` corriendo contra **MedGemma 2 E4B** en Ollama local antes de habilitar la descarga móvil en producción.
