/*
 * Passes the commands of Android ("SETSUSPENDMODE 1", "RXFILTER-REMOVE 2" ...) from wpa_supplicant to the Wi-Fi driver.
 * Without them the driver never learns that the screen is off, and every mDNS or SSDP packet in the network wakes the
 * phone. The driver's side is priv_support_driver_cmd() in wlan/gen2/os/linux/gl_wext_priv.c.
 */
#define LOG_TAG "wifi_driver_cmd"

#include <errno.h>
#include <linux/sockios.h>
#include <net/if.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <unistd.h>

#include <log/log.h>

#define DRIVER_CMD_SIZE 512

/* priv_driver_cmd_t of the driver */
struct driver_cmd {
    char buf[DRIVER_CMD_SIZE];
    int used_len;
    int total_len;
};

/* Only these exist in the driver. For the others (BTCOEXMODE, COUNTRY, MACADDR) the caller has to get an error. */
static const char *const known[] = {"SETSUSPENDMODE ", "RXFILTER-"};

int wpa_driver_nl80211_driver_cmd(void *priv, char *cmd, char *buf, size_t buf_len) {
    struct driver_cmd c;
    struct ifreq ifr;
    size_t i;
    int s, r;

    for (i = 0; i < sizeof(known) / sizeof(known[0]); i++)
        if (!strncmp(cmd, known[i], strlen(known[i]))) break;
    if (i == sizeof(known) / sizeof(known[0])) return -1;

    memset(&c, 0, sizeof(c));
    strlcpy(c.buf, cmd, sizeof(c.buf));
    c.used_len = c.total_len = sizeof(c.buf);
    memset(&ifr, 0, sizeof(ifr));
    strlcpy(ifr.ifr_name, "wlan0", sizeof(ifr.ifr_name));
    ifr.ifr_data = (void *)&c;

    s = socket(AF_INET, SOCK_DGRAM | SOCK_CLOEXEC, 0);
    if (s < 0) return -1;
    r = ioctl(s, SIOCDEVPRIVATE + 1, &ifr);
    if (r < 0) ALOGE("%s: %s", cmd, strerror(errno));
    close(s);
    if (buf && buf_len) buf[0] = 0;
    return r < 0 ? -1 : 0;
}

/* Wi-Fi Direct settings that this driver does not have; the same answers as without this library */
struct wpabuf;
int wpa_driver_set_p2p_noa(void *priv, unsigned char count, int start, int duration) { return 0; }
int wpa_driver_get_p2p_noa(void *priv, unsigned char *buf, size_t len) { return 0; }
int wpa_driver_set_p2p_ps(void *priv, int legacy_ps, int opp_ps, int ctwindow) { return -1; }
int wpa_driver_set_ap_wps_p2p_ie(void *priv, const struct wpabuf *beacon, const struct wpabuf *proberesp,
                                 const struct wpabuf *assocresp) {
    return 0;
}
