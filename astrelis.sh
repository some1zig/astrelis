#!/system/bin/sh
# androfetch - no getprop, no bash, one printf
# reads props from build.prop files directly, not the getprop binary

# get prop from text files - no getprop needed
prop() {
  # try all build.prop locations, first match wins
  for f in /system/build.prop /vendor/build.prop /product/build.prop /odm/build.prop /system_ext/build.prop; do
    if [ -f "$f" ]; then
      v=$(grep "^$1=" "$f" 2>/dev/null | head -n 1 | cut -d= -f2-)
      if [ -n "$v" ]; then
        printf '%s' "$v"
        return 0
      fi
    fi
  done
  # fallback: try to pull it out of /dev/__properties__ raw
  # __properties__ is binary, but strings are still in there null-separated
  # tr turns nulls into newlines, grep finds it
  if [ -f /dev/__properties__ ]; then
    v=$(tr '\0' '\n' </dev/__properties__ 2>/dev/null | grep -A1 "^$1$" | tail -n 1)
    printf '%s' "$v"
    return 0
  fi
}

# shell via process tree, not $SHELL
get_shell() {
  pid=$PPID
  while [ "$pid" -gt 1 ]; do
    if [ -f "/proc/$pid/comm" ]; then
      c=$(cat "/proc/$pid/comm")
      case "$c" in
      sh | bash | dash | ash | zsh | fish | mksh | ksh | csh | tcsh | nu | elvish | xonsh)
        printf '%s' "$c"
        return 0
        ;;
      esac
    fi
    pid=$(cut -d' ' -f4 "/proc/$pid/stat" 2>/dev/null)
    [ -z "$pid" ] && break
  done
  printf '%s' "${SHELL##*/}"
}

# one printf. ONE.
printf '%s\n' \
  "       ╲ ▁▂▂▂▁ ╱" \
  "       ▄███████▄       $(whoami)@localhost" \
  "      ▄██ ███ ██▄      -----------------" \
  "     ▄███████████▄     OS: Android $(prop ro.build.version.release)" \
  "  ▄█ ▄▄▄▄▄▄▄▄▄▄▄▄▄ █▄  Host: $(prop ro.product.manufacturer) $(prop ro.product.model)" \
  "  ██ █████████████ ██  Kernel: $(uname -r)" \
  "  ██ █████████████ ██  Uptime: $(cut -d' ' -f1 /proc/uptime)s" \
  "  ██ █████████████ ██  Shell: $(get_shell)" \
  "     █████████████     Chipset: $(prop ro.board.platform)" \
  "      ███████████      CPU: $(grep Hardware /proc/cpuinfo | cut -d: -f2-)" \
  "       ██     ██" \
  "       ██     ██"
