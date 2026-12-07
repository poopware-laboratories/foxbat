# Let Linux programs started from a shell reach the Foxbat desktop.
if [ "$(id -u)" = 1000 ] && [ -d /run/foxbat ]; then
	export XDG_RUNTIME_DIR=/run/foxbat WAYLAND_DISPLAY=wayland-1 XDG_SESSION_TYPE=wayland XDG_CURRENT_DESKTOP=Foxbat
	export DBUS_SESSION_BUS_ADDRESS=unix:path=/run/foxbat/bus
	export DISPLAY=:0 GDK_BACKEND=wayland,x11 QT_QPA_PLATFORM='wayland;xcb' MOZ_ENABLE_WAYLAND=1
	export GSK_RENDERER=ngl		# GTK's other way of drawing, Vulkan, comes out scrambled without a graphics chip
fi
