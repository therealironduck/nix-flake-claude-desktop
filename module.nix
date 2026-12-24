{ self }:
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.claude-desktop;
  isAarch64 = pkgs.stdenv.hostPlatform.isAarch64;

  # Claude Desktop looks for the Cowork VM tooling at fixed Debian paths:
  #   /usr/bin/qemu-system-{x86_64,aarch64}
  #   /usr/share/OVMF/OVMF_CODE_4M.fd | /usr/share/OVMF/OVMF_CODE.fd  (x86_64)
  #   /usr/share/AAVMF/AAVMF_CODE.fd                                 (aarch64)
  #   /usr/libexec/virtiofsd | /usr/bin/virtiofsd (falls back to its bundled copy)
  qemuName = if isAarch64 then "qemu-system-aarch64" else "qemu-system-x86_64";
  firmwareLink =
    if isAarch64 then "/usr/share/AAVMF/AAVMF_CODE.fd" else "/usr/share/OVMF/OVMF_CODE.fd";
in
{
  options.programs.claude-desktop = {
    enable = lib.mkEnableOption "Claude Desktop";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.claude-desktop;
      defaultText = lib.literalExpression "pkgs.claude-desktop";
      description = "The Claude Desktop package to install.";
    };

    cowork = {
      enable = lib.mkEnableOption ''
        support for Cowork, Claude's VM-based workspace. This links QEMU, the
        UEFI firmware and virtiofsd to the /usr paths the app expects, loads
        the vhost_vsock kernel module and adds `cowork.users` to the kvm group'';

      users = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        example = [ "alice" ];
        description = "Users to add to the kvm group so they can use Cowork.";
      };

      qemuPackage = lib.mkOption {
        type = lib.types.package;
        default = if isAarch64 then pkgs.qemu else pkgs.qemu_kvm;
        defaultText = lib.literalExpression "if aarch64 then pkgs.qemu else pkgs.qemu_kvm";
        description = "QEMU package used by Cowork.";
      };
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        nixpkgs.overlays = [ self.overlays.default ];
        environment.systemPackages = [ cfg.package ];
      }

      (lib.mkIf cfg.cowork.enable {
        boot.kernelModules = [ "vhost_vsock" ];
        users.groups.kvm.members = cfg.cowork.users;
        systemd.tmpfiles.rules = [
          "L+ /usr/bin/${qemuName} - - - - ${cfg.cowork.qemuPackage}/bin/${qemuName}"
          "L+ ${firmwareLink} - - - - ${pkgs.OVMF.firmware}"
          "L+ /usr/libexec/virtiofsd - - - - ${pkgs.virtiofsd}/bin/virtiofsd"
        ];
      })
    ]
  );
}
