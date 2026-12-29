# @orionhealth/malla-medica

Credenciales médicas sobre la malla: credencial profesional firmada
(`credencial.ts`), aval de pares (`aval.ts`), registro profesional y de país
(`registro.ts`, `registro-profesional.ts`, `verificacion-registro.ts`) y el
formato de cable cifrado y firmado que los transporta (`malla.ts`), con sus
tipos (`types.ts`) y la canonización/hash (`canonica.ts`).

## Origen

Este paquete vivía en `cores/edge-mesh` (`src/medico/`). Salió de ahí
(commit `c481736`) porque es dominio OrionHealth, no P2P genérico: el core
solo aporta la malla (`@swal/edge-mesh`, subpaths `./protocol`, `./identity`
y `./types`, publicados en `fec2c48`) y este paquete pone las reglas médicas
encima. Los tipos de mensaje de cable propios (`credencial`, `aval`,
`registro`) viven ahora en `TIPO_MENSAJE_MEDICO` (`src/types.ts`), con los
mismos strings que el core tenía antes de retirarlos.

## Consumo

La app Flutter **no** lo consume todavía: `packages/` es Dart, por eso este
paquete TS vive en `packages-ts/`. Su futuro es un port a Dart con fixtures
de cable compartidos; hoy, si se integra algo, sería la PWA `src-astro`.

## Desarrollo

```bash
pnpm install --offline   # enlace file: a cores/edge-mesh; typescript/vitest del store local
pnpm run build           # tsc → dist/
pnpm test                # vitest run (test/*.test.ts)
```
