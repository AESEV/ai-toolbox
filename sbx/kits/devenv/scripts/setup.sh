#!/bin/bash
#
# Runs once as the agent user while the sandbox is created. Problems are
# reported but never stop the creation.

lib=/usr/local/lib/devenv-kit
workspace=${WORKSPACE_DIR:-}
export HOME=${HOME:-/home/agent} USER=${USER:-agent}

warn() { echo "devenv-kit: $*" >&2; }

# Append a block to a file unless it already mentions the loader.
add_loader() {
  local file=$1 newline=
  grep -qsF "$lib/load.bash" "$file" && return 0
  # Don't join a last line that lacks its newline
  [[ -s $file && -n $(tail -c 1 "$file") ]] && newline=$'\n'
  {
    echo "$newline# Load the devenv environment of the current project"
    echo "if [ -n \"\${BASH_VERSION:-}\" ] && [ -r $lib/load.bash ]; then . $lib/load.bash; fi"
  } 2>/dev/null >>"$file" || warn "cannot write $file, automatic loading is off there"
}

# Every non-interactive Bash command sources this file.
add_loader "${DEVENV_KIT_ENV_FILE:-/etc/sandbox-persistent.sh}"
# ~/.bashrc sources it too, but may set PROMPT_COMMAND afterwards.
add_loader "$HOME/.bashrc"

# devenv would otherwise look this key up at cachix.org, which is not allowed.
keys=${XDG_DATA_HOME:-$HOME/.local/share}/devenv/cachix_trusted_keys.json
if [[ ! -e $keys ]]; then
  {
    mkdir -p "${keys%/*}" &&
      echo '{"devenv": "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="}' >"$keys"
  } || warn "cannot write $keys"
fi

if [[ $workspace != /?* || ! -d $workspace ]]; then
  warn "no workspace folder, so no project is approved for automatic loading"
  exit 0
fi

# Approve projects in the workspace folder, and nowhere else. The trailing slash
# matters: direnv compares plain text, so /work would also match /work-other.
config=${XDG_CONFIG_HOME:-$HOME/.config}/direnv/direnv.toml
if [[ -e $config ]]; then
  warn "$config already exists, leaving it unchanged"
else
  prefix=${workspace%/}/
  prefix=${prefix//\\/\\\\}
  prefix=${prefix//\"/\\\"}
  {
    mkdir -p "${config%/*}" &&
      printf '[whitelist]\nprefix = ["%s"]\n' "$prefix" >"$config"
  } || warn "cannot write $config"
fi

# Build the project's environment now, so that the agent starts with it ready.
if grep -qsE '^[[:space:]]*use[[:space:]]+devenv([[:space:];#]|$)' "$workspace/.envrc"; then
  echo "devenv-kit: building the environment of $workspace"
  if ! (
    cd "$workspace" &&
      out=$(_DEVENV_KIT_ACTIVE=1 timeout -k 10 1800 direnv export bash </dev/null) &&
      [[ $out == *DEVENV_ROOT=* ]]
  ); then
    warn "building the environment failed; the agent will start in a normal shell"
  fi
fi
exit 0
