# Meja packages OCI: the local RPM repository served to the Meja image.
#
# This is the replacement for copying repo/ directly into the image.  Build
# it from the repository root, then use the resulting image as the source of
# /etc/pki/meja/repo in the Meja Containerfile.
FROM scratch

COPY repo/ /repository

LABEL org.meja.repository="meja-local" \
      org.meja.packages="libseat,wlroots0.18,desk,xdg-desktop-portal-wlr,libdisplay-info03,libdisplay-info03-devel,webrtc-audio-processing1,grim,slurp,google-noto-sans-cjk-fonts,google-noto-serif-cjk-fonts,fonts-klee,fonts-dejavu-core"
