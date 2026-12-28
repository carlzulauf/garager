{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.garager;
in
{
  options.services.garager = {
    enable = lib.mkEnableOption "garager, the garage door control client";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./package.nix { };
      defaultText = lib.literalExpression "pkgs.callPackage ./package.nix { }";
      description = "The garager package to run.";
    };

    environment = lib.mkOption {
      type = lib.types.enum [
        "production"
        "development"
      ];
      default = "production";
      description = ''
        `production` toggles the real garage door through GPIO.
        `development` uses a fake garage that only logs toggles.
      '';
    };

    serverUri = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "wss://example.com/cable";
      description = "Websocket URI of the control server. Overrides `server_uri` in the config file.";
    };

    deviceId = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Device name reported to the control server. Overrides `device_id` in the config file.";
    };

    gpioLine = lib.mkOption {
      type = lib.types.str;
      default = "GPIO17";
      description = "Name of the GPIO line wired to the relay. GPIO17 is physical pin 11.";
    };

    debug = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Log at debug level.";
    };
  };

  config = lib.mkIf cfg.enable {
    users.users.garager = {
      isSystemUser = true;
      group = "garager";
      extraGroups = [ "gpio" ];
      home = "/var/lib/garager";
    };
    users.groups.garager = { };
    users.groups.gpio = { };

    services.udev.extraRules = ''
      SUBSYSTEM=="gpio", KERNEL=="gpiochip*", GROUP="gpio", MODE="0660"
    '';

    systemd.services.garager = {
      description = "Garager garage door control client";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      path = [ pkgs.libgpiod ];

      environment = {
        GARAGER_ENV = cfg.environment;
        GARAGER_CONFIG_DIR = "/var/lib/garager";
        GARAGER_GPIO_LINE = cfg.gpioLine;
      }
      // lib.optionalAttrs (cfg.serverUri != null) { GARAGER_SERVER_URI = cfg.serverUri; }
      // lib.optionalAttrs (cfg.deviceId != null) { GARAGER_DEVICE_ID = cfg.deviceId; }
      // lib.optionalAttrs cfg.debug { GARAGER_DEBUG = "1"; };

      serviceConfig = {
        ExecStart = lib.getExe cfg.package;
        User = "garager";
        Group = "garager";
        # The config file (with the device's private key) is generated here on first start
        StateDirectory = "garager";
        StateDirectoryMode = "0700";
        UMask = "0077";
        Restart = "always";
        RestartSec = 5;
      }
      // lib.optionalAttrs (cfg.environment == "production") {
        # Idle the relay line with a pull-up, like bin/garage_toggle leaves it,
        # so the relay's LED is off from boot. "-": start garager regardless.
        ExecStartPre = "-${lib.getExe' pkgs.libgpiod "gpioget"} --consumer garager --bias pull-up --numeric ${lib.escapeShellArg cfg.gpioLine}";
      };
    };
  };
}
