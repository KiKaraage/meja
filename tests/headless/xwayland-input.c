/*
 * Tiny X11 input probe for the headless DEsk test.
 *
 * It creates a window, focuses it, sends a synthetic KeyPress for "a" with
 * XTest, and writes XWAYLAND-OK and XINPUT-OK to an optional file. It exits
 * non-zero if the window never receives the event.
 */
#include <X11/Xlib.h>
#include <X11/keysym.h>
#include <X11/extensions/XTest.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static FILE *out;

static void report(const char *line)
{
    printf("%s\n", line);
    fflush(stdout);
    if (out) {
        fprintf(out, "%s\n", line);
        fflush(out);
    }
}

int main(int argc, char **argv)
{
    if (argc > 1 && strcmp(argv[1], "--trigger") == 0) {
        /* Connect so DEsk starts Xwayland, then wait for it to settle. */
        Display *dpy = XOpenDisplay(NULL);
        if (dpy == NULL) {
            fprintf(stderr, "TRIGGER-DISPLAY-FAILED\n");
            return 2;
        }
        Window root = DefaultRootWindow(dpy);
        Window win = XCreateSimpleWindow(dpy, root, 20, 20, 320, 200, 1, 0, 0x336699);
        XMapWindow(dpy, win);
        XFlush(dpy);
        sleep(3);
        return 0;
    }

    if (argc > 1) {
        out = fopen(argv[1], "w");
        if (out == NULL) {
            report("RESULT-FAIL output-file");
            return 5;
        }
    }

    Display *dpy = XOpenDisplay(NULL);
    if (dpy == NULL) {
        report("RESULT-FAIL display");
        if (out) fclose(out);
        return 2;
    }

    Window root = DefaultRootWindow(dpy);
    Window win = XCreateSimpleWindow(dpy, root, 20, 20, 420, 160, 2,
                                    0x000000, 0x336699);
    XStoreName(dpy, win, "XWAYLAND-OK");
    XSelectInput(dpy, win, KeyPressMask | ExposureMask | StructureNotifyMask);
    XMapWindow(dpy, win);
    XFlush(dpy);
    int mapped = 0;
    for (int i = 0; i < 200 && !mapped; i++) {
        usleep(10000);
        while (XPending(dpy) > 0) {
            XEvent ev;
            XNextEvent(dpy, &ev);
            if (ev.type == MapNotify && ev.xmap.window == win) {
                mapped = 1;
                break;
            }
        }
    }
    if (!mapped) {
        report("RESULT-FAIL map");
        if (out) fclose(out);
        return 6;
    }
    /* Give the window input focus. DEsk may manage the X11 window and may
     * cover it with its own transient windows, so click and focus a few
     * times before trusting the first answer. */
    /* Give the window input focus. DEsk may manage the X11 window and may
     * cover it with its own transient windows, so click and focus a few
     * times. The X server can report BadMatch for a window that is not
     * viewable yet; a later click often fixes the focus. */
    for (int attempt = 0; attempt < 10; attempt++) {
        XSetInputFocus(dpy, win, RevertToParent, CurrentTime);
        XSync(dpy, False);
        XTestFakeMotionEvent(dpy, -1, 200, 100, CurrentTime);
        XFlush(dpy);
        usleep(100000);
        XTestFakeButtonEvent(dpy, 1, True, CurrentTime);
        XTestFakeButtonEvent(dpy, 1, False, CurrentTime);
        XFlush(dpy);
        usleep(100000);
        XSetInputFocus(dpy, win, RevertToParent, CurrentTime);
        XSync(dpy, False);
        usleep(100000);
    }

    KeyCode code = XKeysymToKeycode(dpy, XK_a);
    if (code == 0) {
        report("RESULT-FAIL keycode");
        if (out) fclose(out);
        return 4;
    }
    if (!XTestFakeKeyEvent(dpy, code, True, CurrentTime) ||
        !XTestFakeKeyEvent(dpy, code, False, CurrentTime)) {
        report("RESULT-FAIL xtest");
        if (out) fclose(out);
        return 4;
    }
    XFlush(dpy);

    for (int i = 0; i < 200; i++) {
        usleep(100000);
        while (XPending(dpy) > 0) {
            XEvent ev;
            XNextEvent(dpy, &ev);
            if (ev.type == KeyPress) {
                report("XWAYLAND-OK");
                report("XINPUT-OK");
                report("RESULT_OK");
                if (out) fclose(out);
                return 0;
            }
        }
    }
    report("RESULT-FAIL timeout");
    if (out) fclose(out);
    return 1;
}
