{
  lib,
  stdenv,
  fetchurl,
  dpkg,
  autoPatchelfHook,
  makeShellWrapper,
  wrapGAppsHook3,
  alsa-lib,
  at-spi2-atk,
  at-spi2-core,
  cairo,
  cups,
  dbus,
  expat,
  gjs,
  glib,
  gtk3,
  libdrm,
  libgbm,
  libGL,
  libglvnd,
  libnotify,
  libpulseaudio,
  libsecret,
  libuuid,
  libxkbcommon,
  libayatana-appindicator,
  libcap_ng,
  libseccomp,
  nspr,
  nss,
  pango,
  pipewire,
  systemd,
  vulkan-loader,
  xdg-utils,
  libx11,
  libxcb,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxkbfile,
  libxrandr,
  libxshmfence,
  libxtst,
}:

let
  sources = lib.importJSON ./sources.json;
  system = stdenv.hostPlatform.system;
  source = sources.${system} or (throw "claude-desktop: unsupported system ${system}");
in
stdenv.mkDerivation (finalAttrs: {
  pname = "claude-desktop";
  inherit (sources) version;

  src = fetchurl { inherit (source) url hash; };

  nativeBuildInputs = [
    dpkg
    autoPatchelfHook
    makeShellWrapper
    wrapGAppsHook3
  ];

  buildInputs = [
    alsa-lib
    at-spi2-atk
    at-spi2-core
    cairo
    cups
    dbus
    expat
    glib
    gtk3
    libdrm
    libgbm
    libnotify
    libsecret
    libuuid
    libxkbcommon
    libayatana-appindicator
    libcap_ng
    libseccomp
    nspr
    nss
    pango
    pipewire
    systemd
    stdenv.cc.cc.lib
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbfile
    libxrandr
    libxshmfence
    libxtst
  ];

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb --fsys-tarfile "$src" | tar -x --no-same-permissions --no-same-owner
    runHook postUnpack
  '';

  dontConfigure = true;
  dontBuild = true;
  dontWrapGApps = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib $out/bin $out/share
    cp -r usr/lib/claude-desktop $out/lib/claude-desktop
    cp -r usr/share/applications usr/share/icons $out/share/

    res=$out/lib/claude-desktop/resources

    # Shared MIME types (.mcpb, .dxt, .skill)
    install -Dm644 $res/linux-mime/com.anthropic.Claude.xml \
      $out/share/mime/packages/com.anthropic.Claude.xml

    # GNOME Shell search provider
    install -Dm644 $res/gnome-search-provider/com.anthropic.Claude.search-provider.ini \
      $out/share/gnome-shell/search-providers/com.anthropic.Claude.search-provider.ini
    install -Dm644 $res/gnome-search-provider/com.anthropic.Claude.SearchProvider.service \
      $out/share/dbus-1/services/com.anthropic.Claude.SearchProvider.service
    substituteInPlace $out/share/dbus-1/services/com.anthropic.Claude.SearchProvider.service \
      --replace-fail /usr/bin/gjs ${lib.getExe gjs} \
      --replace-fail /usr/lib/claude-desktop $out/lib/claude-desktop

    # Optional terminal launcher shipped by some builds
    if [ -e $res/bin/ccd ]; then
      ln -s $res/bin/ccd $out/bin/ccd
    fi

    runHook postInstall
  '';

  postFixup = ''
    makeShellWrapper $out/lib/claude-desktop/claude-desktop $out/bin/claude-desktop \
      "''${gappsWrapperArgs[@]}" \
      --prefix LD_LIBRARY_PATH : ${
        lib.makeLibraryPath [
          libGL
          libglvnd
          libpulseaudio
          libsecret # loaded at runtime to reach the keyring
          pipewire
          vulkan-loader
        ]
      } \
      --prefix PATH : ${lib.makeBinPath [ xdg-utils ]} \
      --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform-hint=auto --enable-features=WaylandWindowDecorations --enable-wayland-ime=true}}"
  '';

  passthru.updateScript = ./scripts/update.sh;

  meta = {
    description = "Claude Desktop, Anthropic's desktop app for Claude (Linux beta)";
    homepage = "https://claude.ai/download";
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
    mainProgram = "claude-desktop";
  };
})
