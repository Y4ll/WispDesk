/* WispDesk: a window on WinePS4's desktop for a native program (the browser).
 * Speaks the display protocol of wineps4/port/include/ps4_display.h.
 * SPDX-License-Identifier: LGPL-2.1-or-later */
#ifndef WISPDESK_WISP_WINDOW_H
#define WISPDESK_WISP_WINDOW_H
#include <stdint.h>
#include "ps4_display.h"

#define WISP_WINDOW_CAPTION_H 32  /* rows at the top the desktop paints its title bar over */

typedef struct { int fd; int32_t pid; uint64_t id; int width, height; } wisp_window;

/* all return 0, or -1 on failure */
int wisp_window_open(wisp_window *w, const char *socket_path, const char *title,
                     int x, int y, int width, int height);
/* rows [y0, y1) of a whole-window picture (R8G8B8A8, width * height) */
int wisp_window_update(wisp_window *w, const uint32_t *pixels, int y0, int y1);
void wisp_window_close(wisp_window *w);
#endif
