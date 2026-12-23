# Without telephony: the modem is not supported
$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base.mk)
$(call inherit-product, $(LOCAL_PATH)/device.mk)

TARGET_SCREEN_WIDTH := 720
TARGET_SCREEN_HEIGHT := 1280
TARGET_BOOT_ANIMATION_RES := 720
$(call inherit-product, vendor/lineage/config/common_full.mk)
PRODUCT_PACKAGES += LatinIME
PRODUCT_PACKAGE_OVERLAYS += vendor/lineage/overlay/dictionaries

PRODUCT_DEVICE := V4701_FR1
PRODUCT_NAME := lineage_V4701_FR1
PRODUCT_BRAND := ECHO
PRODUCT_MODEL := Moon
PRODUCT_MANUFACTURER := ECHO
