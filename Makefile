# SafariFPSpoof — Theos tweak (rootless + roothide)
#
#   make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless   (theos/theos)
#   make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=roothide   (roothide/theos)
#
export TARGET       = iphone:clang:latest:15.0
export ARCHS        = arm64e arm64
export PACKAGE_BUILDNAME = SafariFPSpoof

THEOS_PACKAGE_SCHEME ?= rootless
export THEOS_PACKAGE_SCHEME
ifeq ($(THEOS_PACKAGE_SCHEME),roothide)
export THEOS_PACKAGE_INSTALL_PREFIX =
else
export THEOS_PACKAGE_INSTALL_PREFIX = /var/jb
endif

export DEBUG        = 0
export THEOS_USE_NEW_ABI = 1
export FINALPACKAGE = 1

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = SafariFPSpoof
SafariFPSpoof_FILES = Tweak.xm FPJS.mm
SafariFPSpoof_FRAMEWORKS = Foundation UIKit WebKit AdSupport
SafariFPSpoof_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
SafariFPSpoof_LDFLAGS = -Wl,-no_dead_strip_inits_and_terms -Wl,-no_fixup_chains

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	@install.exec "killall -9 MobileSafari 2>/dev/null || true"
