# Meja packages OCI: the local RPM repository served to the Meja image.
#
# This is the replacement for copying repo/ directly into the image.  Build
# it from the repository root, then use the resulting image as the source of
# /etc/pki/meja/repo in the Meja Containerfile. It holds every Meja-built
# package, including the greetd, agreety, gtkgreet, and cage login stack, the
# desktop runtime, the devel packages, and the font packages.
FROM scratch

COPY repo/ /repository

LABEL org.meja.repository="meja-local" \
      org.meja.packages="agreety,cage,desk,fonts-dejavu-core,fonts-klee,google-noto-sans-cjk-fonts,google-noto-serif-cjk-fonts,greetd,grim,gtkgreet,libdisplay-info03,libdisplay-info03-devel,libseat,libseat-devel,slurp,webrtc-audio-processing1,wlroots0.18,wlroots0.18-devel,xdg-desktop-portal-wlr"
