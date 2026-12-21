# SPDX-License-Identifier: MIT OR Apache-2.0
# Evaluates modules/roles.nix and the bundled `.default` composition for real: the kiosk-output
# role defaults to empty, explicit connector names are preserved verbatim, non-string entries
# are rejected by the option type, and the default bundle composes monitors, layouts and roles
# together with no cycles, no fired assertions and no warnings.
#
# WHY THIS EXISTS. `nix flake check` only type-checks that `*Modules` ARE modules; it never
# evaluates them. Without this check the roles table and the `.default` bundle would ship
# unproven — a wrong default, a swapped type or a composition cycle would only ever surface on
# a host that happens to import them.
{
  pkgs,
  lib ? pkgs.lib,
  defaultNixosModule ? null,
  defaultSystemManagerModule ? null,
}:
let
  support = import ./support.nix { inherit pkgs lib; };
  inherit (support)
    evalWith
    evalThrows
    firedMessages
    report
    ;

  rolesOnly =
    defs:
    evalWith [
      ../modules/roles.nix
      defs
    ];

  defaults = rolesOnly { };
  explicit = rolesOnly {
    nixdisplay.roles.kioskOutputs = [
      "DP-3"
      "HDMI-A-2"
    ];
  };

  composeWith =
    mod:
    evalWith [
      mod
      {
        nixdisplay.monitors.exmon1 = {
          make = "Example Corp";
          model = "EX-MON-1";
          serial = "SN0000001";
        };
        nixdisplay.layouts.desk = {
          description = "fixture";
          outputs = [ { monitor = "exmon1"; } ];
        };
        nixdisplay.roles.kioskOutputs = [ "DP-3" ];
      }
    ];

  nixosComposed = if defaultNixosModule == null then null else composeWith defaultNixosModule;
  systemManagerComposed =
    if defaultSystemManagerModule == null then null else composeWith defaultSystemManagerModule;

  hasTables =
    cfg: cfg != null && cfg.nixdisplay ? monitors && cfg.nixdisplay ? layouts && cfg.nixdisplay ? roles;

  composedClean =
    cfg:
    cfg != null
    && hasTables cfg
    && cfg.nixdisplay.roles.kioskOutputs == [ "DP-3" ]
    && firedMessages cfg == [ ]
    && cfg.warnings == [ ];

  results = {
    "roles default kioskOutputs to the empty list" = defaults.nixdisplay.roles.kioskOutputs == [ ];

    "roles defaults fire no assertions and no warnings" =
      firedMessages defaults == [ ] && defaults.warnings == [ ];

    "explicit connector names evaluate cleanly and are preserved verbatim" =
      explicit.nixdisplay.roles.kioskOutputs == [
        "DP-3"
        "HDMI-A-2"
      ]
      && firedMessages explicit == [ ]
      && explicit.warnings == [ ];

    "a non-string kioskOutputs entry is rejected by the option type" = evalThrows [
      ../modules/roles.nix
      { nixdisplay.roles.kioskOutputs = [ 123 ]; }
    ];

    "the nixosModules.default bundle composes monitors, layouts and roles cleanly" =
      composedClean nixosComposed;

    "the systemManagerModules.default bundle composes monitors, layouts and roles cleanly" =
      composedClean systemManagerComposed;
  };
in
report "roles" results
