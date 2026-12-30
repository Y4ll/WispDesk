/* A stand-in for the desktop: checks every message the client sends. */
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <unistd.h>
#include "../wisp_window.h"

static void get(int fd, void *p, size_t n)
{
    while (n) { ssize_t r = read(fd, p, n); assert(r > 0); p = (char *)p + r, n -= r; }
}

static struct ps4_display_header next(int fd, uint32_t type, void *data, size_t size)
{
    struct ps4_display_header h;
    get(fd, &h, sizeof h);
    assert(h.type == type && h.size == sizeof h + size);
    if (size) get(fd, data, size);
    return h;
}

int main(void)
{
    enum { W = 640, H = 360 };
    static uint32_t frame[W * H], got[W * H];
    struct sockaddr_un a = { .sun_family = AF_UNIX };
    snprintf(a.sun_path, sizeof a.sun_path, "/tmp/wispdesk-test-%d", (int)getpid());
    int server = socket(AF_UNIX, SOCK_STREAM, 0);
    assert(!bind(server, (void *)&a, sizeof a) && !listen(server, 1));
    for (int i = 0; i < W * H; i++) frame[i] = (uint32_t)i * 2654435761u;

    pid_t child = fork();
    if (!child) {
        wisp_window w;
        if (wisp_window_open(&w, a.sun_path, "OrbisWeb", 100, 50, W, H)) _exit(1);
        if (wisp_window_update(&w, frame, -5, H + 5)) _exit(2);
        if (wisp_window_update(&w, frame, 10, 20)) _exit(3);
        if (wisp_window_update(&w, frame, 20, 20)) _exit(4); /* nothing sent */
        wisp_window_close(&w);
        _exit(0);
    }
    int fd = accept(server, NULL, NULL);
    char title[8];
    next(fd, PS4_DISPLAY_HELLO, NULL, 0);
    struct ps4_display_header h = next(fd, PS4_DISPLAY_WINDOW, NULL, 0);
    assert(h.right - h.left == W && h.caption_bottom == 50 + WISP_WINDOW_CAPTION_H);
    next(fd, PS4_DISPLAY_TITLE, title, 8);
    assert(!memcmp(title, "OrbisWeb", 8));
    next(fd, PS4_DISPLAY_PIXELS, got, sizeof frame);
    assert(!memcmp(got, frame, sizeof frame));
    h = next(fd, PS4_DISPLAY_PIXELS, got, W * 10 * 4);
    assert(h.top == 10 && h.bottom == 20 && !memcmp(got, frame + 10 * W, W * 10 * 4));
    next(fd, PS4_DISPLAY_DESTROY, NULL, 0);
    char c;
    assert(read(fd, &c, 1) == 0);
    int status;
    waitpid(child, &status, 0);
    assert(WIFEXITED(status) && WEXITSTATUS(status) == 0);
    unlink(a.sun_path);
    puts("OK: hello, window, title, full frame, partial frame, destroy");
    return 0;
}
