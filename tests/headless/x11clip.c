/*
 * Permanent X11 clipboard probe for the Meja headless suite.
 *
 * The interactive scenario runs this probe through tests/headless/bin/x11clip
 * to test the Xwayland XWM clipboard bridge in both directions.
 *
 * Modes:
 *   hold                 keep an X11 client connected, so Xwayland and its
 *                        XWM stay up for the whole check (sleeps 120 s)
 *   owner                print the CLIPBOARD owner window and its TARGETS
 *   read [TARGET]        read CLIPBOARD as TARGET (default UTF8_STRING)
 *   write TEXT FILE      map a window, wait for DEsk to focus it, take
 *                        CLIPBOARD ownership, write "READY" to FILE, and
 *                        serve SelectionRequest for about 8 s
 *
 * The probe creates its own requestor window for every read. Do not export
 * WAYLAND_DISPLAY or DISPLAY before DEsk starts: DEsk then names its socket
 * desk-N instead of wayland-0, and a wl-copy against wayland-0 does nothing.
 * The scenario sets the names after DEsk is running.
 *
 * Build: gcc -O2 -o x11clip x11clip.c $(pkg-config --cflags --libs x11)
 */
#include <X11/Xatom.h>
#include <X11/Xlib.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static Display *dpy;
static Window win;

static void msleep(int ms)
{
    usleep((useconds_t)ms * 1000);
}

/* Wait for a SelectionNotify, up to 3 s. */
static int wait_selection_notify(XSelectionEvent *out)
{
    int i;
    for (i = 0; i < 300; i++) {
        while (XPending(dpy)) {
            XEvent ev;
            XNextEvent(dpy, &ev);
            if (ev.type == SelectionNotify) {
                *out = ev.xselection;
                return 1;
            }
        }
        msleep(10);
    }
    return 0;
}

static void print_prop(const char *label, Window w, Atom prop)
{
    Atom type = None;
    int fmt = 0;
    unsigned long n = 0, after = 0;
    unsigned char *data = NULL;
    if (XGetWindowProperty(dpy, w, prop, 0, 65536, False, AnyPropertyType,
                           &type, &fmt, &n, &after, &data) != Success) {
        printf("%s: get-property-failed\n", label);
        return;
    }
    if (type == None || data == NULL) {
        printf("%s: NO_PROPERTY n=%lu after=%lu\n", label, n, after);
        return;
    }
    char *tname = XGetAtomName(dpy, type);
    printf("%s: type=%s fmt=%d n=%lu:", label, tname ? tname : "?", fmt, n);
    if (fmt == 8) {
        unsigned long i;
        printf(" bytes=");
        for (i = 0; i < n && i < 96; i++) {
            unsigned char c = data[i];
            if (c >= 32 && c < 127) {
                putchar(c);
            } else {
                printf("\\x%02x", c);
            }
        }
    }
    printf("\n");
    if (tname) XFree(tname);
    XFree(data);
}

/* Wait for the window to take keyboard focus, up to ms. wlroots denies an
 * X11 to Wayland clipboard transfer unless an X11 surface has focus, and DEsk
 * focuses a new X11 window when it maps. */
static int wait_focus(Window w, int ms)
{
    int i;
    for (i = 0; i < ms / 10; i++) {
        while (XPending(dpy)) {
            XEvent ev;
            XNextEvent(dpy, &ev);
            if (ev.type == FocusIn && ev.xfocus.window == w) {
                return 1;
            }
        }
        msleep(10);
    }
    return 0;
}

static int mode_hold(void)
{
    win = XCreateSimpleWindow(dpy, DefaultRootWindow(dpy), 10, 10, 200, 120, 1, 0, 0x224466);
    XStoreName(dpy, win, "X11CLIP-HOLD");
    XMapWindow(dpy, win);
    XFlush(dpy);
    printf("HOLDING\n");
    fflush(stdout);
    sleep(120);
    return 0;
}

static void make_requestor(void)
{
    win = XCreateSimpleWindow(dpy, DefaultRootWindow(dpy), 10, 10, 200, 120, 1, 0, 0x224466);
    XSelectInput(dpy, win, PropertyChangeMask | StructureNotifyMask);
    XMapWindow(dpy, win);
    XFlush(dpy);
    usleep(200000);
}

static int mode_owner(void)
{
    make_requestor();
    Window o = XGetSelectionOwner(dpy, XInternAtom(dpy, "CLIPBOARD", False));
    printf("CLIPBOARD owner=0x%lx\n", (unsigned long)o);
    if (o == None) {
        printf("NO_SELECTION\n");
        return 0;
    }
    Atom prop = XInternAtom(dpy, "MEJA_TARGETS", False);
    XDeleteProperty(dpy, win, prop);
    XConvertSelection(dpy, XInternAtom(dpy, "CLIPBOARD", False),
                      XInternAtom(dpy, "TARGETS", False), prop, win, CurrentTime);
    XFlush(dpy);
    XSelectionEvent ev;
    if (!wait_selection_notify(&ev)) {
        printf("TARGETS: no SelectionNotify\n");
        return 0;
    }
    if (ev.property == None) {
        printf("TARGETS: refused\n");
        return 0;
    }
    print_prop("TARGETS", win, prop);
    return 0;
}

static int mode_read(const char *target)
{
    make_requestor();
    Atom prop = XInternAtom(dpy, "MEJA_SEL", False);
    XDeleteProperty(dpy, win, prop);
    XConvertSelection(dpy, XInternAtom(dpy, "CLIPBOARD", False),
                      XInternAtom(dpy, target, False), prop, win, CurrentTime);
    XFlush(dpy);
    XSelectionEvent ev;
    if (!wait_selection_notify(&ev)) {
        printf("READ %s: no SelectionNotify\n", target);
        return 1;
    }
    if (ev.property == None) {
        printf("READ %s: NO_SELECTION\n", target);
        return 1;
    }
    print_prop("READ", win, prop);
    return 0;
}

static int mode_write(const char *text, const char *readyfile)
{
    Atom clipboard = XInternAtom(dpy, "CLIPBOARD", False);
    Atom targets = XInternAtom(dpy, "TARGETS", False);
    Atom utf8 = XInternAtom(dpy, "UTF8_STRING", False);
    Atom text_atom = XInternAtom(dpy, "TEXT", False);
    Atom plain = XInternAtom(dpy, "text/plain", False);
    win = XCreateSimpleWindow(dpy, DefaultRootWindow(dpy), 10, 10, 200, 120, 1, 0, 0x224466);
    XStoreName(dpy, win, "X11CLIP-WRITE");
    XSelectInput(dpy, win, PropertyChangeMask | StructureNotifyMask | FocusChangeMask);
    XMapWindow(dpy, win);
    XFlush(dpy);
    /* Take ownership only after DEsk has focused the window. If it stays
     * unfocused, Xwayland refuses to pass the selection to Wayland. */
    printf("FOCUS %s\n", wait_focus(win, 3000) ? "ok" : "timeout");
    fflush(stdout);
    XSetSelectionOwner(dpy, clipboard, win, CurrentTime);
    XFlush(dpy);
    if (XGetSelectionOwner(dpy, clipboard) != win) {
        printf("WRITE: could-not-own\n");
        return 1;
    }
    FILE *f = fopen(readyfile, "w");
    if (f) {
        fprintf(f, "OWNER 0x%lx\n", (unsigned long)win);
        fclose(f);
    }
    printf("WROTE %s\n", text);
    fflush(stdout);
    int i;
    for (i = 0; i < 800; i++) {
        while (XPending(dpy)) {
            XEvent ev;
            XNextEvent(dpy, &ev);
            if (ev.type != SelectionRequest) {
                continue;
            }
            XSelectionRequestEvent *r = &ev.xselectionrequest;
            XSelectionEvent reply;
            memset(&reply, 0, sizeof reply);
            reply.type = SelectionNotify;
            reply.display = dpy;
            reply.requestor = r->requestor;
            reply.selection = r->selection;
            reply.target = r->target;
            reply.time = r->time;
            reply.property = None;
            if (r->target == targets) {
                Atom list[4] = { targets, utf8, text_atom, XA_STRING };
                XChangeProperty(dpy, r->requestor, r->property, XA_ATOM, 32,
                                PropModeReplace, (unsigned char *)list, 4);
                reply.property = r->property;
            } else if (r->target == utf8) {
                XChangeProperty(dpy, r->requestor, r->property, utf8, 8,
                                PropModeReplace, (unsigned char *)text, (int)strlen(text));
                reply.property = r->property;
            } else if (r->target == text_atom || r->target == XA_STRING || r->target == plain) {
                XChangeProperty(dpy, r->requestor, r->property, XA_STRING, 8,
                                PropModeReplace, (unsigned char *)text, (int)strlen(text));
                reply.property = r->property;
            }
            XSendEvent(dpy, r->requestor, False, 0, (XEvent *)&reply);
            XFlush(dpy);
        }
        msleep(10);
    }
    return 0;
}

int main(int argc, char **argv)
{
    if (argc < 2) {
        fprintf(stderr, "usage: x11clip hold|owner|read [target]|write TEXT FILE\n");
        return 2;
    }
    dpy = XOpenDisplay(NULL);
    if (dpy == NULL) {
        printf("NO_DISPLAY\n");
        return 2;
    }
    win = DefaultRootWindow(dpy);
    if (!strcmp(argv[1], "hold")) return mode_hold();
    if (!strcmp(argv[1], "owner")) return mode_owner();
    if (!strcmp(argv[1], "read")) return mode_read(argc > 2 ? argv[2] : "UTF8_STRING");
    if (!strcmp(argv[1], "write") && argc > 3) return mode_write(argv[2], argv[3]);
    fprintf(stderr, "bad mode\n");
    return 2;
}
