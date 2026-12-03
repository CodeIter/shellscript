#!/usr/bin/env -S bash -euo pipefail

# @author Muhammad Amin Boubaker (https://github.com/codeiter)
# @license MIT

set -euo pipefail

readonly VERSION="4.1.1"
readonly SCRIPT_NAME="${BASH_SOURCE##*/}"

# Default BARE_DIR
BARE_DIR="${BARE_DIR:-${XDG_DATA_HOME:-${HOME}/.local/share}/gitbares}"

# Function to display usage
usage() {
    echo "Usage:"
    echo "  ${SCRIPT_NAME} [options] [name] <command> [args]"
    echo "  ${SCRIPT_NAME/-/ } [options] [name] <command> [args]"
}
description() {
    echo "This script is a powerful tool for managing your dotfiles using bare Git repositories. By leveraging the version control capabilities of Git, it allows you to keep your configuration files (dotfiles) synchronized across multiple systems and maintain a record of changes made to them."
    echo
    echo "At its core, the script utilizes a bare repository to separate your working directory from the repository itself. This design choice prevents accidental modifications to tracked files, ensuring the integrity of your dotfiles."
    echo
    echo "The script provides a range of commands to manage bare Git repositories, including:"
    echo
    echo "  * Initialize: Create a new bare repository for your project."
    echo "  * Cloning: Clone and manage existing bare repositories."
    echo "  * Operate: Perform various operations on bare repositories, including adding, committing, and pushing changes, as well as managing branches and tags."
    echo
    echo "When using the script, you'll need to specify the name of the bare repository, referred to as the '<name>' parameter. This name serves as an identifier for the repository within the '\${BARE_DIR}' directory. For example, if '\${BARE_DIR}' is set to '~/.local/share/gitbares' and the name is ''mydotfiles'', the bare repository will be located at '~/.local/share/gitbares/mydotfiles'."
    echo
    echo "You can customize the script's behavior by overriding the working tree directory using the '--workdir' option or by setting the '\${GIT_WORK_TREE:-}' environment variable. This is particularly useful when managing dotfiles, as you may want to specify a specific directory (e.g., '~') as the working tree. Similarly, you can override the bare repository directory using the '--baredir' option. If neither is specified, the script will use the default '\${BARE_DIR}', which follows the XDG Base Directory Specification by defaulting to '\${XDG_DATA_HOME}/gitbares' or '~/.local/share/gitbares' if '\${XDG_DATA_HOME}' is not set. The working tree defaults to the current directory ('\${PWD}')."
    echo
    echo "The script also sets the '\${GIT_DIR}' environment variable to point to the path of the bare repository, based on the '\${BARE_DIR}' and the specified repository name."
    echo
    echo "To preserve the working tree directory across script invocations, you can use the --save flag. This flag saves the working tree directory to a file named 'worktree.env' located in the bare repository directory (e.g., '\${GIT_DIR}/worktree.env'). By using the --save flag, you can easily reuse the working tree directory in future script runs, ensuring that your dotfiles are always properly managed and synchronized."
}
help() {
    usage
    echo
    echo "Description:"
    echo
    description
    echo
    echo "Options:"
    echo
    echo "  --help, -h                         show this help message"
    echo "  --version, -v                      show script version (${VERSION})"
    echo
    echo "  -b, --baredir=<path>               Override default bare repo directory (default: ~/.local/share/gitbares)"
    echo "  -w, --workdir=<path>               Override default working tree directory (default: \${GIT_WORK_TREE:-} or \${PWD})"
    echo "  -s, --save                         Save working tree directory if set by '--workdir'"
    echo
    echo "Commands:"
    echo
    echo "  <name> init"
    echo "    Initialize a new bare repository in the specified directory."
    echo "    Usage: ${SCRIPT_NAME/-/ } <name> init [git init options]"
    echo
    echo "  <name> clone"
    echo "    Clone an existing Git repository as a bare repository."
    echo "    Usage: ${SCRIPT_NAME/-/ } <name> clone <URL> [git clone options]"
    echo
    echo "  <name> mirror"
    echo "    Clone a repository as a bare mirror, which includes all refs and tags."
    echo "    Usage: ${SCRIPT_NAME/-/ } <name> mirror <URL> [git clone options]"
    echo
    echo "  <name> extract"
    echo "    Clone a bare repository to a specified local directory and set up remotes."
    echo "    Usage: ${SCRIPT_NAME/-/ } <name> extract <path> [git clone options]"
    echo
    echo "  <name> untracked"
    echo "    Toggle showing untracked files in git status (on/off)."
    echo "    Usage: ${SCRIPT_NAME/-/ } <name> untracked [on|off]"
    echo
    echo "  <name> worktreenv"
    echo "    Display the worktree.env file for the specified bare repository."
    echo "    Usage: ${SCRIPT_NAME/-/ } <name> worktreenv"
    echo
    echo "  <name> stats"
    echo "    Display statistics about the specified bare repository (commits, branches, tags)."
    echo "    Usage: ${SCRIPT_NAME/-/ } <name> stats"
    echo
    echo "  <name> ls"
    echo "    List the files and directories in the specified bare repository."
    echo "    Usage: ${SCRIPT_NAME/-/ } <name> ls"
    echo
    echo "  <name> delete"
    echo "    Remove the specified bare repository from the file system."
    echo "    Usage: ${SCRIPT_NAME/-/ } <name> delete"
    echo
    echo "  <name> rename"
    echo "    Rename the specified bare repository to a new name."
    echo "    Usage: ${SCRIPT_NAME/-/ } <name> rename <new_name>"
    echo
    echo "  <name> repl"
    echo "    Run git commands in REPL mode with GIT_DIR and GIT_WORK_TREE."
    echo "    Usage: ${SCRIPT_NAME/-/ } <name> repl"
    echo
    echo "  <name> shell"
    echo "    Run shell with GIT_DIR and GIT_WORK_TREE."
    echo "    Usage: ${SCRIPT_NAME/-/ } <name> shell [shell command] [shell options]"
    echo
    echo "  <name> [git subcommand]"
    echo "    Execute any Git command on the specified bare repository."
    echo "    Usage: ${SCRIPT_NAME/-/ } <name> [git subcommand] [git options]"
    echo
    echo "  list"
    echo "    List all bare repositories available in the BARE_DIR directory."
    echo "    Usage: ${SCRIPT_NAME/-/ } list"
    echo
    echo "  search"
    echo "    Search for bare repositories that match the specified query in their name or path."
    echo "    Usage: ${SCRIPT_NAME/-/ } search <query>"
    echo
    echo "Environments:"
    echo
    echo "  BARE_DIR                           Directory where bare repositories are stored (default: ~/.local/share/gitbares)"
    echo "  GIT_WORK_TREE                      Working tree directory for Git operations (default: \${PWD})"
    echo
    echo "Files and Directories:"
    echo
    echo "  \${BARE_DIR}                         Directory for all bare repositories"
    echo "  \${BARE_DIR}/<name>                  Directory for the specified bare repository \${GIT_DIR}"
    echo "  \${GIT_DIR}/worktree.env             File containing the working tree directory for the bare repository"
    echo
    echo "Exit Codes:"
    echo
    echo "  0                                  Success"
    echo "  1                                  Error"
    echo
    echo "Examples:"
    echo
    echo "  ${SCRIPT_NAME/-/ } -s -w ~ dotfiles init"
    echo "  ${SCRIPT_NAME/-/ } -s -w ~ dotfiles clone git@github.com:username/dotfiles.git"
    echo
    echo "  ${SCRIPT_NAME/-/ } dotfiles untracked # optional: default to no"
    echo "  ${SCRIPT_NAME/-/ } dotfiles add ~/.bashrc"
    echo "  ${SCRIPT_NAME/-/ } dotfiles commit -m 'Update bashrc'"
    echo "  ${SCRIPT_NAME/-/ } dotfiles addask -r # Interactive add & commit"
    echo
    echo "  ${SCRIPT_NAME/-/ } dotfiles remote origin git@github.com:username/dotfiles.git"
    echo "  ${SCRIPT_NAME/-/ } dotfiles fetch"
    echo "  ${SCRIPT_NAME/-/ } dotfiles pull origin main"
    echo "  ${SCRIPT_NAME/-/ } dotfiles push -u origin main"
    echo
    echo "See Also:"
    echo
    echo "  git(1)                             Git command-line interface"
    echo
}

# Check if at least one command is provided
if [ $# -lt 1 ]; then
    help
    exit 1
fi

# Parse command-line options using a for loop
while [ $# -gt 0 ]; do
    case "${1:-}" in
        -h|--help)
            help
            exit 0
            ;;
        -v|--version)
            echo "${SCRIPT_NAME} version ${VERSION}"
            exit 0
            ;;
        -b=*|--bare=*|--baredir=*|--bare-dir=*)
            BARE_DIR="${1#*=}"
            ;;
        -w=*|--work=*|--workdir=*|--work-dir=*|--worktree=*|--work-tree=*)
            GIT_WORK_TREE="${1#*=}"
            ;;
        -s|--save|--save-workdir|--save-work-dir|--save-worktree|--save-work-tree)
            SAVE_GIT_WORK_TREE="true"
            ;;
        -b|--bare|--baredir|--bare-dir)
            if [[ -n "${2:-}" ]] && [[ "${2:-}" != -* ]] && [[ -d "${2:-}" ]] ; then
                BARE_DIR="${2:-}"
                shift
            else
                >&2 echo "Error: Option -b requires a valid directory as a value."
                usage
                exit 1
            fi
            ;;
        -w|--work|--workdir|--work-dir|--worktree|--work-tree)
            if [[ -n "${2:-}" ]] && [[ "${2:-}" != -* ]] && [[ -d "${2:-}" ]] ; then
                GIT_WORK_TREE="${2:-}"
                shift
            else
                >&2 echo "Error: Option -w requires a valid directory as a value."
                usage
                exit 1
            fi
            ;;
        *)
            # Break the loop if we encounter a non-option argument
            break
            ;;
    esac
    shift
done

# Save work tree directory into bare repository
save_work_tree() {
    # Exit early unless saving is enabled, the work tree is set, and the bare repo exists
    [ -n "${SAVE_GIT_WORK_TREE:-}" ] || return 0
    [ -z "${GIT_WORK_TREE_IS_UNSET:-}" ] || return 0
    [ -d "${GIT_DIR}" ] || return 0

    # Store $HOME with regex metacharacters backslash-escaped, for use in sed patterns
    local home="$(sed -sure 's~([\~\\(){}[\]|&?+*^$.])~\\\1~g' <<< "${HOME}")"
    # Rewrite GIT_WORK_TREE so a leading copy of $HOME (saved in $home) becomes the text "${HOME}", keeping any trailing slash
    local wt="$(sed -sure 's~^'"${home}"'(/|$)~${HOME}\1~' <<< "${GIT_WORK_TREE:-}")"
    echo "GIT_WORK_TREE=\"${wt}\"" > "${WORKTREE_FILE}"
}

# Function to source the worktree environment file
source_work_tree() {
    # Check if the worktree.env file exists and source it
    if [ -f "${WORKTREE_FILE}" ]; then
        source "${WORKTREE_FILE}"
    fi
}

mkdir -p "${BARE_DIR}"

if [ -z "${GIT_WORK_TREE:-}" ] ; then
  GIT_WORK_TREE="${PWD}"
  GIT_WORK_TREE_IS_UNSET="true"
fi

REPO_NAME=""

if ! [[ "${1:-}" =~ ^(list|search)$ ]] ; then
    REPO_NAME="${1:-}"
    REPO_NAME="${REPO_NAME%.git}"
    [ $# -gt 0 ] && shift
fi

# Repo name can "search" or "list"
REPO_NAME="${REPO_NAME#\\}"

if [ -z "${REPO_NAME}" ] && ! [[ "${1:-}" =~ ^(list|search)$ ]] ; then
    >&2 echo "Repository name must not be empty."
    exit 1
fi
if [[ "${REPO_NAME}" == */* ]] ; then
    >&2 echo "Invalid repository name: ${REPO_NAME}"
    exit 1
fi

# Get the command
COMMAND="${1:-}"
[ $# -gt 0 ] && shift

export GIT_DIR="${BARE_DIR}/${REPO_NAME}.git"
export WORKTREE_FILE="${GIT_DIR}/worktree.env"
export GIT_WORK_TREE

# Only set the global default branch name to "main" if none is configured yet
if ! git config --global --get init.defaultBranch > /dev/null 2>&1 ; then
    git config --global init.defaultBranch main
fi

case "${COMMAND}" in

    init)
        # Create the directory if it doesn't exist
        mkdir -vp "${GIT_DIR}"

        # Initialize the bare repository without any work tree in the environment
        env -u GIT_WORK_TREE git init --bare "${@}"

        # Disable showing untracked files in git status
        git config --local status.showUntrackedFiles no

        # Save work tree directory into bare repository
        save_work_tree

        echo "Initialized bare repository at '${GIT_DIR}' with name '${REPO_NAME}'"

        ;;

    clone)
        if [ $# -lt 1 ]; then
            usage
            exit 1
        fi

        REPO_URL="${1:-}"
        shift

        # Check if the repository already exists
        if [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' already exists in '${BARE_DIR}'."
            exit 1
        fi

        # Clone the repository as a bare repository without any work tree in the environment
        env -u GIT_WORK_TREE git clone "${@}" --bare "${REPO_URL}" "${GIT_DIR}"

        # Disable showing untracked files in git status
        git config --local status.showUntrackedFiles no

        # Save work tree directory into bare repository
        save_work_tree

        echo "Cloned repository from '${REPO_URL}' to bare repository at '${GIT_DIR}' with name '${REPO_NAME}'"

        ;;

    mirror)
        if [ $# -lt 1 ]; then
            usage
            exit 1
        fi

        REPO_URL="${1:-}"
        shift

        # Check if the repository already exists
        if [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' already exists in '${BARE_DIR}'."
            exit 1
        fi

        # Mirror the repository to a bare repository without any work tree in the environment
        env -u GIT_WORK_TREE git clone "${@}" --mirror "${REPO_URL}" "${GIT_DIR}"

        # Disable showing untracked files in git status
        git config --local status.showUntrackedFiles no

        # Save work tree directory into bare repository
        save_work_tree

        echo "Mirrored repository from '${REPO_URL}' to bare repository at '${GIT_DIR}' with name '${REPO_NAME}'"

        ;;

    extract)
        if [ $# -lt 1 ]; then
            usage
            exit 1
        fi

        CLONE_DIR="${1:-}"
        shift

        # Check if the repository exists
        if ! [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Load the saved work tree, then persist it before running Git
        source_work_tree
        save_work_tree

        # Clone the repository

        # Clone the bare repository to a non-bare repository (working directory) without any work tree in the environment
        env -u GIT_WORK_TREE git clone "${@}" "${GIT_DIR}" "${CLONE_DIR}"
        # Retrieve remotes from the bare repository
        bare_remotes=$(git remote) # expected one or multiple remote names
        # Retrieve remote name from clone dir
        clone_dir_remote=$(git --work-tree="${CLONE_DIR}" --git-dir="${CLONE_DIR}/.git" remote) # expected "origin" or one custom remote name
        # Loop through each remote in the bare repository
        for remote in ${bare_remotes}; do
            # Get the URL of the remote in the bare repository
            remote_url=$(git remote get-url "${remote}")
            if [ "${remote}" == "${clone_dir_remote}" ]; then
                git --work-tree="${CLONE_DIR}" --git-dir="${CLONE_DIR}/.git" remote add "${remote}0" "${remote_url}"
            else
                # For all other remotes, add them to the cloned repository
                git --work-tree="${CLONE_DIR}" --git-dir="${CLONE_DIR}/.git" remote add "${remote}" "${remote_url}"
            fi
        done

        # Fetch all clone dir remotes
        git --work-tree="${CLONE_DIR}" --git-dir="${CLONE_DIR}/.git" fetch --all

        echo "Extracted repository from bare repository '${REPO_NAME}' at '${GIT_DIR}' to repository '${CLONE_DIR}'"

        ;;

    untracked|toggle-untracked)
        # Check if the repository exists
        if ! [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Load the saved work tree, then persist it before running Git
        source_work_tree
        save_work_tree

        # Get optional new setting
        NEW_SETTING="${1:-}"

        # Get current setting
        CURRENT_SETTING=$(git config --local status.showUntrackedFiles)

        # Toggle untracked files
        if [[ -z "${NEW_SETTING}" ]] ; then
            if [[ "${CURRENT_SETTING,,}" =~ ^(false|off|no|n)$ ]] ; then
                NEW_SETTING="normal"
            elif [[ "${CURRENT_SETTING,,}" =~ ^(true|on|yes|y)$ ]] ; then
                NEW_SETTING="no"
            elif [[ "${CURRENT_SETTING,,}" =~ ^(normal|all)$ ]] ; then
                NEW_SETTING="no"
            else
                NEW_SETTING="no"
            fi
        fi

        # Fix new setting
        if [[ "${NEW_SETTING,,}" =~ ^(false|off|no|n)$ ]] ; then
            NEW_SETTING="no"
        elif [[ "${NEW_SETTING,,}" =~ ^(true|on|yes|y)$ ]] ; then
            NEW_SETTING="normal"
        elif [[ "${NEW_SETTING,,}" == normal ]] ; then
            NEW_SETTING="normal"
        elif [[ "${NEW_SETTING,,}" == all ]] ; then
            NEW_SETTING="all"
        else
            NEW_SETTING="no"
        fi

        git config --local status.showUntrackedFiles "${NEW_SETTING}"
        echo "Untracked files are now set to '${NEW_SETTING}' for repository '${REPO_NAME}'."

        ;;

    worktreenv|worktree.env)
        # Check if the repository exists
        if ! [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Persist work tree
        save_work_tree

        # Display the worktree env file of the bare repository
        if [[ -f "${WORKTREE_FILE}" ]] ; then
            if command -v bat &> /dev/null; then
              command bat "${WORKTREE_FILE}"
            elif command -v batcat &> /dev/null; then
              command batcat "${WORKTREE_FILE}"
            else
              command cat "${WORKTREE_FILE}"
            fi
        else
            >&2 echo "Error: worktree environment file not found: ${WORKTREE_FILE}"
            exit 1
        fi

        ;;

    stats)
        # Check if the repository exists
        if ! [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Load the saved work tree, then persist it before running Git
        source_work_tree
        save_work_tree

        echo "Repository: ${REPO_NAME}"
        echo "Path: ${GIT_DIR}"

        # Commit-based statistics need at least one commit to exist
        if ! git rev-parse --verify -q --all >/dev/null 2>&1 ; then
            echo "No commits yet. Add and commit files to see statistics."
            echo "Object store:"
            git --no-pager count-objects -vH
            exit 0
        fi

        echo "Commits: $(git rev-list --count HEAD 2>/dev/null || echo 0)"
        echo "All commits: $(git rev-list --count --all)"
        echo "Branches: $(git for-each-ref --format='%(refname)' refs/heads | wc -l)"
        echo "Tags: $(git for-each-ref --format='%(refname)' refs/tags | wc -l)"
        echo "Object store:"
        git --no-pager count-objects -vH

        echo "Number of commits per author:"
        git --no-pager shortlog -sn HEAD | sed -sure "s~^~    ~"
        echo "Number of commits per author (all branches):"
        git --no-pager shortlog -sn --all | sed -sure "s~^~    ~"

        ;;

    ls)
        # Check if the repository exists
        if ! [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Save work tree directory into bare repository
        save_work_tree

        # Display the repository
        command ls --group-directories-first --color=auto -FA "${GIT_DIR}"

        ;;

    delete)
        if [[ -z "${REPO_NAME}" ]] ; then
            >&2 echo "Repository name is required."
            exit 1
        fi
        # Check if the repository exists
        if ! [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Ask for confirmation before deleting
        >&2 printf "Delete git bare repository '%s'? [y/N] " "${GIT_DIR}"
        read -r answer
        case "${answer}" in
            y|Y|yes|YES)
                ;;
            *)
                >&2 echo "Aborted. Nothing was deleted."
                exit 0
                ;;
        esac

        # Delete the repository
        rm -rf "${GIT_DIR}" \
        && >&2 echo "Git bare repository removed: '${GIT_DIR}'"

        ;;

    rename)
        if [ $# -lt 1 ]; then
            usage
            exit 1
        fi
        NEW_NAME="${1:-}"
        OLD_REPO_DIR="${GIT_DIR}"
        NEW_REPO_DIR="${BARE_DIR}/${NEW_NAME}.git"

        # Validate the new name
        if [ -z "${NEW_NAME}" ] || [[ "${NEW_NAME}" == */* ]] ; then
            >&2 echo "Invalid repository name: '${NEW_NAME}'."
            exit 1
        fi
        # Check if the repository exists
        if [ ! -d "${OLD_REPO_DIR}" ]; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi
        if [ -d "${NEW_REPO_DIR}" ]; then
            >&2 echo "Repository '${NEW_NAME}' already exist in '${BARE_DIR}'."
            exit 1
        fi

        # Rename the repository
        if ! mv -v "${OLD_REPO_DIR}" "${NEW_REPO_DIR}"; then
            >&2 echo "Failed to rename repository from '${REPO_NAME}' to '${NEW_NAME}'."
            exit 1
        fi

        echo "Renamed repository from '${REPO_NAME}' to '${NEW_NAME}'."

        # Save work tree directory into bare repository
        save_work_tree

        ;;

    list)
        for repo in "${BARE_DIR}"/*; do
            if [ -d "${repo}" ]; then
                name="$(basename "${repo}")"
                name="${name%.git}"
                printf "%s %s\n" "${name} ${repo}"
            fi
        done

        ;;

    search)
        if [ $# -lt 1 ]; then
            usage
            exit 1
        fi
        QUERY="${1:-}"

        if [ -z "${QUERY}" ]; then
            >&2 echo "Search term must not be empty."
            exit 1
        fi

        # Search for repositories whose name contains the query (literal match)
        shopt -s nocasematch
        for repo in "${BARE_DIR}"/*; do
            [ -d "${repo}" ] || continue
            name="$(basename "${repo}")"
            name="${name%.git}"
            if [[ "${name}" == *"${QUERY}"* ]]; then
                printf '%s %s\n' "${name}" "${repo}"
            fi
        done
        shopt -u nocasematch

        ;;

    shell)

        SHELL_CMD="${SHELL:-bash}"
        SHELL_ARG=()
        if [[ -n "${1:-}" ]] ; then
            SHELL_CMD="${1:-}"
            shift
        fi
        if [[ -z "${1:-}" ]] ; then
            if [[ "${SHELL_CMD##*/}" == "bash" ]] ; then
                SHELL_ARG=("-o" "pipefail")
            fi
        else
            SHELL_ARG=("${@}")
        fi

        # Check that a repository name was given and that the repository exists
        if [[ -z "${REPO_NAME}" ]] ; then
            >&2 echo "No repository name given."
            exit 1
        fi
        # Check if the repository exists
        if ! [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Load the saved work tree, then persist it before starting the shell
        source_work_tree
        save_work_tree

        export GIT_BARE_REPO="${REPO_NAME}"
        printf "GIT_DIR='%s'\n" "${GIT_DIR}"
        printf "GIT_WORK_TREE='%s'\n" "${GIT_WORK_TREE}"
        if [[ "${GIT_WORK_TREE_IS_UNSET:-}" == "true" ]]; then
            echo "Note: GIT_WORK_TREE was not set, so it defaults to the current directory."
        fi
        printf "You're in a bare-repo shell session for '%s'. Type 'exit' to leave.\n" "${REPO_NAME}"

        # Open a shell with GIT_DIR and GIT_WORK_TREE exported
        exec "${SHELL_CMD}" "${SHELL_ARG[@]}"

        ;;

    repl)
        # Check if the repository exists
        if [[ ! -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Load the saved work tree, then persist it before running Git
        source_work_tree
        save_work_tree

        echo "Enter Git commands (type 'exit' to quit)."
        while true ; do
            # Ctrl+D (end of input) leaves the loop instead of spinning
            read -r -p "git> " line || break
            line="${line#git }"

            [[ -z "${line}" ]] && continue

            if [[ "${line}" =~ ^(exit|close|bye|break)$ ]]; then
                break
            elif [[ "${line}" =~ ^(m|multiline)$ ]]; then
                cache_dir="${XDG_CACHE_HOME:-${HOME}/.cache}/git-bares"
                mkdir -p "${cache_dir}"
                file="$(mktemp -p "${cache_dir}" git-repl-XXXXXX)"

                echo "Enter Git commands, end with Ctrl+D."
                cat > "${file}"

                while IFS= read -r cmd || [[ -n "${cmd}" ]]; do
                    cmd="${cmd#git }"
                    [[ -z "${cmd}" ]] && continue

                    echo "git> git ${cmd}"
                    read -ra args <<< "${cmd}"
                    git "${args[@]}" < /dev/tty && git_status=0 || git_status=$?
                    if (( git_status != 0 )); then
                        echo "Git exit status: ${git_status}"
                        break
                    fi
                done < "${file}"

                rm -f -- "${file}"
                continue
            fi

            read -ra args <<< "${line}"
            git "${args[@]}" && git_status=0 || git_status=$?
            if (( git_status != 0 )); then
                echo "Git exit status: ${git_status}"
            fi
        done

        ;;

    *)
        if [[ -z "${COMMAND}" ]]; then
            usage
            exit 1
        fi

        # Check if the repository exists
        if [[ ! -d "${GIT_DIR}" ]]; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Load the saved work tree, then persist it before running Git
        source_work_tree
        save_work_tree

        # Run the Git command and return its exit status
        exec git "${COMMAND}" "${@}"

        ;;

esac
