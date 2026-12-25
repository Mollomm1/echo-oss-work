$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/embedded.mk)
$(call inherit-product, vendor/omni/config/common.mk)

PRODUCT_DEVICE := V4701_FR1
PRODUCT_NAME := omni_V4701_FR1
PRODUCT_BRAND := ECHO
PRODUCT_MODEL := ECHO Moon
PRODUCT_MANUFACTURER := ECHO
PRODUCT_DEFAULT_PROPERTY_OVERRIDES += ro.echo.recovery=2
