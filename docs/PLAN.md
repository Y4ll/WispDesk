# Plan: OrbisWeb como ventana del escritorio de WinePS4

## Estado
Hecho: repositorio unificado y `bridge/` (cliente de ventana, probado solo en PC con un receptor simulado).
Lo demás de la integración falta (ver las fases); el navegador recortado ya compila por separado.

## Navegador recortado (2026-12-31)
Compila y empaqueta en GitHub Actions (`app.yml`), publicado en la release `navegador`:
`OrbisWeb-v00.01.pkg` (432 MB). Sin vídeo/Web Audio, JIT, WebGL, WebGPU ni GPU. Imagen en memoria:
interfaz 93,7 + web 81,7 + red 82,5 = 257,9 MiB. **No probado en consola todavía.** Sigue a pantalla
completa; la ventana dentro de WinePS4 no está integrada.

## Fases
1. **Sonda de memoria (primero, porque puede tumbar el proyecto).** Arrancar desde WinePS4 tres procesos con
   imágenes del tamaño de OrbisWeb (UI, red y web: unos 99-122 MiB cada una en v00.05) y medir la memoria
   libre con Steam o un juego abierto. OrbisWeb usa 3 de los 7 procesos de la app.
2. **Ventana de prueba.** Un programa nativo que use `bridge/` para pintar un patrón en el escritorio.
   Pendiente de comprobar: que el escritorio acepte una ventana que wineserver no conoce (orden y foco).
3. **Entrada.** Hoy el escritorio manda ratón y teclado a wineserver, no al programa dueño de la ventana.
   Hay que añadir un canal escritorio -> navegador (puntero, teclas, texto, cerrar, minimizar) y tratar
   aparte la barra de título, que hoy envía `SC_*` a wineserver.
4. **OrbisWeb sin pantalla propia.** Sustituir en `orbisweb/app/src/ui/shell/` la salida de vídeo y el mando
   por `bridge/` y el canal de entrada. Dibujo por CPU: la GPU admite un programa a la vez.
5. **Arranque y paquete.** Icono en el escritorio, binarios `wisp-*.bin` y datos en el PKG de WinePS4,
   rutas `/app0/wisp` y audio (ambos proyectos abren la salida de sonido).

## Riesgos
- Memoria y límite de 7 procesos.
- Copiar fotogramas por el socket puede ir lento a pantalla completa; el protocolo ya tiene memoria
  compartida (`PS4_DISPLAY_FRAME_SHM`) como mejora.

## Licencias
OrbisWeb es GPL-2.0-or-later y WinePS4 LGPL-2.1. Un binario combinado se distribuye bajo la GPL.
Se conservan las licencias y créditos originales de cada carpeta.

## Sonda de memoria (`memprobe/`)
GitHub Actions compila `WispDesk-MemProbe.pkg`. Se instala con GoldHEN y se abre: muestra una notificación
y escribe `/data/WispDesk/memprobe.log`. Arranca sola, sin WinePS4 cargado: si falla, la fusión no cabe tal
como está; si pasa, todavía hay que medir con el escritorio y un programa abiertos.

### Resultados
- 2026-12-30, pool por defecto (448 MiB), sin escritorio: 3 de 3 procesos, 103 MiB libres. Con el
  escritorio (unos 88 MiB según `wineps4/NOTES.md`) quedarían unos 15 MiB (estimado).
- Siguiente: `WispDesk-Mem512/640/768.pkg` piden un pool mayor y simulan escritorio, navegador y un programa.
  OrbisWeb v00.19 pidió 1 GiB y no arrancó (`orbisweb/docs/DESIGN.md`); no probó valores menores.
- 2026-12-30, medido en consola con escritorio simulado (88 MiB):
  - 448 (sin pedir nada): 3 de 4 procesos; el programa de 100 MiB no arranca; 15 MiB libres.
  - 464, 512, 640 y 768: la app se cierra al abrir (CE-34878-0). Pedir pool con `_sceKernelMemParam`, tal como
    lo hace la sonda, no funciona en esta consola.
