# SPDX-License-Identifier: MIT OR Apache-2.0
# Evaluates home/kanshi.nix for real and proves the kanshi surface: whether the module stays
# silent when disabled, the assertions it fires when enabled, the exact text it renders into
# `~/.config/kanshi/config`, and the user service it declares.
#
# WHY THIS EXISTS. `nix flake check` never evaluates `homeManagerModules`, so the kanshi module
# had no automated check at all — a wrong separator, a dropped `Hz`, an inverted transform or a
# `disable` line that still carried a mode would only ever show up as a screen doing the wrong
# thing. Every fixture below is paired with the failure it guards against: a mode spelled with
# and without `Hz`, a transform that must pass through verbatim, a disabled output that must
# stand alone.
{
  pkgs,
  lib ? pkgs.lib,
}:
let
  support = import ./support.nix { inherit pkgs lib; };
  inherit (support)
    evalHomeWith
    evalHomeThrows
    firedMessages
    countMatching
    report
    ;

  exmon = {
    make = "Example Corp";
    model = "EX-MON-1";
    serial = "SN0000001";
  };

  # Evaluate the kanshi module together with the monitor registry and the layouts table, the
  # only composition that exercises its cross-references.
  withHome =
    mon: lay: dyn:
    evalHomeWith [
      ../modules/monitors.nix
      ../modules/layouts.nix
      ../home/kanshi.nix
      {
        nixdisplay.monitors = mon;
        nixdisplay.layouts = lay;
        nixdisplay.dynamicOutputs = dyn;
      }
    ];

  textOf = cfg: cfg.xdg.configFile."kanshi/config".text;

  # The clause `home/kanshi.nix` throws when a profile output names a monitor slug the registry
  # does not declare. That throw happens while rendering the config text, so it is only visible
  # when the text is forced.
  textThrows =
    mon: lay: dyn:
    evalHomeThrows [
      ../modules/monitors.nix
      ../modules/layouts.nix
      ../home/kanshi.nix
      {
        nixdisplay.monitors = mon;
        nixdisplay.layouts = lay;
        nixdisplay.dynamicOutputs = dyn;
      }
    ];

  disabledCfg = withHome { } { } { enable = false; };

  emptyProfilesCfg = withHome { } { } {
    enable = true;
    profiles = [ ];
  };

  # An aliased monitor addressed by identity must trip the assertion; the same monitor addressed
  # by connector must not.
  aliasedMon = exmon // {
    aliases = [
      {
        make = "Example Corp";
        model = "EX-MON-1 (USB-C)";
        serial = "SN0000001";
      }
    ];
  };
  aliasedByIdentityCfg =
    withHome { aliased = aliasedMon; }
      {
        desk = {
          description = "aliased panel by identity";
          outputs = [ { monitor = "aliased"; } ];
        };
      }
      {
        enable = true;
        profiles = [ "desk" ];
      };
  aliasedByConnectorCfg =
    withHome { aliased = aliasedMon; }
      {
        desk = {
          description = "aliased panel by connector";
          outputs = [
            {
              connector = "DP-1";
              match = "connector";
            }
          ];
        };
      }
      {
        enable = true;
        profiles = [ "desk" ];
      };

  # The main rendering fixture. Every output below is chosen to pin one rendering rule; the
  # layouts assertions (monitors.nix and layouts.nix) must stay silent on all of them or the
  # text assertions would be proving a config the module system itself rejected, so the fixture
  # is shaped to satisfy those too: enabled outputs all positioned (all-or-nothing), no overlaps.
  renderedCfg =
    withHome
      {
        exmon1 = exmon;
        panel = {
          make = "LG Display";
          model = "0x0576";
        };
      }
      {
        desk = {
          description = "Docked at the desk: one 4K panel, one portrait panel, laptop panel off.";
          outputs = [
            {
              monitor = "exmon1";
              mode = "3840x2160@60";
              position = {
                x = 720;
                y = 0;
              };
              scale = 1.5;
              transform = "normal";
            }
            {
              connector = "DP-2";
              match = "connector";
              mode = "1920x1080@59.951Hz";
              position = {
                x = 3280;
                y = 0;
              };
            }
            {
              connector = "DP-3";
              match = "connector";
              mode = "2560x1440";
              position = {
                x = 720;
                y = 2160;
              };
            }
          ];
        };
        undocked = {
          description = "Undocked: the internal panel alone.";
          # Addressed by connector, not by identity: this panel has no serial, so monitors.nix
          # rightly rejects identity matching for it. The `Unknown` identity rendering is proven
          # by the `panel` monitor's own derived identifier instead.
          outputs = [
            {
              connector = "eDP-1";
              match = "connector";
              mode = "1920x1080@60";
              position = {
                x = 0;
                y = 0;
              };
            }
          ];
        };
        turned = {
          description = "Portrait panel, counter-clockwise ninety.";
          outputs = [
            {
              connector = "DP-1";
              match = "connector";
              mode = "1920x1080@60";
              transform = "90";
              position = {
                x = 0;
                y = 0;
              };
            }
          ];
        };
        turned271 = {
          description = "Portrait panel, counter-clockwise two-seventy.";
          outputs = [
            {
              connector = "DP-1";
              match = "connector";
              mode = "1920x1080@60";
              transform = "270";
              position = {
                x = 0;
                y = 0;
              };
            }
          ];
        };
        dockedOff = {
          description = "Docked, laptop panel off.";
          outputs = [
            {
              monitor = "exmon1";
              mode = "3840x2160@60";
              position = {
                x = 0;
                y = 0;
              };
            }
            {
              connector = "eDP-1";
              match = "connector";
              enable = false;
              mode = "1920x1080@60";
              position = {
                x = 0;
                y = 0;
              };
              scale = 2;
            }
          ];
        };
      }
      {
        enable = true;
        profiles = [
          "desk"
          "undocked"
          "turned"
          "turned271"
          "dockedOff"
        ];
      };

  tolerantCfg =
    withHome { exmon1 = exmon; }
      {
        desk = {
          description = "One panel.";
          outputs = [
            {
              monitor = "exmon1";
              mode = "1920x1080@60";
              position = {
                x = 0;
                y = 0;
              };
            }
          ];
        };
        other = {
          description = "The other arrangement.";
          outputs = [
            {
              connector = "DP-9";
              match = "connector";
              mode = "1920x1080@60";
              position = {
                x = 0;
                y = 0;
              };
            }
          ];
        };
      }
      {
        enable = true;
        profiles = [
          "desk"
          "other"
        ];
        tolerateUnknownOutputs = true;
      };

  # ── MODELINE FIXTURES ────────────────────────────────────────────────────────────────────────
  # The neutral 1080p60 modeline with positive sync polarity, shaped as in layout-geometry.
  exModeline = "148.50 1920 2008 2052 2200 1080 1084 1089 1125 +hsync +vsync";

  modelinedLayout = {
    description = "A panel reachable only by a custom modeline.";
    outputs = [
      {
        connector = "DP-1";
        match = "connector";
        modeline = exModeline;
      }
    ];
  };

  # An enabled modelined output in a profile layout: kanshi has no `modeline` directive, so this
  # must be refused at evaluation rather than rendered without it.
  modelinedProfileCfg = withHome { exmon1 = exmon; } { modelinedDesk = modelinedLayout; } {
    enable = true;
    profiles = [ "modelinedDesk" ];
  };

  # The same modelined layout declared but NOT named in `profiles`: the compositor translators
  # still use its modeline, and kanshi never sees it, so nothing may fire.
  modelinedUnprofiledCfg =
    withHome { exmon1 = exmon; }
      {
        desk = {
          description = "One plain panel.";
          outputs = [
            {
              connector = "DP-9";
              match = "connector";
              mode = "1920x1080@60";
              position = {
                x = 0;
                y = 0;
              };
            }
          ];
        };
        modelinedDesk = modelinedLayout;
      }
      {
        enable = true;
        profiles = [ "desk" ];
      };

  # A DISABLED modelined output in a profile layout: `renderOutput` short-circuits it to a bare
  # `disable` line where the modeline is never consulted, so the kanshi.nix decision is that this
  # does NOT fire. This fixture pins that exemption and the bare disable rendering.
  modelinedDisabledCfg =
    withHome { exmon1 = exmon; }
      {
        dockedOff = {
          description = "Docked, custom-mode panel off.";
          outputs = [
            {
              monitor = "exmon1";
              mode = "1920x1080@60";
              position = {
                x = 0;
                y = 0;
              };
            }
            {
              connector = "DP-2";
              match = "connector";
              enable = false;
              modeline = exModeline;
            }
          ];
        };
      }
      {
        enable = true;
        profiles = [ "dockedOff" ];
      };

  svc = renderedCfg.systemd.user.services.kanshi;

  idxOf =
    needle: text:
    let
      lines = lib.splitString "\n" text;
      hits = lib.imap0 (i: l: if lib.hasInfix needle l then i else null) lines;
      found = builtins.filter (v: v != null) hits;
    in
    if found == [ ] then null else lib.head found;

  # Find the rendered line for one output criteria, so assertions can pin that line alone rather
  # than the whole file.
  lineWith =
    needle: text: lib.findFirst (l: lib.hasInfix needle l) "<missing>" (lib.splitString "\n" text);

  results = {
    # ── DISABLED BY DEFAULT ────────────────────────────────────────────────────────────────
    "disabled by default writes no config file" = disabledCfg.xdg.configFile == { };
    "disabled by default declares no user service" = disabledCfg.systemd.user.services == { };
    "disabled by default fires no assertions" = firedMessages disabledCfg == [ ];

    # ── EMPTY PROFILES ASSERTION ───────────────────────────────────────────────────────────
    "enabling with no profiles fires the empty-profiles assertion exactly once" =
      countMatching "names no profiles" (firedMessages emptyProfilesCfg) == 1;

    # ── ALIASED MONITOR ASSERTION ──────────────────────────────────────────────────────────
    "a profile addressing an aliased monitor by identity fires the aliases assertion once" =
      countMatching "declares `aliases`" (firedMessages aliasedByIdentityCfg) == 1;

    "the aliases assertion names the monitor slug" =
      let
        m = lib.head (firedMessages aliasedByIdentityCfg);
      in
      lib.hasInfix "aliased" m;

    "a connector-matched output referencing no aliased monitor does not trip the aliases assertion" =
      countMatching "declares `aliases`" (firedMessages aliasedByConnectorCfg) == 0;

    # ── MODELINE ASSERTION ───────────────────────────────────────────────────────────────────
    "an enabled modelined output in a profile layout fires the modeline assertion exactly once" =
      countMatching "modeline" (firedMessages modelinedProfileCfg) == 1;

    "the modeline assertion names the offending layout and the kanshi remedy" =
      let
        m = lib.head (firedMessages modelinedProfileCfg);
      in
      lib.hasInfix "modelinedDesk" m && lib.hasInfix "kanshi" m;

    "a modelined layout not named in profiles fires no modeline assertion" =
      countMatching "modeline" (firedMessages modelinedUnprofiledCfg) == 0;

    "a disabled modelined output in a profile layout fires no modeline assertion" =
      countMatching "modeline" (firedMessages modelinedDisabledCfg) == 0;

    "a disabled modelined output renders a standalone disable line with no modeline token" =
      lib.hasInfix ''output "DP-2" disable'' (textOf modelinedDisabledCfg)
      && !lib.hasInfix "modeline" (textOf modelinedDisabledCfg)
      && !lib.hasInfix "148.50" (textOf modelinedDisabledCfg);

    # ── RENDERED CONFIG TEXT ───────────────────────────────────────────────────────────────
    # Identity-matched: the monitor's derived identifier, mode normalised to `...Hz`,
    # comma-separated position, scale and transform all present on one line.
    "an identity-matched output renders its derived identifier with normalised mode, comma position, scale and transform" =
      lib.hasInfix ''output "Example Corp EX-MON-1 SN0000001" enable mode 3840x2160@60Hz position 720,0 scale 1.500000 transform normal'' (
        textOf renderedCfg
      );

    # A registry monitor with a null serial derives the `Unknown` identity exactly as
    # monitors.nix defines it. It carries no output in a profile here because an unidentifiable
    # panel must be addressed by connector, never by identity.
    "a monitor with no serial derives an Unknown identity" =
      renderedCfg.nixdisplay.monitors.panel.identifier == "LG Display 0x0576 Unknown";

    # An already-`Hz`-suffixed rate must not grow a second `Hz`.
    "an Hz-suffixed mode is not double-suffixed" =
      lib.hasInfix "mode 1920x1080@59.951Hz" (textOf renderedCfg)
      && !lib.hasInfix "HzHz" (textOf renderedCfg);

    # A rate-less mode stays rate-less.
    "a rate-less mode stays rate-less" = lib.hasInfix "mode 2560x1440 " (textOf renderedCfg);

    # Counter-clockwise transforms pass through verbatim — kanshi does no interpretation, so
    # 90 must never be inverted to 270 or vice versa. Each assertion is anchored to its own
    # profile block: both profiles render on DP-1, so searching the combined text for the bare
    # tokens would still pass if the two values were swapped.
    "a 90 transform passes through verbatim" =
      lib.hasInfix "profile turned {\n\toutput \"DP-1\" enable mode 1920x1080@60Hz position 0,0 transform 90" (
        textOf renderedCfg
      );
    "a 270 transform passes through verbatim" =
      lib.hasInfix "profile turned271 {\n\toutput \"DP-1\" enable mode 1920x1080@60Hz position 0,0 transform 270" (
        textOf renderedCfg
      );

    # A disabled output stands alone: `disable` and nothing else on its line, even though the
    # layout entry carried a mode, a position and a scale.
    "a disabled output renders a standalone disable line" = lib.hasInfix ''output "eDP-1" disable'' (
      textOf renderedCfg
    );

    "the disable line carries no mode, position, scale or transform" =
      let
        l = lineWith ''output "eDP-1" disable'' (textOf renderedCfg);
      in
      !lib.hasInfix "mode" l
      && !lib.hasInfix "position" l
      && !lib.hasInfix "scale" l
      && !lib.hasInfix "transform" l;

    # Profile header comment and `profile <name> {` header, in declared order.
    "each profile renders its description comment and header" =
      lib.hasInfix "# Docked at the desk: one 4K panel, one portrait panel, laptop panel off." (
        textOf renderedCfg
      )
      && lib.hasInfix "profile desk {" (textOf renderedCfg)
      && lib.hasInfix "# Undocked: the internal panel alone." (textOf renderedCfg)
      && lib.hasInfix "profile undocked {" (textOf renderedCfg);

    "profiles render in declared order" =
      let
        t = textOf renderedCfg;
        iDesk = idxOf "profile desk" t;
        iUndocked = idxOf "profile undocked" t;
        iTurned = idxOf "profile turned" t;
      in
      iDesk != null && iUndocked != null && iTurned != null && iDesk < iUndocked && iUndocked < iTurned;

    # `tolerateUnknownOutputs = false` (the default) omits the absorb line entirely.
    "tolerateUnknownOutputs off omits the absorb line" =
      !lib.hasInfix "...output *" (textOf renderedCfg);

    # `tolerateUnknownOutputs = true` appends it inside every rendered profile — two profiles
    # in this fixture, so the token must appear exactly twice, once per profile, and each
    # occurrence must be the tab-indented absorb line.
    "tolerateUnknownOutputs on appends the absorb line to every profile" =
      let
        lines = lib.filter (l: lib.hasInfix "...output *" l) (lib.splitString "\n" (textOf tolerantCfg));
      in
      lib.length lines == 2 && lib.all (l: lib.hasPrefix "\t...output *" l) lines;

    # The composed fixture itself must be clean: monitors.nix and layouts.nix assertions silent,
    # so the text above was rendered from a valid layout.
    "the rendering fixture fires no assertions from the composed modules" =
      firedMessages renderedCfg == [ ] && firedMessages tolerantCfg == [ ];

    # ── SYSTEMD USER SERVICE ───────────────────────────────────────────────────────────────
    "the kanshi service is PartOf the graphical session" =
      svc.Unit.PartOf == [ "graphical-session.target" ];

    "the kanshi service is After the graphical session" =
      svc.Unit.After == [ "graphical-session.target" ];

    "the kanshi service is WantedBy the graphical session" =
      svc.Install.WantedBy == [ "graphical-session.target" ];

    "the kanshi service is Type=simple" = svc.Service.Type == "simple";
    "the kanshi service ExecStart is the bare kanshi name" = svc.Service.ExecStart == "kanshi";
    "the kanshi service restarts on failure" = svc.Service.Restart == "on-failure";
    "the kanshi service declares no ExecReload" = !(svc.Service ? ExecReload);

    # ── FAIL-CLOSED THROWS ─────────────────────────────────────────────────────────────────
    # A profile naming a layout that was never declared throws while rendering.
    "a profile naming an undeclared layout throws" = textThrows { exmon1 = exmon; } { } {
      enable = true;
      profiles = [ "no-such-layout" ];
    };

    # A profile output referencing a monitor slug absent from the registry throws while
    # rendering its identity criteria.
    "a profile output naming an undeclared monitor throws" =
      textThrows { }
        {
          desk = {
            description = "references a missing panel";
            outputs = [ { monitor = "ghost"; } ];
          };
        }
        {
          enable = true;
          profiles = [ "desk" ];
        };
  };
in
report "dynamic outputs" results
