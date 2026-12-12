#!/usr/bin/env bash
set -euo pipefail

# Resolve and validate build-time Dart defines for unsigned iOS IPA builds.
# Inputs are passed through environment variables to avoid shell interpolation.
# Outputs are appended to $GITHUB_OUTPUT when defined.

has_newline() {
  case "$1" in
    *$'\n'*|*$'\r'*) return 0 ;;
    *) return 1 ;;
  esac
}

trim() {
  local value="$1"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf '%s' "$value"
}

raw_input_api="${INPUT_API_BASE_URL:-}"
raw_var_api="${VAR_API_BASE_URL:-}"
raw_input_host="${INPUT_INVITE_LINK_HOST:-}"
raw_var_host="${VAR_INVITE_LINK_HOST:-}"

if has_newline "$raw_input_api" || has_newline "$raw_var_api"; then
  echo "::error::DRUGTIME_API_BASE_URL must be a single line without newline characters." >&2
  exit 1
fi

if has_newline "$raw_input_host" || has_newline "$raw_var_host"; then
  echo "::error::DRUGTIME_INVITE_LINK_HOST must be a single line without newline characters." >&2
  exit 1
fi

input_api="$(trim "$raw_input_api")"
var_api="$(trim "$raw_var_api")"

if [ -n "$input_api" ]; then
  api_base_url="$input_api"
  api_source="workflow_dispatch input"
elif [ -n "$var_api" ]; then
  api_base_url="$var_api"
  api_source="repository variable DRUGTIME_API_BASE_URL"
else
  echo "::error::Missing DRUGTIME_API_BASE_URL. Provide workflow_dispatch input 'api_base_url' or set Repository Variable 'DRUGTIME_API_BASE_URL'." >&2
  exit 1
fi

while [[ "$api_base_url" == */ ]]; do
  api_base_url="${api_base_url%/}"
done

if [[ "$api_base_url" =~ [[:space:]] ]]; then
  echo "::error::Invalid DRUGTIME_API_BASE_URL: URL must not contain whitespace." >&2
  exit 1
fi

if [[ ! "$api_base_url" =~ ^https?://[^/?#[:space:]]+(/.*)?$ ]]; then
  echo "::error::Invalid DRUGTIME_API_BASE_URL: must start with http:// or https:// and include a valid host." >&2
  exit 1
fi

if [[ "$api_base_url" == http://* ]]; then
  echo "::warning::DRUGTIME_API_BASE_URL uses plain http://. iOS App Transport Security (ATS) blocks non-HTTPS connections by default."
fi

input_host="$(trim "$raw_input_host")"
var_host="$(trim "$raw_var_host")"
invite_link_host=""

if [ -n "$input_host" ]; then
  invite_link_host="$input_host"
elif [ -n "$var_host" ]; then
  invite_link_host="$var_host"
fi

if [ -n "$invite_link_host" ]; then
  if [[ "$invite_link_host" =~ [[:space:]] ]]; then
    echo "::error::Invalid DRUGTIME_INVITE_LINK_HOST: host must not contain whitespace." >&2
    exit 1
  fi
  if [[ "$invite_link_host" =~ ^https?:// ]] || [[ "$invite_link_host" == */* ]]; then
    echo "::error::Invalid DRUGTIME_INVITE_LINK_HOST: provide only the hostname (for example, drug-time-frontend.vercel.app), without scheme or path." >&2
    exit 1
  fi
fi

echo "Resolved DRUGTIME_API_BASE_URL from ${api_source}: ${api_base_url}"
if [ -n "$invite_link_host" ]; then
  echo "Resolved DRUGTIME_INVITE_LINK_HOST: ${invite_link_host}"
else
  echo "DRUGTIME_INVITE_LINK_HOST not set; app will use built-in default."
fi

if [ -n "${GITHUB_OUTPUT:-}" ]; then
  printf 'api_base_url=%s\n' "$api_base_url" >> "$GITHUB_OUTPUT"
  printf 'invite_link_host=%s\n' "$invite_link_host" >> "$GITHUB_OUTPUT"
fi
