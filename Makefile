TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES =

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = GTAVPerfProbe
GTAVPerfProbe_FILES = Tweak.xm
GTAVPerfProbe_CFLAGS = -fobjc-arc
GTAVPerfProbe_FRAMEWORKS = Foundation QuartzCore
GTAVPerfProbe_LIBRARIES =

include $(THEOS_MAKE_PATH)/tweak.mk
