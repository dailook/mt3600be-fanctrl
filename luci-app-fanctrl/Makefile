include $(TOPDIR)/rules.mk
PKG_NAME:=luci-app-fanctrl
PKG_VERSION:=1.2.5
PKG_RELEASE:=1
PKG_LICENSE:=GPL-2.0
PKG_MAINTAINER:=XIAOZHAOXSXH
LUCI_TITLE:=Fan Control for OpenWrt
LUCI_DESCRIPTION:=Safe PWM fan control with automatic thermal curve and manual override.
LUCI_DEPENDS:=+luci-base +rpcd +rpcd-mod-file +lua
LUCI_PKGARCH:=all
include $(TOPDIR)/feeds/luci/luci.mk
$(eval $(call BuildPackage,$(PKG_NAME)))
