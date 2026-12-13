# shellcheck shell=bash disable=SC2034
# The Broadcom wireless cards that need the proprietary wl driver, as PCI device
# IDs. install.sh reads this, and starch's install medium does at boot.
#
# Only cards the kernel's own drivers cannot drive. Listing one that brcmfmac
# claims (43ba and 43a3, for instance) leaves it with no wireless at all, so
# check its table before adding an ID:
#
#     modinfo brcmfmac | grep -oiE 'd0000[0-9A-F]{4}'
WL_IDS=(
    0x43a0    # BCM4360: 2013 retina MacBook Pro 13"
    0x4331    # BCM4331: 2011-2012 MacBook Pro
    0x43b1    # BCM4352
    0x432b    # BCM4322
    0x4353    # BCM43224
    0x4315    # BCM4312
)
