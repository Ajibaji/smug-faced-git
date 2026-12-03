# =======================================================================================
# This file contains shell agnostic functions for sourcing into a shell's .*rc file
# =======================================================================================

# MAC ONLY FUNCTIONS
if [[ "$OS" == "MacOS" ]]; then
    # cd to the path of the front Finder window
      cdf() {
        target=`osascript -e 'tell application "Finder" to if (count of Finder windows) > 0 then get POSIX path of (target of front Finder window as text)'`
        if [ "$target" != "" ]; then
          cd "$target"; pwd
        else
          echo 'No Finder window found' >&2
        fi
      }

    # MOVE TO OTHER SCREENS
        # function screen-left () {
        #     osascript -e 'tell application "System Events" to keystroke key code 123 using {control down, shift down}'
        # }
        #
        # function screen-centre () {
        #     osascript -e 'tell application "System Events" to keystroke key code 126 using {control down, shift down}'
        # }
        #
        # function screen-down () {
        #     osascript -e 'tell application "System Events" to keystroke key code 125 using {control down, shift down}'
        # }
        #
        # function screen-max () {
        #     osascript -e 'tell application "System Events" to keystroke key code 36 using {control down, option down}'
        # }

    # DTERM
      if [[ $TERM_PROGRAM = "DTerm" && -x /usr/libexec/path_helper ]]
      then
          eval `/usr/libexec/path_helper -s`
      fi
 
    # KITTY
      function kitty-save () {
        kitty @ ls > ~/kitty-dump.json
        \cat ~/kitty-dump.json | python3 ~/.config/kitty/save-session.py > ~/kitty-session.kitty
      }

      function kitty-restore () {
        if [ -f ~/kitty-session.kitty ]
        then
          kitty --session ~/kitty-session.kitty
          rm -f ~/kitty-session.kitty
        fi
      }

    # PERL
      # eval "$(perl -I$HOME/perl5/lib/perl5 -Mlocal::lib=$HOME/perl5)"

    # SCREEN-RESOLUTION
      function get-focused-monitor-resolution () {
        targetMonitor="$(aerospace list-monitors --format '%{monitor-name}' --focused)"
        [[ "$targetMonitor" = "Built-in Retina Display" ]] && targetMonitor="Color LCD"
        resolution="$(system_profiler -json SPDisplaysDataType | jq -r --arg monitor "$targetMonitor" '.SPDisplaysDataType[].spdisplays_ndrvs[] | select(._name == $monitor)._spdisplays_resolution')"
        echo $resolution | awk '{print $1,$3}'
      }
fi

# AWS SET ENV VARS
  function aws-env () {
    local ROLE=$@
    [[ $SILENT != "true" ]] && echo $ROLE
    PROFILE=${ROLE:-default}
    [[ $SILENT != "true" ]] && echo "Writing $PROFILE environment variables";
    export AWS_ACCESS_KEY_ID=$(aws configure get aws_access_key_id --profile "$PROFILE");
    export AWS_DEFAULT_REGION=$(aws configure get region --profile "$PROFILE");
    export AWS_DEPLOY_PROFILE=$PROFILE
    export AWS_PROFILE=$PROFILE
    export AWS_SECRET_ACCESS_KEY=$(aws configure get aws_secret_access_key --profile "$PROFILE");
    export AWS_SESSION_TOKEN=$(aws configure get aws_session_token --profile "$PROFILE");
    [[ $SILENT != "true" ]] && echo "$PROFILE environment variables exported";
    [[ $SILENT != "true" ]] && echo "AWS_PROFILE=${PROFILE}"
  }

# AZ SET ENV VARS
  function az-env () {
    local json="$(az account show --output json)"
    local client_id="$(echo $json | jq -r '.user.name')"
    local tenant_id="$(echo $json | jq -r '.tenantId')"

    export ARM_TENANT_ID=$tenant_id
    export AZURE_TENANT_ID=$tenant_id
    export ARM_SUBSCRIPTION_ID="$(echo $json | jq -r '.id')"
    if [[ $client_id != *"@"* ]]; then
      export ARM_CLIENT_ID=$client_id
      export AZURE_CLIENT_ID=$client_id
      local client_secret=$(echo "{ \"content\": $(\cat ~/.azure/service_principal_entries.json)}" | jq -r --arg client_id "$client_id" '.content[] | select(.client_id == $client_id).client_secret')
      export ARM_CLIENT_SECRET=$client_secret
      export AZURE_CLIENT_SECRET=$client_secret
    fi
    export TF_VAR_hub_subscription_id=$AZURE_HUB_SUBSCRIPTION_ID
    export TF_VAR_subscription_id=$ARM_SUBSCRIPTION_ID
    export TF_VAR_tenant_id=$ARM_TENANT_ID
    export TF_VAR_storage_access_keys="abc123" # pleaceholder for local development
  }

# fix tabs (mixed tabs and spaces error in eslint)
  function fixtabs () {
    find . -name '*.ts' -type f -exec bash -c 'expand -t 4 "$0" > /tmp/e && mv /tmp/e "$0"' {} \;
  }

# text formatting
  ansi()          { echo -e "\e[${1}m${*:2}\e[0m"; }
  bold()          { ansi 1 "$@"; }
  italic()        { ansi 3 "$@"; }
  underline()     { ansi 4 "$@"; }
  strikethrough() { ansi 9 "$@"; }
  RED="$(tput setaf 1)"
  GREEN="$(tput setaf 2)"
  YELLOW="$(tput setaf 3)"
  BLUE="$(tput setaf 4)"
  MAGENTA="$(tput setaf 5)"
  CYAN="$(tput setaf 6)"
  WHITE="$(tput setaf 7)"
  GRAY="$(tput setaf 8)"
  BOLD="$(tput bold)"
  UNDERLINE="$(tput sgr 0 1)"
  INVERT="$(tput sgr 1 0)"
  NOCOLOR="$(tput sgr0)"

  function printHeader () {
    printf "%${COLUMNS}s\n" `italic $@`— | sed -e 's/ /—/g'
  }

# ls++ ordered, seperated and coloured
  function l () {
    printHeader DIRECTORIES
    ls -lah "${@}" | grep '^d' | sort -f -k 9
    printHeader FILES
    ls -lah "${@}" | grep -v '^d' | grep -v '^t' | sort -f -k 9
  }

# BTM
  function run_btm () {
    local theme='default'
    [[ $CURRENT_THEME == 'LIGHT' ]] && theme='default-light'
    \btm --theme $theme
  }

# KUBERNETES
  # list all resources
  function kkgetall () {
    if [ $@ = '' ]
    then
      echo 'missing parameter'
      return 1
    fi
    for resource in $(kubectl api-resources --namespaced=true -o name --verbs=get)
    do
      if [ ! $resource = 'events.events.k8s.io' ]
      then
        kubectl get $resource -n "$@" --ignore-not-found=true --show-kind=true
      fi
    done
  }

  # remove namespace
  function kkrmns () {
    if [ $@ = '' ]
    then
      echo 'missing parameter'
      return 1
    fi
    local PARAMS=$@
    kubectl delete job,deploy,svc,hpa --all -n $PARAMS
    kubectl delete pvc -n $PARAMS
    kubectl delete ns $PARAMS
  }

  # remove remove all namespace
  function kkrmnsall () {
    for namespace in $(kk get ns | grep "pr---" | awk '{ print $1 }')
    do
      kkrmns $namespace &
    done
  }

# REMOVE LIST OF DIRS RECURSIVELY
  function rmm() {
    local cwd="$PWD"
    if [[ "$cwd" == "/" || "$cwd" == "$HOME" ]]; then
      echo "rmm: refusing to run in '$cwd'" >&2
      return 1
    fi
    local items=$@
    fd -g "{$items}" -t d -u --prune -x echo deleting \; -x rm -rf {}
  }

# SHOW $PATH ENTRIES CLEARLY
  function pathls () {
    echo $PATH | tr ":" "\n"
  }

# SHOW WHICH PATH ENTRIES AN EXECUTABLE APPEARS IN (ORDERED BY POSITION IN $PATH)
  function whichpath () {
    if [ $# -eq 0 ]
    then
      >&2 echo 'Error: Missing parameter'
      echo ''
      echo 'Show which $PATH entry an executable appears in ("/mnt/" entries are skipped).'
      echo '    Example: "whichpath git"'
      return 1
    fi

    pathls | while read line
    do
      if [[ "$line" != "/mnt/"* && -d $line ]]; then
        fd --glob "$@" --type x --type l $line --exact-depth 1
      fi
    done
  }

# SOCKS PROXY
  function socks () {
    case "$@" in
      on) export http_proxy="socks5://127.0.0.1:1234" && echo "PROXY set. Make sure it's enabled in network settings";;
      off) unset http_proxy && echo "PROXY unset";;
      *) echo "Missing parameter. Use 'on' | 'off'";;
    esac
  }

# SPOTIFY_TUI
#  function spt () {
#    TERM=xterm-256color spotify-tui
#  }

# SCRCPY (clone android screen)
  function phone () {
    scrcpy $@
  }

# LAZY-GIT (cd into slected repo)
  function lg () {
    export LAZYGIT_NEW_DIR_FILE=~/.lazygit/newdir
    lazygit "$@"
    if [ -f $LAZYGIT_NEW_DIR_FILE ]; then
      cd "$(cat $LAZYGIT_NEW_DIR_FILE)"
      rm -f $LAZYGIT_NEW_DIR_FILE > /dev/null
    fi
    get-current-theme
  }

# FIND IN FILES
  function fif () {
    OPENER='if [[ $FZF_SELECT_COUNT -eq 0 ]]; then
              nvim {1} +{2}     # No selection. Open the current line in Vim.
            else
              nvim +cw -q {+f}  # Build quickfix list for the selected items.
            fi'
    rm -f /tmp/rg-fzf-{r,f}
    export RG_PREFIX="rg --column --line-number --no-heading --color=always --smart-case --no-ignore --multiline --hidden"
    TRANSFORMER='printf "reload:sleep 0.1; %b %b || true" "$RG_PREFIX" {q}'

    INITIAL_QUERY="${*:-}"
    fzf --disabled --query "$INITIAL_QUERY" \
        --bind "start:reload:$RG_PREFIX {q}" \
        --bind "change:transform:$TRANSFORMER" \
        --bind 'ctrl-t:transform:[[ ! $FZF_PROMPT =~ ripgrep ]] &&
          echo "rebind(change)+change-prompt(ripgrep> )+disable-search+transform-query:echo \{q} > /tmp/rg-fzf-f; cat /tmp/rg-fzf-r" ||
          echo "unbind(change)+change-prompt(fzf> )+enable-search+transform-query:echo \{q} > /tmp/rg-fzf-r; cat /tmp/rg-fzf-f"' \
        --prompt 'ripgrep> ' \
        --delimiter : \
        --input-label ' rg/fzf [CTRL-T]    accept [ALT+CR]    edit [CR] ' \
        --preview 'bat {1} --highlight-line {2}' \
        --bind 'alt-enter:accept' \
        --bind "enter:become:$OPENER"
    get-current-theme
  }

# FIND FILES
  function ff () {
    fd ${*:-} --no-ignore --hidden | fzf \
      --prompt 'Files> ' \
      --input-label ' Files/Directories [CTRL-T] ' \
      --bind 'ctrl-t:transform:[[ ! $FZF_PROMPT =~ Files ]] &&
          echo "change-prompt(Files> )+reload(fd ${*:-})" ||
          echo "change-prompt(Directories> )+reload(fd --type directory)"' \
      --bind "alt-enter:become:[[ -d {} ]] && nvim --cmd 'cd {}' || nvim {}" \
      --preview "[[ -f {} ]] && bat {} || tree -C {}"
    get-current-theme
  }

# Automatic node version switching (FNM)
  function load-nvmrc() {
    if [[ -f .nvmrc && -r .nvmrc ]]
    then
      fnm use
    else
      fnm use default > /dev/null 2>&1
    fi
  }

# YAZI
  function yy() {
	  local tmp="$(mktemp -t "yazi-cwd.XXXXXX")" cwd
	  command yazi "$@" --cwd-file="$tmp"
	  IFS= read -r -d '' cwd < "$tmp"
	  [ "$cwd" != "$PWD" ] && [ -d "$cwd" ] && builtin cd -- "$cwd" && l
	  command rm -f -- "$tmp"
    get-current-theme
  }

# GIT-RELATED FUNCTIONS
  function gcoall() {
    fd '\.git$' -t d -u --strip-cwd-prefix --prune -x echo {//} | parallel --plus --color --tagstring '{:0:20}' git -C '{}' pull
    #TODO: make gco conditional on .git being below a certain size to avoid pulling large repos
  }

# NVIM
  function v() {
    nvim $@
    get-current-theme
  }

# BIGGEST - top 20 largest dirs and files
  function biggest() {
    du -haS . | sort -hr | head -n 20 | sort -k2
  }

# JWT
  function jwt-decode() {
    jq -R 'split(".") |.[0:2] | map(gsub("-"; "+") | gsub("_"; "/") | gsub("%3D"; "=") | @base64d) | map(fromjson)' <<< $1
  }
