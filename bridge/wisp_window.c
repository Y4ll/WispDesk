/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "wisp_window.h"
#include <errno.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

#ifndef MSG_NOSIGNAL
#define MSG_NOSIGNAL 0
#endif

static int send_all(int fd, const void *data, size_t size)
{
    const char *p = data;
    while (size) {
        ssize_t n = send(fd, p, size, MSG_NOSIGNAL);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return -1;
        p += n, size -= (size_t)n;
    }
    return 0;
}

static int send_msg(wisp_window *w, struct ps4_display_header *h, uint32_t type,
                    const void *data, size_t size)
{
    h->type = type;
    h->size = (uint32_t)(sizeof *h + size);
    h->hwnd = w->id;
    h->pid = w->pid;
    if (send_all(w->fd, h, sizeof *h)) return -1;
    return size ? send_all(w->fd, data, size) : 0;
}

static int connect_desktop(const char *path)
{
    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0) return -1;
    size_t n = strlen(path);
#ifdef __linux__ /* the PC test */
    struct sockaddr_un a = { .sun_family = AF_UNIX };
    char *dst = a.sun_path;
#else /* PS4 (FreeBSD): a length byte first, as in winwindows.cpp */
    struct { uint8_t len, family; char path[104]; } a = { .len = sizeof a, .family = AF_UNIX };
    char *dst = a.path;
#endif
    if (n >= 104) { close(fd); return -1; }
    memcpy(dst, path, n + 1);
    if (connect(fd, (const struct sockaddr *)&a, sizeof a)) { close(fd); return -1; }
    return fd;
}

int wisp_window_open(wisp_window *w, const char *socket_path, const char *title,
                     int x, int y, int width, int height)
{
    struct ps4_display_header h;
    if (width <= 0 || width > PS4_DISPLAY_WIDTH || height <= WISP_WINDOW_CAPTION_H ||
        height > PS4_DISPLAY_HEIGHT) return -1;
    w->fd = connect_desktop(socket_path);
    if (w->fd < 0) return -1;
    w->pid = (int32_t)getpid();
    /* above any 32-bit Windows HWND */
    w->id = 0x5749535000000000ull | (uint32_t)w->pid;
    w->width = width, w->height = height;

    memset(&h, 0, sizeof h);
    if (send_msg(w, &h, PS4_DISPLAY_HELLO, NULL, 0)) goto fail;

    h.flags = PS4_WINDOW_VISIBLE | PS4_WINDOW_CAPTION;
    h.left = x, h.top = y, h.right = x + width, h.bottom = y + height;
    h.width = width, h.height = height;
    h.client_left = x, h.client_top = y + WISP_WINDOW_CAPTION_H;
    h.client_right = x + width, h.client_bottom = y + height;
    h.caption_left = x, h.caption_top = y;
    h.caption_right = x + width, h.caption_bottom = y + WISP_WINDOW_CAPTION_H;
    if (send_msg(w, &h, PS4_DISPLAY_WINDOW, NULL, 0)) goto fail;

    memset(&h, 0, sizeof h);
    if (send_msg(w, &h, PS4_DISPLAY_TITLE, title, strlen(title))) goto fail;
    return 0;
fail:
    wisp_window_close(w);
    return -1;
}

int wisp_window_update(wisp_window *w, const uint32_t *pixels, int y0, int y1)
{
    struct ps4_display_header h;
    if (w->fd < 0) return -1;
    if (y0 < 0) y0 = 0;
    if (y1 > w->height) y1 = w->height;
    if (y1 <= y0) return 0;
    memset(&h, 0, sizeof h);
    h.flags = PS4_PIXELS_RGBA;
    h.left = 0, h.top = y0, h.right = w->width, h.bottom = y1;
    h.width = w->width, h.height = w->height;
    return send_msg(w, &h, PS4_DISPLAY_PIXELS, pixels + (size_t)y0 * w->width,
                    (size_t)(y1 - y0) * w->width * 4);
}

void wisp_window_close(wisp_window *w)
{
    struct ps4_display_header h;
    if (w->fd < 0) return;
    memset(&h, 0, sizeof h);
    send_msg(w, &h, PS4_DISPLAY_DESTROY, NULL, 0);
    close(w->fd);
    w->fd = -1;
}
