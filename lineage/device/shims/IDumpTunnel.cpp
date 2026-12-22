/*
 * IDumpTunnel::asInterface() of MediaTek's libgui, used by its graphics debugging library.
 *
 * LineageOS has no such debugging service, so this always returns an empty pointer, which the caller
 * treats as "service not available".
 */
#include <binder/IBinder.h>
#include <utils/RefBase.h>

namespace android {

struct IDumpTunnel : public virtual RefBase {
    static sp<IDumpTunnel> asInterface(const sp<IBinder> &binder);
};

sp<IDumpTunnel> IDumpTunnel::asInterface(const sp<IBinder> & /* binder */) {
    return sp<IDumpTunnel>();
}

}  // namespace android
