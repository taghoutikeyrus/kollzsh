# default shortcut as Ctrl-o
(( ! ${+KOLLZSH_HOTKEY} )) && typeset -g KOLLZSH_HOTKEY='^o'
# default ollama model as qwen2.5-coder:3b
(( ! ${+KOLLZSH_MODEL} )) && typeset -g KOLLZSH_MODEL='qwen2.5-coder:3b'
# default response number as 5
(( ! ${+KOLLZSH_COMMAND_COUNT} )) && typeset -g KOLLZSH_COMMAND_COUNT='5'
# default ollama server host
(( ! ${+KOLLZSH_URL} )) && typeset -g KOLLZSH_URL='http://localhost:11434'
# default ollama time to keep the server alive
(( ! ${+KOLLZSH_KEEP_ALIVE} )) && typeset -g KOLLZSH_KEEP_ALIVE='1h'
# default python3 path
(( ! ${+KOLLZSH_PYTHON3} )) && typeset -g KOLLZSH_PYTHON3='python3'

# Source utility functions
source "${0:A:h}/utils.zsh"

# Set up logging with proper permissions
KOLLZSH_LOG_FILE="/tmp/kollzsh_debug.log"
touch "$KOLLZSH_LOG_FILE"
chmod 666 "$KOLLZSH_LOG_FILE"
fzf_kollzsh() {
  setopt extendedglob
  validate_required
  if [ $? -eq 1 ]; then
    return 1
  fi

  KOLLZSH_USER_QUERY=$BUFFER
  zle end-of-line
  zle reset-prompt
  print
  print -u1 "👻 Please wait..."

  log_debug "Raw Ollama response:" "$KOLLZSH_RESPONSE"

  # Export necessary environment variables to be used by the python script
  export KOLLZSH_URL
  export KOLLZSH_COMMAND_COUNT
  export KOLLZSH_MODEL
  export KOLLZSH_KEEP_ALIVE

  # Get absolute path to the script directory
  PLUGIN_DIR=${${(%):-%x}:A:h}

  local max_retries=3
  local attempt=1
  local json_leakage=1
  local KOLLZSH_COMMANDS

  while [ $attempt -le $max_retries ]; do
    KOLLZSH_COMMANDS=$( "$KOLLZSH_PYTHON3" "$PLUGIN_DIR/ollama_util.py" "$KOLLZSH_USER_QUERY")
    # Check for JSON leakage in full output
    if [[ "$KOLLZSH_COMMANDS" == \{* ]] || [[ "$KOLLZSH_COMMANDS" == *'name": "get_shell_command_tool"'* ]]; then
      log_debug "JSON leakage detected in full output (attempt $attempt)" "$KOLLZSH_COMMANDS"
      ((attempt++))
      continue
    fi
    # For menu fallback, check each item
    local IFS=$'\0'
    local -a arr
    arr=(${(ps:\0:)KOLLZSH_COMMANDS})
    json_leakage=0
    for cmd in "$arr[@]"; do
      if [[ "$cmd" == \{* ]] || [[ "$cmd" == *'name": "get_shell_command_tool"'* ]]; then
        log_debug "JSON leakage detected in command output (attempt $attempt)" "$cmd"
        json_leakage=1
        break
      fi
    done
    if [ $json_leakage -eq 1 ]; then
      ((attempt++))
      continue
    fi
    # If we get here, no JSON leakage detected
    break
  done

  if [ $json_leakage -eq 1 ]; then
    echo "Error: Invalid response from backend (JSON leakage detected after $max_retries attempts)."
    return 1
  fi

  log_debug "Extracted commands:" "$KOLLZSH_COMMANDS"
  tput cuu 1 # cleanup waiting message

  # Use echo to pipe the commands to fzf
  if [ "${KOLLZSH_USE_FZF:-1}" -eq 1 ]; then
    # Convert nulls to newlines for fzf
    KOLLZSH_SELECTED=$(print -rn -- "$KOLLZSH_COMMANDS" | tr '\0' '\n' | fzf --ansi --height=~10 --cycle)
  else
    # Native Zsh menu fallback
    local IFS=$'\0'
    local -a arr
    arr=(${(ps:\0:)KOLLZSH_COMMANDS})
    echo "Select a command:"
    local i=1
    local -a display_arr
    for cmd in "$arr[@]"; do
      # Replace real newlines with \n for display
      display_cmd="${cmd//$'\n'/\\n}"
      echo "$i) $display_cmd"
      display_arr+=("$display_cmd")
      ((i++))
    done
    echo -n "Enter number (1-${#arr[@]}): "
    read -r selection
    if [[ "$selection" =~ ^[0-9]+$ ]] && [ "$selection" -ge 1 ] && [ "$selection" -le ${#arr[@]} ]; then
      # Restore real newlines in the selected command (replace \n with real newline)
      KOLLZSH_SELECTED="${arr[$((selection-1))]}"
      KOLLZSH_SELECTED="${KOLLZSH_SELECTED//\\n/$'\n'}"
    else
      KOLLZSH_SELECTED=""
    fi
  fi

  if [ -n "$KOLLZSH_SELECTED" ]; then
    BUFFER="$KOLLZSH_SELECTED"
    CURSOR=${#BUFFER}  # Move cursor to end of buffer
    # Ensure we're not accepting the line
    zle -R
    zle reset-prompt
    log_debug "Selected command:" "$KOLLZSH_SELECTED"
  else
    log_debug "No command selected"
  fi
  return 0
}

autoload -U fzf_kollzsh
zle -N fzf_kollzsh
bindkey "$KOLLZSH_HOTKEY" fzf_kollzsh
