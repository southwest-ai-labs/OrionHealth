# ADR-ORION-002: Estándar Único Agéntico Seguro (Enmienda a `orion-design-addendum-2026-10-21.md`)

- **Estado:** Aprobado para implementación (Fases 0–2) — 2026-12-24
- **Ámbito:** `apps/OrionHealth` (Flutter `lib/` y Web PWA `src-astro/`) + backend ciego `cores/swal-edge`
- **Enmienda a:** `docs/private/pi-waves/orion-design-addendum-2026-10-21.md`

## Decisión arquitectónica

Unificar Flutter y Web PWA bajo una arquitectura **100% agéntica, determinista por defecto (L0 sin IA), local-first y fail-closed**:

### Capa 0 — Bóveda E2EE en memoria (cero PHI en nube/logs)
- **Web (`src-astro/`):** WebAuthn PRF + IndexedDB cifrada + `SwalEdgeClient` ciego sobre `cores/swal-edge` (R2 con padding potencia-de-2, señalización `/v1/sig/y/{rid}` autenticada con ML-DSA-65 + HMAC-SHA256).
- **Flutter (`lib/`):** Isar cifrado con `EncryptionService` obligatorio (sin fallback en texto plano, Argon2id en isolate, borrado de `_healthKeyCache` en logout).
- Ningún endpoint de Workers AI, backend ni log recibe PHI.

### Capa 1 — Orquestador Agéntico Determinista (L0, siempre activo, sin LLM)
1. **Router de Triaje de Banderas Rojas:** evalúa reglas deterministas sobre `MedicalCode.redFlags` y umbrales de signos vitales (`alerts.ts`). Ante bandera roja, cortocircuita cualquier síntesis generativa, muestra alerta inmediata de derivación a urgencias y (si está autorizado) emite alerta cifrada al acudiente.
2. **Motor de Analítica Longitudinal Local:** calcula tendencias de vitales, adherencia de medicación y correlaciones temporales 100% en memoria sobre la bóveda descifrada (cero red).
3. **Recuperador de Evidencia No Patrocinada:** opera sobre corpus verificado respetando `excluded_funding: ["industry"]`, `text_policy` (`metadata_only` / `abstract` / `fulltext`) y prohibición estricta de parafrasear fuentes `cc-by-nd` o `copyright`.
4. **Constructor Anti-Nocebo y Preparador de Consulta:** tarjetas estructuradas con datos longitudinales del usuario, evidencia basal/regresión espontánea citada textualmente y preguntas concretas para el médico tratante.

### Capa 2 — Síntesis LLM On-Device Opt-In (L2, `aiOptIn: false` por defecto) + `CitationGate` Fail-Closed
- Solo redacta sobre bloques ya recuperados por Capa 1, usando Gemma local / Ollama `localhost` (eliminando `allowCloud` para PHI en `gemma_llm_service.dart`) o Prompt API / WebGPU en Web.
- **`CitationGate` unificado (TS + Dart con golden fixture compartido):** valida toda afirmación numérica (dosis, denominadores compuestos `mg/kg/day` vs `mg/kg/h`, concentraciones `mg/dL` vs `mg/L`, prevalencias, tasas de regresión espontánea, plazos) contra el corpus literal recuperado. Ante cualquier discrepancia, bloquea la salida generativa y degrada a tarjetas extractivas con fuente y enlace offline.
