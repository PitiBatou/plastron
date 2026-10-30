################################################################################
#
# lowbatt: the red light warns of a low battery
#
################################################################################

LOWBATT_VERSION = 1.0
LOWBATT_SITE = $(BR2_EXTERNAL_PX2_PATH)/package/lowbatt/src
LOWBATT_SITE_METHOD = local
LOWBATT_LICENSE = GPL-3.0+
LOWBATT_LICENSE_FILES = LICENSE

define LOWBATT_BUILD_CMDS
	$(TARGET_CC) $(TARGET_CFLAGS) $(TARGET_LDFLAGS) -Wall -Wextra \
		-o $(@D)/lowbatt $(@D)/lowbatt.c
endef

define LOWBATT_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/lowbatt $(TARGET_DIR)/usr/sbin/lowbatt
endef

$(eval $(generic-package))
