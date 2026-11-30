# jpolo's keyboard layout, one definition for ares (NixOS) and athena (macOS).
#
#   mkConfig { defcfg = "..."; swapAltWin = bool; }  ->  kanata .kbd text
#
# Home row (hold; tap types the letter):
#   caps  Esc / control layer (hjkl = arrows, f/g = Hyper+F/G, / = Hyper+S,
#         the rest Ctrl+key). Hyper (Ctrl+Alt+Cmd+Shift) is bound by nothing
#         else: Homerow uses it on athena (caps+f = click hints, like f in
#         Tridactyl; caps+/ = search by text, like /; caps+g = scroll mode).
#         Hyper+/ itself never reaches Homerow on macOS, hence Hyper+S.
#   a ;   Ctrl
#   s l   Super (ares) / Cmd (athena): l+w closes, k+l+<n> changes workspace
#   d     tmux layer   (right hand: windows 1-9 on the numpad shape, ...)
#   k     numpad layer (left hand: 7 8 9 / 4 5 6 / 1 2 3, z = 0)
#         held alone it becomes a held k (key repeat, scrolling in less/vim)
#   .     symbols layer (mostly left hand)
#
# The two number layers mirror each other: the hand that holds picks the
# target, the other hand types the number on the same numpad shape.
#   hold k (+ l) + left-hand number  ->  workspace N   (Super+N)
#   hold d       + right-hand number ->  tmux window N (Alt+N, tmux.nix)
#
# swapAltWin: ares' laptop has Win next to the space bar's left neighbour
# swapped (Super must sit beside the space bar). The Mac already has Cmd
# there, so it needs no swap. This replaces xkb's altwin:swap_alt_win.
#
# lFullscreen (athena): l held + f sends Cmd+Ctrl+F (AeroSpace fullscreen,
# Super+F on ares) while the real Cmd+F stays Find. The rest of the held l
# is plain Cmd; inside the numpad layer l stays plain Cmd too, so k+l+<n>
# still changes workspace.
#
# capsSpace: what Caps+Space sends. Ctrl+Space (LazyVim) by default; athena
# uses it to switch input source (US <-> Spanish), since its external
# keyboard has no Globe key. Ctrl+Space stays on a/; held + Space.
#
# macMediaKeys (athena): kanata re-sends every key through its virtual
# keyboard, which macOS treats as a plain PC keyboard, so the MacBook's top
# row would type F1-F12 instead of brightness/volume. This maps it back to
# the Apple silicon row (brightness, Mission Control, Spotlight, dictation,
# Do Not Disturb, media, volume); fn held gives the real F1-F12. fn itself
# still goes out, so the Globe key keeps working.
#
# shiftCmdLang (athena): Shift+Cmd pressed together and released with no
# other key sends Hyper+Space, which macOS uses for "next input source"
# (ares toggles the layout with Shift + the key left of the space bar).
# Either order works; with a third key (Cmd+Shift+H...) nothing changes.
{
  defcfg,
  swapAltWin,
  lFullscreen ? false,
  capsSpace ? "C-spc",
  macMediaKeys ? false,
  shiftCmdLang ? false,
}: let
  lalt = if swapAltWin then "lmet" else "_";
  lmet =
    if swapAltWin
    then "lalt"
    else if shiftCmdLang
    then "@cmd_ln"
    else "_";
  lsft = if shiftCmdLang then "@sft_ln" else "_";

  fKeys = "f1 f2 f3 f4 f5 f6 f7 f8 f9 f10 f11 f12";
  # The F-key row of each layer (nothing at all without macMediaKeys)
  topRow = layer:
    if !macMediaKeys
    then ""
    else if layer == "src"
    then "${fKeys} fn"
    else if layer == "qwerty"
    then "brdn brup mctl sls dtn dnd prev pp next mute vold volu @fn_fk"
    else if layer == "fkeys"
    then "${fKeys} _"
    else "_ _ _ _ _ _ _ _ _ _ _ _ _";
in ''
  (defcfg
    process-unmapped-keys yes
  ${defcfg}
  )

  (defsrc
    ${topRow "src"}
    esc  1    2    3    4    5    6    7    8    9    0    -    =    bspc
    tab  q    w    e    r    t    y    u    i    o    p    [    ]    \
    caps a    s    d    f    g    h    j    k    l    ;    '    ret
    lsft z    x    c    v    b    n    m    ,    .    /    rsft
    lctl lmet lalt           spc            ralt rctl
  )

  (defalias
    ctl_esc (tap-hold-release 200 200 esc (layer-while-held control))
    a_ctl   (tap-hold-release 300 300 a lctl)
    s_met   (tap-hold-release 300 300 s lmet)
    d_tmux  (tap-hold-release 300 300 d (layer-while-held tmux))
    ;; Hold k with no other key for 300 ms: a plain held k (repeat).
    ;; k + a key pressed and released before that: the numpad layer, which
    ;; then stays while k is held. Tap-then-hold (kk) repeats at once.
    k_num   (tap-hold-release-timeout 200 300 k (layer-while-held numpad) k)
    l_met   ${if lFullscreen
      then "(tap-hold-release 300 300 l (multi lmet (layer-while-held lcmd)))"
      else "(tap-hold-release 300 300 l lmet)"}
    scl_ctl (tap-hold-release 200 200 ; lctl)
    dot_sym (tap-hold-release 300 300 . (layer-while-held symbols))
    ${if macMediaKeys then "fn_fk   (multi fn (layer-while-held fkeys))" else ""}
    ${if shiftCmdLang then ''
      ;; Cmd held: a lone tap of Shift (Cmd still down) sends the rest of
      ;; Hyper+Space; held, or with another key, it is just Shift. Same the
      ;; other way round.
      cmd_ln  (multi lmet (layer-while-held cmd_held))
      sft_ln  (multi lsft (layer-while-held sft_held))
      sft_tap (tap-hold-release 200 200 C-A-S-spc lsft)
      cmd_tap (tap-hold-release 200 200 C-A-M-spc lmet)
    '' else ""}
  )

  (deflayer qwerty
    ${topRow "qwerty"}
    _    _    _    _    _    _    _    _    _    _    _    _    _    _
    _    _    _    _    _    _    _    _    _    _    _    _    _    _
    @ctl_esc @a_ctl @s_met @d_tmux _ _ _ _ @k_num @l_met @scl_ctl _ _
    ${lsft}    _    _    _    _    _    _    _    _    @dot_sym _ _
    _    ${lmet} ${lalt}         _              _    _
  )

  (deflayer control
    ${topRow "control"}
    C-esc C-1 C-2 C-3 C-4 C-5 C-6 C-7 C-8 C-9 C-0 C-min C-eql C-bspc
    C-tab C-q C-w C-e C-r C-t C-y C-u C-i C-o C-p C-lbrc C-rbrc C-bksl
    caps  C-a C-s C-d C-A-M-S-f C-A-M-S-g left down up right C-scln C-apo C-ret
    _     C-z C-x C-c C-v C-b C-n C-m C-comm C-. C-A-M-S-s _
    _     _   _              ${capsSpace}          _    _
  )

  ${if macMediaKeys then ''
    ;; fn held: the real F1-F12 (the rest as in the base layer)
    (deflayer fkeys
      ${topRow "fkeys"}
      _    _    _    _    _    _    _    _    _    _    _    _    _    _
      _    _    _    _    _    _    _    _    _    _    _    _    _    _
      _    _    _    _    _    _    _    _    _    _    _    _    _
      _    _    _    _    _    _    _    _    _    _    _    _
      _    _    _              _              _    _
    )
  '' else ""}
  ${if shiftCmdLang then ''
    (deflayer cmd_held
      ${topRow "cmd_held"}
      _    _    _    _    _    _    _    _    _    _    _    _    _    _
      _    _    _    _    _    _    _    _    _    _    _    _    _    _
      _    _    _    _    _    _    _    _    _    _    _    _    _
      @sft_tap _ _    _    _    _    _    _    _    _    _    _
      _    _    _              _              _    _
    )
    (deflayer sft_held
      ${topRow "sft_held"}
      _    _    _    _    _    _    _    _    _    _    _    _    _    _
      _    _    _    _    _    _    _    _    _    _    _    _    _    _
      _    _    _    _    _    _    _    _    _    _    _    _    _
      _    _    _    _    _    _    _    _    _    _    _    _
      _    @cmd_tap _            _              _    _
    )
  '' else ""}
  ;; Left hand types digits; l stays the Super/Cmd hold (k+l+n = workspace)
  (deflayer numpad
    ${topRow "numpad"}
    _    _    _    _    _    _    _    _    _    _    _    _    _    _
    _    _    7    8    9    A-t  _    _    _    _    _    _    _    _
    _    _    4    5    6    _    _    _    _    ${if lFullscreen then "lmet" else "_   "} _    _    _
    _    0    1    2    3    _    _    _    _    _    _    _
    _    _    _              _              _    _
  )
  ${if lFullscreen then ''
    ;; Held l (Cmd, still held underneath): only f changes, to Ctrl+F
    (deflayer lcmd
      ${topRow "lcmd"}
      _    _    _    _    _    _    _    _    _    _    _    _    _    _
      _    _    _    _    _    _    _    _    _    _    _    _    _    _
      _    _    _    _    C-f  _    _    _    _    _    _    _    _
      _    _    _    _    _    _    _    _    _    _    _    _
      _    _    _              _              _    _
    )
  '' else ""}
  ;; Right hand drives tmux (bindings in home/programs/tmux.nix):
  ;;   u i o / j k l / m , .  windows 7 8 9 / 4 5 6 / 1 2 3
  ;;   h ;  previous / next window    n  new window
  ;;   y    zoom pane                 p  sesh (switch session)
  ;;   left hand: f hints to copy (thumbs), g jump in copy mode,
  ;;              x extract lines/words (extrakto), t = F12 (outer tmux
  ;;              on/off when nesting; any keyboard, unlike the top row)
  (deflayer tmux
    ${topRow "tmux"}
    _    _    _    _    _    _    _    _    _    _    _    _    _    _
    _    _    _    _    _    f12  A-z  A-7  A-8  A-9  A-s  _    _    _
    _    _    _    _    A-S-f A-S-g A-comm A-4 A-5 A-6 A-.  _    _
    _    _    A-S-x _    _    _    A-c  A-1  A-2  A-3  _    _
    _    _    _              _              _    _
  )

  ;; Held with the right ring finger, so the symbols sit mostly on the left:
  ;;   q w e r t  ! @ # $ %        y u i o p   ( [ ] ) =
  ;;   a s d f g  ^ & * ( )        h j k l ;   + { } - _
  ;;   z x c v b  ` ~ \ | <        n m ,       > " '
  (deflayer symbols
    ${topRow "symbols"}
    _    _    _    _    _    _    _    _    _    _    _    _    _    _
    _    S-1  S-2  S-3  S-4  S-5  S-9  lbrc rbrc S-0  eql  _    _    _
    _    S-6  S-7  S-8  S-9  S-0  S-eql S-lbrc S-rbrc min S-min _ _
    _    grv  S-grv bksl S-bksl S-comm S-. S-apo apo _ _ _
    _    _    _              _              _    _
  )
''
