// Prints the touchpad's swipe gestures, so the desktop widgets can follow a
// workspace swipe with the fingers (Hyprland says nothing until it is over).
// Reads the touchpad through its own libinput context, without grabbing it:
// Hyprland still gets every event. Needs read access to /dev/input (group "input").
//
//   begin <fingers>
//   update <dx>          (accelerated, the delta Hyprland's swipe uses)
//   end <cancelled 0|1>
//
// Built on first use by DesktopWidgets.qml:  cc -O2 -o swipe-watch swipe-watch.c -linput
#include <libinput.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static int open_restricted(const char *path, int flags, void *data) {
    (void)data;
    int fd = open(path, flags);
    return fd < 0 ? -errno : fd;
}

static void close_restricted(int fd, void *data) {
    (void)data;
    close(fd);
}

static const struct libinput_interface iface = { open_restricted, close_restricted };

int main(void) {
    struct libinput *li = libinput_path_create_context(&iface, NULL);
    if (!li) return 1;

    // Keep only the devices that report gestures (the touchpad).
    int found = 0;
    DIR *dir = opendir("/dev/input");
    if (!dir) return 1;
    struct dirent *e;
    while ((e = readdir(dir))) {
        if (strncmp(e->d_name, "event", 5) != 0) continue;
        char path[300];
        snprintf(path, sizeof path, "/dev/input/%s", e->d_name);
        struct libinput_device *dev = libinput_path_add_device(li, path);
        if (!dev) continue;
        if (libinput_device_has_capability(dev, LIBINPUT_DEVICE_CAP_GESTURE)) found++;
        else libinput_path_remove_device(dev);
    }
    closedir(dir);
    if (!found) { fprintf(stderr, "swipe-watch: no touchpad\n"); return 2; }

    setvbuf(stdout, NULL, _IOLBF, 0);
    struct pollfd pfd = { libinput_get_fd(li), POLLIN, 0 };
    while (poll(&pfd, 1, -1) >= 0) {
        if (pfd.revents & (POLLHUP | POLLERR)) break;
        libinput_dispatch(li);
        struct libinput_event *ev;
        while ((ev = libinput_get_event(li))) {
            enum libinput_event_type t = libinput_event_get_type(ev);
            if (t == LIBINPUT_EVENT_GESTURE_SWIPE_BEGIN || t == LIBINPUT_EVENT_GESTURE_SWIPE_UPDATE
                || t == LIBINPUT_EVENT_GESTURE_SWIPE_END) {
                struct libinput_event_gesture *g = libinput_event_get_gesture_event(ev);
                if (t == LIBINPUT_EVENT_GESTURE_SWIPE_BEGIN)
                    printf("begin %d\n", libinput_event_gesture_get_finger_count(g));
                else if (t == LIBINPUT_EVENT_GESTURE_SWIPE_UPDATE)
                    printf("update %.4f\n", libinput_event_gesture_get_dx(g));
                else
                    printf("end %d\n", libinput_event_gesture_get_cancelled(g));
            }
            libinput_event_destroy(ev);
        }
    }
    libinput_unref(li);
    return 0;
}
