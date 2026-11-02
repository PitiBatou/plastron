################################################################################
#
# card2-libmerge: merges card 1's TortOS library.db into card 2's
#
################################################################################

CARD2_LIBMERGE_VERSION = 1.0
CARD2_LIBMERGE_SITE = $(BR2_EXTERNAL_PX2_PATH)/package/card2-libmerge/src
CARD2_LIBMERGE_SITE_METHOD = local
CARD2_LIBMERGE_LICENSE = GPL-3.0+
CARD2_LIBMERGE_LICENSE_FILES = LICENSE
CARD2_LIBMERGE_DEPENDENCIES = sqlite

define CARD2_LIBMERGE_BUILD_CMDS
	$(TARGET_CC) $(TARGET_CFLAGS) $(TARGET_LDFLAGS) -Wall -Wextra \
		-o $(@D)/card2-libmerge $(@D)/card2-libmerge.c -lsqlite3
endef

define CARD2_LIBMERGE_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/card2-libmerge $(TARGET_DIR)/usr/sbin/card2-libmerge
endef

$(eval $(generic-package))
