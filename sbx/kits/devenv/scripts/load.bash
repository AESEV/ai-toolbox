# shellcheck shell=bash
#
# Loads a project's devenv environment into the current shell through direnv.
#
# Sourced from /etc/sandbox-persistent.sh, so it runs before every Bash command
# and possibly several times per shell. It must therefore:
#   - do nothing, quickly, outside projects whose .envrc contains `use devenv`
#   - never write to stdout, read stdin or fail the calling shell
#   - not run again in the Bash scripts that direnv and devenv start
#
# Variables local to the functions are prefixed, because direnv's output is
# evaluated inside them and may export any name.

# Set _dk_dir to the nearest folder with an .envrc; fail if it doesn't use devenv.
_devenv_kit_find() {
  local _dk_a _dk_b _dk_rest
  _dk_dir=$PWD
  while [[ ! -f $_dk_dir/.envrc ]]; do
    [[ -n $_dk_dir && $_dk_dir != / ]] || return 1
    _dk_dir=${_dk_dir%/*}
  done
  while IFS=$' \t' read -r _dk_a _dk_b _dk_rest || [[ -n $_dk_a ]]; do
    [[ $_dk_a == use && ${_dk_b%%[;#]*} == devenv ]] && return 0
  done 2>/dev/null <"$_dk_dir/.envrc"
  return 1
}

# True if the last load failed less than a minute ago and nothing changed since.
_devenv_kit_failed_recently() {
  local _dk_at _dk_now _dk_file
  [[ -f $_dk_mark ]] || return 1
  read -r _dk_at <"$_dk_mark" || return 1
  printf -v _dk_now '%(%s)T' -1
  [[ $_dk_at =~ ^[0-9]+$ ]] && ((_dk_now - _dk_at < 60)) || return 1
  for _dk_file in .envrc devenv.{nix,yaml,lock} devenv.local.{nix,yaml}; do
    [[ $_dk_dir/$_dk_file -nt $_dk_mark ]] && return 1
  done
  return 0
}

# $1 is "prompt" when called from an interactive prompt, otherwise empty.
_devenv_kit_load() {
  local _dk_dir _dk_out _dk_old _dk_state _dk_log _dk_mark _dk_rc=0

  # Inside a manually started `devenv shell`
  [[ -n ${DEVENV_ROOT:-} && -z ${DIRENV_DIR:-} ]] && return 0

  if ! _devenv_kit_find; then
    # Unload when an interactive shell leaves the project. Scripts keep the
    # environment they were started with.
    if [[ ${1:-} == prompt && -n ${DIRENV_DIR:-} && -n ${_DEVENV_KIT_PATH:-} ]]; then
      _dk_out=$(cd / && _DEVENV_KIT_ACTIVE=1 direnv export bash </dev/null)
      eval "$_dk_out"
      unset _DEVENV_KIT_PATH
    fi
    return 0
  fi
  command -v direnv >/dev/null || return 0

  _dk_state=${XDG_CACHE_HOME:-${HOME:-/tmp}/.cache}/devenv-kit
  [[ -d $_dk_state ]] || mkdir -p "$_dk_state" 2>/dev/null
  # One log per project, named after its path (its end, if very long)
  _dk_log=${_dk_dir//\//%}
  [[ ${#_dk_log} -le 200 ]] || _dk_log=${_dk_log: -200}
  _dk_log=$_dk_state/$_dk_log
  _dk_mark=$_dk_log.failed
  _dk_log=$_dk_log.log
  [[ -w $_dk_state ]] || _dk_log=/dev/null

  if [[ -z ${DEVENV_ROOT:-} ]] && _devenv_kit_failed_recently; then
    [[ ${1:-} == prompt ]] ||
      echo "devenv-kit: environment of $_dk_dir still not loaded, using the normal shell (log: $_dk_log)" >&2
    return 0
  fi

  # direnv returns quickly, printing nothing, if the environment is loaded and
  # its files are unchanged.
  _dk_old=$PATH
  if [[ ${1:-} == prompt ]]; then
    _dk_out=$(_DEVENV_KIT_ACTIVE=1 direnv export bash </dev/null) || _dk_rc=$?
  else
    _dk_out=$(_DEVENV_KIT_ACTIVE=1 timeout -k 5 90 \
      direnv export bash </dev/null 2>|"$_dk_log") || _dk_rc=$?
  fi
  [[ -z $_dk_out ]] || eval "$_dk_out"

  if [[ $_dk_rc -eq 0 && -n ${DEVENV_ROOT:-} ]]; then
    if [[ -n $_dk_out ]]; then
      # Remember what was put in front of PATH
      [[ -z ${_DEVENV_KIT_PATH:-} ]] || _dk_old=${_dk_old#"$_DEVENV_KIT_PATH:"}
      export _DEVENV_KIT_PATH=${PATH%":$_dk_old"}
    elif [[ -n ${_DEVENV_KIT_PATH:-} && :$PATH: != *":$_DEVENV_KIT_PATH:"* ]]; then
      # Something reset PATH after loading. Claude Code does this: it restores
      # a saved PATH after BASH_ENV has run, then sources this file again.
      export PATH=$_DEVENV_KIT_PATH:$PATH
    fi
    [[ ! -f $_dk_mark ]] || rm -f "$_dk_mark"
    return 0
  fi

  # A parent shell already reported this failure
  [[ $_dk_rc -eq 0 && -z $_dk_out ]] && return 0
  if [[ ${1:-} != prompt ]]; then
    if [[ $_dk_rc -eq 124 ]]; then
      echo "devenv-kit: loading $_dk_dir took over 90 seconds; run 'devenv shell -- true' to finish building it" >&2
    fi
    echo "devenv-kit: environment of $_dk_dir not loaded, using the normal shell (log: $_dk_log)" >&2
    [[ ! -r $_dk_log ]] || tail -n 5 "$_dk_log" >&2
  fi
  # Don't delay the next attempt if the project only needs approval
  if ! grep -qs 'is blocked' "$_dk_log" && [[ -w $_dk_state ]]; then
    printf '%(%s)T\n' -1 >|"$_dk_mark"
  fi
  return 0
}

_devenv_kit_prompt() {
  local _dk_status=$?
  _devenv_kit_load prompt || :
  return "$_dk_status"
}

if [[ -z ${_DEVENV_KIT_ACTIVE:-} && -z ${DIRENV_IN_ENVRC:-} ]]; then
  if [[ $- == *i* ]]; then
    # Interactive shells load and unload at the prompt, following `cd`
    if [[ ${PROMPT_COMMAND:-} != *_devenv_kit_prompt* ]]; then
      PROMPT_COMMAND="_devenv_kit_prompt${PROMPT_COMMAND:+;$PROMPT_COMMAND}"
    fi
  else
    _devenv_kit_load || :
  fi
fi
:
