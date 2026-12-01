#!/usr/bin/env -S bash -euo pipefail

# @author Muhammad Amin Boubaker (https://github.com/codeiter)
# @license MIT

# TODO add subcommand : exec -s|--shell='bash -eo pipefail' [shell files]...
#                       add git dir and work dir to git command that is without explicit git dir and work dir
# TODO add subcommand : shell <shell cmd> <shel args>

set -euo pipefail
read -p " kkkk "
read -p " kkkk "
read -p " 3 kkkk "

readonly VERSION="1.1.1"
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
    echo "    Usage: ${SCRIPT_NAME/-/ } <name> init"
    echo
    echo "  <name> clone"
    echo "    Clone an existing Git repository as a bare repository."
    echo "    Usage: ${SCRIPT_NAME/-/ } <name> clone [git clone options] <URL>"
    echo
    echo "  <name> mirror"
    echo "    Clone a repository as a bare mirror, which includes all refs and tags."
    echo "    Usage: ${SCRIPT_NAME/-/ } <name> mirror [git clone options] <URL>"
    echo
    echo "  <name> extract"
    echo "    Clone a bare repository to a specified local directory and set up remotes."
    echo "    Usage: ${SCRIPT_NAME/-/ } <name> extract [git clone options] <path>"
    echo
    echo "  <name> replicate"
    echo "    Clone a bare repository to another location and set up remotes as a mirror."
    echo "    Usage: ${SCRIPT_NAME/-/ } <name> replicate [git clone options] <path>"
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
    echo "  list"
    echo "    List all bare repositories available in the BARE_DIR directory."
    echo "    Usage: ${SCRIPT_NAME/-/ } list"
    echo
    echo "  search"
    echo "    Search for bare repositories that match the specified query in their name or path."
    echo "    Usage: ${SCRIPT_NAME/-/ } search <query>"
    echo
    echo "  <name> addask"
    echo "    Interactively add files to the repository with options to commit them."
    echo "    Usage: ${SCRIPT_NAME/-/ } <name> addask [--yes] [--recursive] [--add] [--commit] [DIR]"
    echo "    Options:"
    echo "      --yes, -y"
    echo "        Automatically answer 'yes' to prompts."
    echo "      --recursive, -r"
    echo "        Recursively add files in subdirectories."
    echo "      --add, -a"
    echo "        Add files to the staging area."
    echo "      --commit, -c"
    echo "        Commit added files immediately."
    echo
    echo "  <name> [git subcommand]"
    echo "    Execute any Git command on the specified bare repository."
    echo "    Usage: ${SCRIPT_NAME/-/ } <name> [git subcommand] [git options]"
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

mkdir -p "${BARE_DIR}"

if [ -z "${GIT_WORK_TREE:-}" ] ; then
  GIT_WORK_TREE="${PWD}"
  GIT_WORK_TREE_IS_UNSET="true"
fi

# Save work tree directory into bare repository
save_work_tree() {
    local REPO_NAME="${1:-}"
    local GIT_DIR="${BARE_DIR}/${REPO_NAME}"
    local WORKTREE_FILE="${GIT_DIR}/worktree.env"
    local home="$(sed -sure 's~([\~\\(){}[\]|&?+*^$.])~\\\1~g' <<< "${HOME}")"
    local wt="$(sed -sure 's~^'"${home}"'(/|$)~${HOME}\1~' <<< "${GIT_WORK_TREE:-}")"
    if [ -n "${SAVE_GIT_WORK_TREE:-}" ] && [ -z "${GIT_WORK_TREE_IS_UNSET:-}" ] && [ -d "${GIT_DIR}" ] ; then
        echo "GIT_WORK_TREE=\"${wt}\"" > "${WORKTREE_FILE}"
    fi
}

# Function to source the worktree environment file
source_work_tree() {
    local REPO_NAME="${1:-}"
    local GIT_DIR="${BARE_DIR}/${REPO_NAME}"
    local WORKTREE_FILE="${GIT_DIR}/worktree.env"
    # Check if the worktree.env file exists and source it
    if [ -f "${WORKTREE_FILE}" ]; then
        source "${WORKTREE_FILE}"
    fi
}

if ! [[ "${1:-}" =~ ^(list|search)$ ]] ; then
    REPO_NAME="${1:-}"
    shift
fi

# Get the command
COMMAND="${1:-}"
shift

if ! git config --global --get init.defaultBranch > /dev/null 2>&1 ; then
    git config --global init.defaultBranch main
fi

case "${COMMAND}" in

    init)
        GIT_DIR="${BARE_DIR}/${REPO_NAME}"

        # Create the directory if it doesn't exist
        mkdir -vp "${GIT_DIR}"

        # Initialize the bare repository
        git --git-dir="${GIT_DIR}" init --bare

        # Disable showing untracked files in git status
        git --git-dir="${GIT_DIR}" config --local status.showUntrackedFiles no

        # Save work tree directory into bare repository
        save_work_tree "${REPO_NAME}"

        echo "Initialized bare repository at '${GIT_DIR}' with name '${REPO_NAME}'"

        ;;

    clone)
        if [ $# -lt 1 ]; then
            usage
            exit 1
        fi

        command_args=()
        while [ $# -gt 1 ]; do
          case "${1:-}" in
            --*=*)
                command_args+=("${1:-}") ; shift ;;
            -*)
                command_args+=("${1:-}")
                if [[ -d "${2:-}" ]] || [[ "${2:-}" =~ ^([a-zA-Z]+://|git@) ]] ; then
                    shift
                    break
                elif [[ "${2:-}" != -* ]] ; then
                    command_args+=("${2:-}")
                    shift 2
                else
                    shift
                fi
                ;;
          esac
        done

        GIT_DIR="${BARE_DIR}/${REPO_NAME}"
        REPO_URL="${1:-}"

        # Check if the repository already exists
        if [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' already exists in '${BARE_DIR}'."
            exit 1
        fi

        # Clone the repository as a bare repository
        git clone "${command_args[@]}" --bare "${REPO_URL}" "${GIT_DIR}"

        # Disable showing untracked files in git status
        git --git-dir="${GIT_DIR}" config --local status.showUntrackedFiles no

        # Save work tree directory into bare repository
        save_work_tree "${REPO_NAME}"

        echo "Cloned repository from '${REPO_URL}' to bare repository at '${GIT_DIR}' with name '${REPO_NAME}'"

        ;;

    mirror)
        if [ $# -lt 1 ]; then
            usage
            exit 1
        fi

        command_args=()
        while [ $# -gt 1 ]; do
          case "${1:-}" in
            --*=*)
                command_args+=("${1:-}") ; shift ;;
            -*)
                command_args+=("${1:-}")
                if [[ -d "${2:-}" ]] || [[ "${2:-}" =~ ^([a-zA-Z]+://|git@) ]] ; then
                    shift
                    break
                elif [[ "${2:-}" != -* ]] ; then
                    command_args+=("${2:-}")
                    shift 2
                else
                    shift
                fi
                ;;
          esac
        done

        GIT_DIR="${BARE_DIR}/${REPO_NAME}"
        REPO_URL="${1:-}"

        # Check if the repository already exists
        if [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' already exists in '${BARE_DIR}'."
            exit 1
        fi

        # Mirror the repository to a bare repository
        git clone "${command_args[@]}" --mirror "${REPO_URL}" "${GIT_DIR}"

        # Disable showing untracked files in git status
        git --git-dir="${GIT_DIR}" config --local status.showUntrackedFiles no

        # Save work tree directory into bare repository
        save_work_tree "${REPO_NAME}"

        echo "Mirrored repository from '${REPO_URL}' to bare repository at '${GIT_DIR}' with name '${REPO_NAME}'"

        ;;

    extract)
        if [ $# -lt 1 ]; then
            usage
            exit 1
        fi

        command_args=()
        while [ $# -gt 1 ]; do
          case "${1:-}" in
            --*=*)
                command_args+=("${1:-}") ; shift ;;
            -*)
                command_args+=("${1:-}")
                if [[ -d "${2:-}" ]] || [[ "${2:-}" =~ ^([a-zA-Z]+://|git@) ]] ; then
                    shift
                    break
                elif [[ "${2:-}" != -* ]] ; then
                    command_args+=("${2:-}")
                    shift 2
                else
                    shift
                fi
                ;;
          esac
        done

        GIT_DIR="${BARE_DIR}/${REPO_NAME}"
        CLONE_DIR="${1:-}"

        # Check if the repository exists
        if ! [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Clone the repository

        # Step 1: Clone the bare repository to a non-bare repository (working directory)
        git clone "${command_args[@]}" "${GIT_DIR}" "${CLONE_DIR}"
        # Step 2: Retrieve remotes from the bare repository
        bare_remotes=$(git --git-dir="${GIT_DIR}" remote)
        # Step 3: Loop through each remote in the bare repository
        for remote in ${bare_remotes}; do
            # Step 3.1: Get the URL of the remote in the bare repository
            remote_url=$(git --git-dir="${GIT_DIR}" remote get-url "${remote}")
            # Step 3.2: If the remote is 'origin', set it to point to the local bare repo path in the clone
            if [ "${remote}" == "origin" ]; then
                git --work-tree="${CLONE_DIR}" --git-dir="${CLONE_DIR}/.git" remote set-url origin "${GIT_DIR}"  # Set local path for origin
                # Also add originURL remote (which points to the URL from the bare repository's origin remote)
                git --work-tree="${CLONE_DIR}" --git-dir="${CLONE_DIR}/.git" remote add originURL "${remote_url}"
            else
                # Step 3.3: For all other remotes, add them to the cloned repository
                git --work-tree="${CLONE_DIR}" --git-dir="${CLONE_DIR}/.git" remote add "${remote}" "${remote_url}"
            fi
        done

        # Save work tree directory into bare repository
        save_work_tree "${REPO_NAME}"

        ;;

    replicate)
        if [ $# -lt 1 ]; then
            usage
            exit 1
        fi

        command_args=()
        while [ $# -gt 1 ]; do
          case "${1:-}" in
            --*=*)
                command_args+=("${1:-}") ; shift ;;
            -*)
                command_args+=("${1:-}")
                if [[ -d "${2:-}" ]] || [[ "${2:-}" =~ ^([a-zA-Z]+://|git@) ]] ; then
                    shift
                    break
                elif [[ "${2:-}" != -* ]] ; then
                    command_args+=("${2:-}")
                    shift 2
                else
                    shift
                fi
                ;;
          esac
        done

        GIT_DIR="${BARE_DIR}/${REPO_NAME}"
        MIRROR_DIR="${1:-}"

        # Check if the repository exists
        if ! [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Mirror the repository to another location

        # Step 1: Clone the bare repository to a non-bare repository (working directory)
        git clone "${command_args[@]}" "${GIT_DIR}" "${MIRROR_DIR}"
        # Step 2: Retrieve remotes from the bare repository
        bare_remotes=$(git --git-dir="${GIT_DIR}" remote)
        # Step 3: Loop through each remote in the bare repository
        for remote in ${bare_remotes}; do
            # Step 3.1: Get the URL of the remote in the bare repository
            remote_url=$(git --git-dir="${GIT_DIR}" remote get-url "${remote}")
            # Step 3.2: If the remote is 'origin', set it to point to the local bare repo path in the clone
            if [ "${remote}" == "origin" ]; then
                git --work-tree="${MIRROR_DIR}" --git-dir="${MIRROR_DIR}/.git" remote set-url origin "${GIT_DIR}"  # Set local path for origin
                # Also add originURL remote (which points to the URL from the bare repository's origin remote)
                git --work-tree="${MIRROR_DIR}" --git-dir="${MIRROR_DIR}/.git" remote add originURL "${remote_url}"
            else
                # Step 3.3: For all other remotes, add them to the cloned repository
                git --work-tree="${MIRROR_DIR}" --git-dir="${MIRROR_DIR}/.git" remote add "${remote}" "${remote_url}"
            fi
        done
        # Step 4: Add the refspec to fetch all refs (like a mirror clone)
        git --work-tree="${MIRROR_DIR}" --git-dir="${MIRROR_DIR}/.git" config --local --add remote.origin.fetch "+refs/*:refs/*"
        # Step 5: Fetch all branches and tags from all remotes
        git --work-tree="${MIRROR_DIR}" --git-dir="${MIRROR_DIR}/.git" fetch --all --tags

        # Save work tree directory into bare repository
        save_work_tree "${REPO_NAME}"

        ;;

    untracked|toggle-untracked)
        GIT_DIR="${BARE_DIR}/${REPO_NAME}"

        # Check if the repository exists
        if ! [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Source the worktree environment file
        source_work_tree "${REPO_NAME}"

        # Get optional new setting
        NEW_SETTING="${1:-}"

        # Get current setting
        CURRENT_SETTING=$(git --git-dir="${GIT_DIR}" config --local status.showUntrackedFiles)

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

        git --git-dir="${GIT_DIR}" config --local status.showUntrackedFiles "${NEW_SETTING}"
        echo "Untracked files are now set to '${NEW_SETTING}' for repository '${REPO_NAME}'."

        # Save work tree directory into bare repository
        save_work_tree "${REPO_NAME}"

        ;;

    worktreenv|worktree.env)
        GIT_DIR="${BARE_DIR}/${REPO_NAME}"

        # Check if the repository exists
        if ! [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Display the worktree.env file of the bare repository
        if [[ -f "${GIT_DIR}/worktree.env" ]] ; then
            if command -v bat &> /dev/null; then
              command bat "${GIT_DIR}/worktree.env"
            elif command -v batcat &> /dev/null; then
              command batcat "${GIT_DIR}/worktree.env"
            else
              command cat "${GIT_DIR}/worktree.env"
            fi
        else
            >&2 echo "Error: worktree.env file not found: ${GIT_DIR}/worktree.env"
            exit 1
        fi

        # Save work tree directory into bare repository
        save_work_tree "${REPO_NAME}"

        ;;

    stats)
        GIT_DIR="${BARE_DIR}/${REPO_NAME}"

        # Check if the repository exists
        if ! [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Source the worktree environment file
        source_work_tree "${REPO_NAME}"

        # Display statistics about the repository
        echo "Repository: ${REPO_NAME}"
        echo "Path: ${GIT_DIR}"
        echo "Commits: $(git --git-dir="${GIT_DIR}" rev-list --count HEAD)"
        echo "Branches: $(git --git-dir="${GIT_DIR}" branch | wc -l)"
        echo "Tags: $(git --git-dir="${GIT_DIR}" tag | wc -l)"

        # Save work tree directory into bare repository
        save_work_tree "${REPO_NAME}"

        ;;

    ls)
        GIT_DIR="${BARE_DIR}/${REPO_NAME}"

        # Check if the repository exists
        if ! [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Display the repository
        command ls --group-directories-first --color=auto -FA "${GIT_DIR}"

        # Save work tree directory into bare repository
        save_work_tree "${REPO_NAME}"

        ;;

    delete)
        GIT_DIR="${BARE_DIR}/${REPO_NAME}"

        # Check if the repository exists
        if ! [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Delete the repository
        rm -r "${GIT_DIR}" \
        && >&2 echo "git bare repository removed: '${GIT_DIR}'"

        ;;

    rename)
        if [ $# -lt 1 ]; then
            usage
            exit 1
        fi
        NEW_NAME="${1:-}"
        OLD_REPO_DIR="${BARE_DIR}/${REPO_NAME}"
        NEW_REPO_DIR="${BARE_DIR}/${NEW_NAME}"

        # Check if the repository exists
        if [ ! -d "${OLD_REPO_DIR}" ]; then
            >&2 echo "Repository '${OLD_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Rename the repository
        mv -v "${OLD_REPO_DIR}" "${NEW_REPO_DIR}"

        # Save work tree directory into bare repository
        save_work_tree "${NEW_NAME}"

        ;;

    list)
        echo "Bare repositories:"
        for repo in "${BARE_DIR}"/*; do
            if [ -d "${repo}" ]; then
                echo "$(basename "${repo}") ${repo}"
            fi
        done

        ;;

    search)
        if [ $# -lt 1 ]; then
            usage
            exit 1
        fi
        QUERY="${1:-}"

        # Search for repositories by name or path
        for repo in "${BARE_DIR}"/*; do
            if [ -d "${repo}" ]; then
                if [[ "$(basename "${repo}")" =~ ${QUERY} ]] || [[ "${repo}" =~ ${QUERY} ]] ; then
                    echo "$(basename "${repo}") ${repo}"
                fi
            fi
        done

        ;;

    aask)
        if tty -s ; then
            >&2 echo "Error: Not an interactive shell session, $(tty || true)"
            #exit 1
        fi

        while [ $# -gt 0 ]; do
          case "${1:-}" in
            --recursive|-r)
                RECURSIVE="--recursive" ; shift ;;
            --yes|-y)
                YES="--yes" ; shift ;;
            --add|-a)
                ADD="--add" ; shift ;;
            --commit|-c)
                ADD="--add" ; COMMIT="--commit" ; shift ;;
            -[yrac]*)
                for ((i=1; i<${#1}; i++)); do
                  case "${1:$i:1}" in
                    y) YES="--yes" ;;
                    r) RECURSIVE="--recursive" ;;
                    a) ADD="--add" ;;
                    c) ADD="--add" ; COMMIT="--commit" ;;
                  esac
                done
                shift
                ;;
          esac
        done

        DIR="${1:-${GIT_WORK_TREE}}"

        # Check if the repository exists
        GIT_DIR="${BARE_DIR}/${REPO_NAME}"
        if ! [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Source the worktree environment file
        source_work_tree "${REPO_NAME}"

        # Save work tree directory into bare repository
        save_work_tree "${REPO_NAME}"

        # Loop over files and directories
        while IFS= read -r -d '' i ; do
            >&2 echo "Selecting file '$(basename "${i}")' :"
            if [[ -n "${ADD:-}" ]] && [[ -z "${COMMIT:-}" ]] ; then
                git --git-dir="${REPO_DIR}" --work-tree="${GIT_WORK_TREE}" add "${i}"
            elif [[ -n "${ADD:-}" ]] && [[ -n "${COMMIT:-}" ]] ; then
                git --git-dir="${REPO_DIR}" --work-tree="${GIT_WORK_TREE}" add "${i}"
                git --git-dir="${REPO_DIR}" --work-tree="${GIT_WORK_TREE}" commit -sm "Add $(basename "${i}")"
            else
                while true ; do
                    >&2 echo "Select action to execute:"
                    #read -r -p "Action(SHow/Add/STatus/Commit/Next/Quit): " action
                    select action in SHow Add STatus Commit Next Quit ; do
                        case "${action,,}" in
                            q|quit)
                                QUIT='true'
                                break
                                ;;
                            n|next|s|k|skip)
                                break
                                ;;
                            sh|show)
                                if command -v bat &> /dev/null; then
                                    bat "${i}"
                                elif command -v batcat &> /dev/null; then
                                    batcat "${i}"
                                elif command -v less &> /dev/null; then
                                    less "${i}"
                                elif command -v more &> /dev/null; then
                                    more "${i}"
                                else
                                    cat "${i}"
                                fi
                                ;;
                            a|add)
                                git --git-dir="${REPO_DIR}" --work-tree="${GIT_WORK_TREE}" add "${i}"
                                >&2 echo "Added '${i}' to staging area."
                                break
                                ;;
                            st|status)
                                git --git-dir="${REPO_DIR}" --work-tree="${GIT_WORK_TREE}" status
                                ;;
                            c|commit)
                                git --git-dir="${REPO_DIR}" --work-tree="${GIT_WORK_TREE}" commit -sm "Add $(basename "${i}")"
                                >&2 echo "Committed '${i}'."
                                break
                                ;;
                            *)
                                >&2 echo "Invalid action. Please choose from SHow,Add,STatus,Commit,Next,Quit ."
                                ;;
                        esac
                    done
                    echo
                done
            fi
            if [[ -n "${QUIT:-}" ]] ; then
                break
            fi
        done < <(find "${DIR}" -mindepth 1 -maxdepth 1 -type f -print0)

        # Loop over directories if recursive
        if [[ -z "${QUIT:-}" ]] && [[ -n "${RECURSIVE:-}" ]] ; then
            while IFS= read -r -d '' i; do
                echo "Directory encountered: $(basename "${i}")"
                if [[ -z "${YES:-}" ]] ; then
                    read -r -p "Do you want to enter this directory? (y/n): " dir_choice
                    if [[ "${dir_choice,,}" =~ ^[yY]$ ]] ; then
                        "${BASH_SOURCE##*/}" addask --recursive "${ADD:-}" "${COMMIT:-}" "${i}"
                    fi
                else
                    "${BASH_SOURCE##*/}" addask --yes --recursive "${ADD:-}" "${COMMIT:-}" "${i}"
                fi
            done < <(find "${DIR}" -mindepth 1 -maxdepth 1 -type d -print0)
        fi

        ;;
################################################### XXX
    exec)
        FILES=()
        if [ $# -lt 1 ]; then
            FILES=("-")
        fi

        SHELL_CMD="${SHELL:-bash}"
        if [[ "${SHELL_CMD:-}" =~ bash ]] ; then
            SHELL_CMD+=" -eo pipefail"
        fi

        while [ $# -gt 0 ]; do
            case "${1:-}" in
                -s=*|--shell=*)
                    SHELL_CMD="${1#*=}"
                    ;;
                -s|--shell)
                    SHELL_CMD="${2:-${SHELL_CMD}}"
                    shift
                    ;;
                *)
                    if [[ -f "${1}" ]] || [[ "${1}" == "-" ]] ; then
                        FILES+=("${1}")
                    else
                        >&2 echo "Error: No suck file '${1}'"
                        exit 1
                    fi
                    ;;
            esac
            shift
        done

        # Check if the repository exists
        GIT_DIR="${BARE_DIR}/${REPO_NAME}"
        if ! [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Source the worktree environment file
        source_work_tree "${REPO_NAME}"

        export GIT_DIR
        export GIT_WORK_TREE

        for file in "${FILES[@]}" ; do
            # Handle stdin if '-' is provided
            if [[ "${file}" == "-" ]] ; then
                cache_dir="${XDG_CACHE_HOME:-${HOME}/.cache}/git-bare"
                mkdir -p "${cache_dir}"
                file=$(mktemp -p "${cache_dir}" exec-XXXXXX.tmp.sh)
                cat - > "${file}"
            fi
            # Execute the shell command with the specified file
            ${SHELL_CMD} "${file}"
        done

        ;;

    shell)

        SHELL_CMD="${SHELL:-bash}"
        SHELL_ARG=()
        if [[ -n "${1:-}" ]] ; then
            SHELL_CMD="${1:-}"
            shift
        fi
        if [[ -z "${1:-}" ]] ; then
            if [[ "${SHELL_CMD:-}" =~ bash ]] ; then
                SHELL_ARG=("-e" "-o" "pipefail")
            fi
        else
            SHELL_ARG=("${@}")
        fi

        # Check if the repository exists
        GIT_DIR="${BARE_DIR}/${REPO_NAME}"
        if ! [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Source the worktree environment file
        source_work_tree "${REPO_NAME}"

        export GIT_DIR
        export GIT_WORK_TREE

        # Open a shell with GIT_DIR and GIT_WORK_TREE exported
        exec "${SHELL_CMD}" "${SHELL_ARG[@]}"

        ;;

    eval)
        FILES=()

        if [ $# -lt 1 ]; then
            FILES=("-")
        fi

        while [ $# -gt 0 ]; do
            if [[ -f "${1}" ]]  || [[ "${1}" == "-" ]] ; then
                FILES+=("${1}")
            else
                >&2 echo "Error: No suck file '${1}'"
                exit 1
            fi
            shift
        done

        # Check if the repository exists
        GIT_DIR="${BARE_DIR}/${REPO_NAME}"
        if ! [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Source the worktree environment file
        source_work_tree "${REPO_NAME}"

        export GIT_DIR
        export GIT_WORK_TREE

        for file in "${FILES[@]}" ; do
            # Handle stdin if '-' is provided
            if [[ "${file}" == "-" ]] ; then
                cache_dir="${XDG_CACHE_HOME:-${HOME}/.cache}/git-bare"
                mkdir -p "${cache_dir}"
                file=$(mktemp -p "${cache_dir}" eval-XXXXXX.tmp.sh)
                cat - > "${file}"
            fi
            # Read and execute files line by line
            while IFS= read -r line ; do
                if [[ "${line}" =~ ^(exit|bye|close|break)$ ]] ; then
                    break
                elif [[ "${line}" =~ ^git\  ]] ; then
                    eval "${line}"
                else
                    >&2 echo "Error: Only Git commands are allowed."
                    exit 1
                fi
            done < "${file}"
        done

        ;;

    repl)
        MULTILINE=false

        while [ $# -gt 0 ]; do
            case "${1:-}" in
                -m|--multiline)
                    MULTILINE=true
                    ;;
                *)
                    >&2 echo "Usage: ${SCRIPT_NAME/-/ } repl [-m|--multiline]"
                    exit 1
                    ;;
            esac
            shift
        done

        # Check if the repository exists
        GIT_DIR="${BARE_DIR}/${REPO_NAME}"
        if ! [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Source the worktree environment file
        source_work_tree "${REPO_NAME}"

        export GIT_DIR
        export GIT_WORK_TREE

        cache_dir="${XDG_CACHE_HOME:-${HOME}/.cache}/git-bare"
        mkdir -p "${cache_dir}"
        file=$(mktemp -p "${cache_dir}" repl-XXXXXX.tmp.sh)

        echo "Enter Git commands (type 'exit' to quit). Use 'm' or 'multiline' for multiline input."

        while true ; do
            if [[ "${MULTILINE}" == true ]]; then
                echo -n "git> "
                read -r line
                if [[ "${line}" =~ ^(exit|bye|close|break)$ ]] ; then
                    break
                elif [[ "${line}" == "m" || "${line}" == "multiline" ]] ; then
                    echo "Enter multiline Git command (end with Ctrl+D): "
                    echo "git> \\"
                    while IFS= read -r line ; do
                        read -r -p "git> " subline
                        if [[ "${subline}" == "exit" ]]; then
                            break
                        fi
                        command+="${subline}\n"
                    done
                    if [[ "${command}" =~ ^git\  ]]; then
                        eval "${command}"
                    else
                        >&2 echo "Error: Only Git commands are allowed."
                        exit 1
                    fi
                elif [[ "${line}" =~ ^git\  ]]; then
                    eval "${line}"
                else
                    >&2 echo "Error: Only Git commands are allowed."
                    exit 1
                fi
            else
                echo -n "git> "
                read -r line
                if [[ "${line}" == "exit" ]]; then
                    break
                elif [[ "${line}" =~ ^git\  ]]; then
                    eval "${line}"
                else
                    >&2 echo "Error: Only Git commands are allowed."
                    exit 1
                fi
            fi
        done

        ;;

    *)
        COMMAND="${COMMAND#_}"

        # Check if the repository exists
        GIT_DIR="${BARE_DIR}/${REPO_NAME}"
        if !  [[ -d "${GIT_DIR}" ]] ; then
            >&2 echo "Repository '${REPO_NAME}' does not exist in '${BARE_DIR}'."
            exit 1
        fi

        # Source the worktree environment file
        source_work_tree "${REPO_NAME}"

        # Run a git command on the specified repository
        git --git-dir="${GIT_DIR}" --work-tree="${GIT_WORK_TREE:-}" "${COMMAND}" "$@"

        # Save work tree directory into bare repository
        save_work_tree "${REPO_NAME}"

        ;;

esac
