# Log debug messages to the log file
log_debug() {
    # Usage: log_debug "message" "optional data"
    local msg="$1"
    local data="$2"
    local logfile="${KOLLZSH_LOG_FILE:-/tmp/kollzsh_debug.log}"
    {
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] $msg"
        if [[ -n "$data" ]]; then
            echo "Data: $data"
        fi
        echo "----------------------------------------"
    } >> "$logfile"
}
# Validate all required tools and Ollama server
validate_required() {
    check_command "jq" || return 1
    check_command "fzf" || return 1
    check_command "curl" || return 1
    check_command "$KOLLZSH_PYTHON3" python3 || return 1
    check_ollama_running || return 1
    return 0
}
#!/usr/bin/env zsh

# Function to detect the operating system
detect_os() {
    case "$(uname -s)" in
        Linux*)     echo "linux";;
        Darwin*)    echo "mac";;
        CYGWIN*)    echo "windows";;
        MINGW*)     echo "windows";;
        *)          echo "unknown";;
    esac
}

# Function to get OS-specific package manager command
get_package_manager_install_cmd() {
    local os=$(detect_os)
    case "$os" in
        "linux")
            if command -v apt-get &> /dev/null; then
                echo "sudo apt-get install -y"
            elif command -v dnf &> /dev/null; then
                echo "sudo dnf install -y"
            elif command -v yum &> /dev/null; then
                echo "sudo yum install -y"
            elif command -v pacman &> /dev/null; then
                echo "sudo pacman -S --noconfirm"
            else
                echo "unknown"
            fi
            ;;
        "mac")
            if command -v brew &> /dev/null; then
                echo "brew install"
            else
                echo "unknown"
            fi
            ;;
        *)
            echo "unknown"
            ;;
    esac
}

# Function to check if a command exists and suggest installation
check_command() {
    local cmd="$1"
    local package_name="${2:-$1}"  # Use first argument as package name if second is not provided
    
    if ! command -v "$cmd" &> /dev/null; then
        local install_cmd=$(get_package_manager_install_cmd)
        if [ "$install_cmd" = "unknown" ]; then
            echo "🚨 $cmd not found! Please install it manually."
        else
            echo "🚨 $cmd not found! You can install it with: $install_cmd $package_name"
        fi
        return 1
    fi
    return 0
}

# Function to check if Ollama is running
check_ollama_running() {
    local os=$(detect_os)
    case "$os" in
        "linux"|"mac")
            if ! pgrep -f ollama &> /dev/null; then
                if [ "$os" = "mac" ]; then
                    echo "🚨 Ollama server not running! Start it with: brew services start ollama"
                else
                    echo "🚨 Ollama server not running! Start it with: sudo systemctl start ollama"
                fi
                return 1
            fi
            ;;
        *)
            echo "🚨 Unsupported operating system for Ollama"
            return 1
            ;;
    esac
    return 0
}
