################################################################################
#
# batleds: the RG ARC-S's three lights show the battery
#
################################################################################

BATLEDS_VERSION = 1.0
BATLEDS_SITE = $(BR2_EXTERNAL_PX2_PATH)/package/batleds/src
BATLEDS_SITE_METHOD = local
BATLEDS_LICENSE = GPL-3.0+
BATLEDS_LICENSE_FILES = LICENSE

define BATLEDS_BUILD_CMDS
	$(TARGET_CC) $(TARGET_CFLAGS) $(TARGET_LDFLAGS) -Wall -Wextra \
		-o $(@D)/batleds $(@D)/batleds.c
endef

define BATLEDS_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/batleds $(TARGET_DIR)/usr/sbin/batleds
endef

$(eval $(generic-package))
