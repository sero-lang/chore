#!/bin/sh
# chore installer for Linux and macOS (amd64 / arm64).
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/sero-lang/chore/main/install.sh | sh
#
# Optional environment variables:
#   CHORE_VERSION      Specific release tag to install (e.g. <tag>). Defaults to latest release (including alpha).
#   CHORE_INSTALL_DIR  Destination directory (default: $HOME/.local/bin).
#   CHORE_REPO         GitHub repository owner/name (default: sero-lang/chore).

set -eu

CHORE_REPO="${CHORE_REPO:-sero-lang/chore}"
CHORE_VERSION="${CHORE_VERSION:-}"
CHORE_INSTALL_DIR="${CHORE_INSTALL_DIR:-$HOME/.local/bin}"
CHORE_API_URL="${CHORE_API_URL:-https://api.github.com}"
CHORE_DOWNLOAD_URL="${CHORE_DOWNLOAD_URL:-https://github.com}"

err() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

need_cmd() {
    command -v "$1" >/dev/null 2>&1 || err "required command not found: $1"
}

detect_os() {
    case "$(uname -s)" in
        Linux)  printf 'linux' ;;
        Darwin) printf 'darwin' ;;
        *)      err "unsupported OS '$(uname -s)' (chore currently supports Linux and macOS)" ;;
    esac
}

detect_arch() {
    case "$(uname -m)" in
        x86_64|amd64)  printf 'amd64' ;;
        arm64|aarch64) printf 'arm64' ;;
        *)             err "unsupported architecture '$(uname -m)' (chore supports amd64 and arm64)" ;;
    esac
}

sha256_file() {
    file="$1"
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$file" | awk '{ print $1 }'
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$file" | awk '{ print $1 }'
    else
        err "neither sha256sum nor shasum is installed; cannot verify checksum"
    fi
}

resolve_latest_tag() {
    # GitHub's /releases/latest omits prereleases (v0.x.y-alpha.N), so query /releases
    # and pick the first non-draft release tag.
    api_json=$(curl -fsSL \
        -H "Accept: application/vnd.github+json" \
        -H "User-Agent: chore-installer" \
        "${CHORE_API_URL}/repos/${CHORE_REPO}/releases?per_page=20") \
        || err "failed to query GitHub releases for ${CHORE_REPO}"

    tag=$(printf '%s\n' "$api_json" | tr ',' '\n' | awk '
        BEGIN { tag = ""; draft = 0; printed = 0 }
        /^[[:space:]{[]*"tag_name"[[:space:]]*:/ {
            if (tag != "" && draft == 0) { print tag; printed = 1; exit }
            line = $0
            sub(/.*"tag_name"[[:space:]]*:[[:space:]]*"/, "", line)
            sub(/".*/, "", line)
            tag = line
            draft = 0
        }
        /^[[:space:]]*"draft"[[:space:]]*:[[:space:]]*true/ {
            draft = 1
        }
        /^[[:space:]]*"draft"[[:space:]]*:[[:space:]]*false/ {
            if (tag != "") { print tag; printed = 1; exit }
        }
        END {
            if (!printed && tag != "" && draft == 0) { print tag }
        }
    ')

    if [ -z "$tag" ]; then
        err "no published releases found for ${CHORE_REPO} (set CHORE_VERSION=<tag> to pin a specific release)"
    fi
    printf '%s' "$tag"
}

main() {
    need_cmd curl
    need_cmd tar
    need_cmd awk
    need_cmd mktemp

    os=$(detect_os)
    arch=$(detect_arch)

    if [ -n "$CHORE_VERSION" ] && [ "$CHORE_VERSION" != "latest" ]; then
        ver="${CHORE_VERSION#v}"
        tag="v${ver}"
    else
        tag=$(resolve_latest_tag)
        ver="${tag#v}"
    fi

    archive="chore_${ver}_${os}_${arch}.tar.gz"
    base_url="${CHORE_DOWNLOAD_URL}/${CHORE_REPO}/releases/download/${tag}"

    tmp_dir=$(mktemp -d)
    trap 'rm -rf "$tmp_dir"' EXIT INT TERM

    printf 'Downloading chore %s (%s/%s)...\n' "$tag" "$os" "$arch"
    curl -fsSL -o "${tmp_dir}/${archive}" "${base_url}/${archive}" \
        || err "failed to download ${base_url}/${archive}"
    curl -fsSL -o "${tmp_dir}/checksums.txt" "${base_url}/checksums.txt" \
        || err "failed to download ${base_url}/checksums.txt"

    expected=$(awk -v f="$archive" '$2 == f || $2 == "*" f { print $1; exit }' "${tmp_dir}/checksums.txt")
    if [ -z "$expected" ]; then
        err "checksum entry for ${archive} not found in checksums.txt"
    fi
    actual=$(sha256_file "${tmp_dir}/${archive}")
    if [ "$actual" != "$expected" ]; then
        err "SHA-256 mismatch for ${archive} (expected ${expected}, got ${actual})"
    fi

    tar -xzf "${tmp_dir}/${archive}" -C "$tmp_dir" chore \
        || err "failed to extract chore binary from ${archive}"

    mkdir -p "$CHORE_INSTALL_DIR"
    dest="${CHORE_INSTALL_DIR}/chore"
    tmp_dest="${dest}.tmp.$$"
    cp "${tmp_dir}/chore" "$tmp_dest"
    chmod 755 "$tmp_dest"
    mv -f "$tmp_dest" "$dest"

    if [ "$os" = "darwin" ] && command -v xattr >/dev/null 2>&1; then
        xattr -d com.apple.quarantine "$dest" 2>/dev/null || true
    fi

    printf 'Installed %s\n' "$dest"
    "$dest" --version

    case ":${PATH:-}:" in
        *":${CHORE_INSTALL_DIR}:"*) ;;
        *)
            printf '\nAdd %s to your PATH to run `chore` from anywhere:\n' "$CHORE_INSTALL_DIR"
            printf '  export PATH="%s:$PATH"\n' "$CHORE_INSTALL_DIR"
            ;;
    esac

    printf '\nEnable tab completion:\n'
    case "${SHELL:-}" in
        */zsh)
            printf '  eval "$(chore --completions zsh)"   # add to ~/.zshrc\n'
            ;;
        */bash)
            printf '  eval "$(chore --completions bash)"  # add to ~/.bashrc\n'
            ;;
        */fish)
            printf '  chore --completions fish | source   # or save to ~/.config/fish/completions/chore.fish\n'
            ;;
        *)
            printf '  chore --completions <bash|zsh|fish>\n'
            ;;
    esac
}

main "$@"
