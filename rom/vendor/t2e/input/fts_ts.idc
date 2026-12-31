# Display touchscreen of the Titan 2 Elite. EventHub finds this file by the device name.
#
# Android drops touches while the display is in the state DOZE, where the always-on display spends
# most of its time. SystemUI needs them there for Tap to wake.
touch.enableForInactiveViewport = 1
