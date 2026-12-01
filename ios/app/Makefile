# Homelab panel app for old iPads (armv7, iOS 8+; built for an iPad mini 1). Build with ../build.sh (Docker + Theos).
# SDK 12.4 is required: its .tbd stubs still list armv7 and link with modern ld64 (9.3's don't).
TARGET := iphone:clang:12.4:8.0
ARCHS := armv7
include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = Homelab
Homelab_FILES = $(wildcard Sources/*.m)
Homelab_FRAMEWORKS = UIKit Foundation QuartzCore AVFoundation CoreGraphics
PANEL_URL ?= http://192.168.1.50:8099
Homelab_CFLAGS = -DPANEL_URL='"$(PANEL_URL)"' -fobjc-arc -Wno-deprecated-declarations -Wno-unguarded-availability-new -Wno-unused-function
Homelab_RESOURCE_DIRS = Resources

include $(THEOS_MAKE_PATH)/application.mk
