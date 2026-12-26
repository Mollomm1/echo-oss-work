/*
 * Lights of the ECHO Moon: the screen backlight is the only one the phone has.
 * SPDX-License-Identifier: Apache-2.0
 */
#define LOG_TAG "lights"
#include <errno.h>
#include <fcntl.h>
#include <hardware/lights.h>
#include <log/log.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static const char BACKLIGHT[] = "/sys/class/leds/lcd-backlight/brightness";

static int set_backlight(struct light_device_t* dev, const struct light_state_t* state) {
    unsigned c = state->color;
    /* brightness of the colour, as in AOSP's examples */
    int value = (77 * ((c >> 16) & 0xff) + 150 * ((c >> 8) & 0xff) + 29 * (c & 0xff)) >> 8;
    int fd = open(BACKLIGHT, O_WRONLY | O_CLOEXEC);
    if (fd < 0) return -errno;
    char text[16];
    int len = snprintf(text, sizeof(text), "%d\n", value);
    int ret = write(fd, text, len) == len ? 0 : -errno;
    close(fd);
    return ret;
}

static int close_lights(struct hw_device_t* dev) {
    free(dev);
    return 0;
}

static int open_lights(const struct hw_module_t* module, const char* name, struct hw_device_t** device) {
    if (strcmp(name, LIGHT_ID_BACKLIGHT) != 0) return -EINVAL;
    struct light_device_t* dev = calloc(1, sizeof(*dev));
    if (!dev) return -ENOMEM;
    dev->common.tag = HARDWARE_DEVICE_TAG;
    dev->common.version = LIGHTS_DEVICE_API_VERSION_1_0;
    dev->common.module = (struct hw_module_t*)module;
    dev->common.close = close_lights;
    dev->set_light = set_backlight;
    *device = &dev->common;
    return 0;
}

static struct hw_module_methods_t methods = {.open = open_lights};

struct hw_module_t HAL_MODULE_INFO_SYM = {
    .tag = HARDWARE_MODULE_TAG,
    .version_major = 1,
    .version_minor = 0,
    .id = LIGHTS_HARDWARE_MODULE_ID,
    .name = "ECHO Moon lights",
    .author = "echo-oss-work",
    .methods = &methods,
};
