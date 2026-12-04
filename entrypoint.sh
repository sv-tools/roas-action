#!/usr/bin/env bash
set -euo pipefail

ROAS_BIN="${ROAS_BIN:-/usr/local/bin/roas}"
sub="${INPUT_SUBCOMMAND:-openapi validate}"

# roas 0.12 moved OpenAPI's validate/convert under an `openapi` group of
# their own, so every specification is addressed the same way. The bare
# spellings stay accepted here, mapped to the new ones, so workflows
# written against earlier releases keep working.
case "$sub" in
  validate) sub="openapi validate" ;;
  convert)  sub="openapi convert"  ;;
esac

case "$sub" in
  "openapi validate"|"openapi convert"|"openapi generate"|"overlay validate"|"overlay convert"|"overlay apply"|"arazzo validate"|"arazzo check"|"arazzo convert"|"arazzo run"|"arazzo list"|"asyncapi validate"|"asyncapi convert"|"asyncapi generate") ;;
  *) echo "roas-action: unknown subcommand: $sub" >&2; exit 2 ;;
esac

if [[ -z "${INPUT_FILE:-}" ]]; then
  echo "roas-action: 'file' input is required" >&2
  exit 2
fi

# Seed argv with the (possibly two-word) subcommand, then append flags.
read -ra args <<< "$sub"

# --format applies to every command (input spec / overlay / description).
[[ -n "${INPUT_FORMAT:-}" ]] && args+=(--format "$INPUT_FORMAT")

case "$sub" in
  "openapi validate")
    [[ -n "${INPUT_FROM:-}" ]] && args+=(--from "$INPUT_FROM")
    for v in ${INPUT_LOAD:-};   do args+=(--load   "$v"); done
    for v in ${INPUT_IGNORE:-}; do args+=(--ignore "$v"); done
    [[ "${INPUT_PRINT:-false}" == "true" ]] && args+=(--print)
    ;;

  "openapi convert")
    if [[ -z "${INPUT_TO:-}" ]]; then
      echo "roas-action: 'to' is required when subcommand='openapi convert'" >&2
      exit 2
    fi
    args+=(--to "$INPUT_TO")
    [[ -n "${INPUT_FROM:-}" ]] && args+=(--from "$INPUT_FROM")
    [[ -n "${INPUT_OUTPUT_FORMAT:-}" ]] && args+=(--output-format "$INPUT_OUTPUT_FORMAT")
    while IFS= read -r v; do
      [[ -n "$v" ]] && args+=(--merge "$v")
    done <<< "${INPUT_MERGE:-}"
    for v in ${INPUT_MERGE_OPTIONS:-}; do args+=(--merge-option "$v"); done
    while IFS= read -r v; do
      [[ -n "$v" ]] && args+=(--apply "$v")
    done <<< "${INPUT_APPLY:-}"
    for v in ${INPUT_APPLY_OPTIONS:-}; do args+=(--apply-option "$v"); done
    if [[ "${INPUT_COLLAPSE:-false}" == "true" ]]; then
      args+=(--collapse)
      for v in ${INPUT_LOAD:-}; do args+=(--load "$v"); done
    fi
    ;;

  "openapi generate")
    if [[ -z "${INPUT_OUT:-}" ]]; then
      echo "roas-action: 'out' is required when subcommand='openapi generate'" >&2
      exit 2
    fi
    args+=(--out "$INPUT_OUT")
    [[ -n "${INPUT_CONFIG:-}" ]] && args+=(--config "$INPUT_CONFIG")
    [[ -n "${INPUT_TARGET:-}" ]] && args+=(--target "$INPUT_TARGET")
    [[ -n "${INPUT_LABEL:-}" ]] && args+=(--label "$INPUT_LABEL")
    for v in ${INPUT_IGNORE:-}; do args+=(--ignore "$v"); done
    while IFS= read -r v; do
      [[ -n "$v" ]] && args+=(--apply "$v")
    done <<< "${INPUT_APPLY:-}"
    for v in ${INPUT_APPLY_OPTIONS:-}; do args+=(--apply-option "$v"); done
    [[ "${INPUT_VALIDATE:-false}" == "true" ]] && args+=(--validate)
    [[ "${INPUT_ALLOW_CODEGEN_EXTENSIONS:-false}" == "true" ]] && args+=(--allow-codegen-extensions)
    [[ "${INPUT_STRICT:-false}" == "true" ]] && args+=(--strict)
    [[ "${INPUT_ALLOW_PARTIAL:-false}" == "true" ]] && args+=(--allow-partial)
    [[ "${INPUT_FORCE:-false}" == "true" ]] && args+=(--force)
    [[ "${INPUT_REPLACE_SOURCE:-false}" == "true" ]] && args+=(--replace-source)
    [[ "${INPUT_CHECK:-false}" == "true" ]] && args+=(--check)
    [[ -n "${INPUT_TEMPLATE_DIR:-}" ]] && args+=(--template-dir "$INPUT_TEMPLATE_DIR")
    [[ "${INPUT_PRINT_CONTEXT:-false}" == "true" ]] && args+=(--print-context)
    [[ -n "${INPUT_DUMP_RENDERED:-}" ]] && args+=(--dump-rendered "$INPUT_DUMP_RENDERED")
    [[ -n "${INPUT_DUMP_SCAFFOLD:-}" ]] && args+=(--dump-scaffold "$INPUT_DUMP_SCAFFOLD")
    ;;

  "overlay validate")
    for v in ${INPUT_IGNORE:-}; do args+=(--ignore "$v"); done
    [[ "${INPUT_PRINT:-false}" == "true" ]] && args+=(--print)
    ;;

  "overlay convert")
    if [[ -z "${INPUT_TO:-}" ]]; then
      echo "roas-action: 'to' is required when subcommand='overlay convert'" >&2
      exit 2
    fi
    args+=(--to "$INPUT_TO")
    [[ -n "${INPUT_OUTPUT_FORMAT:-}" ]] && args+=(--output-format "$INPUT_OUTPUT_FORMAT")
    ;;

  "overlay apply")
    if [[ -z "${INPUT_OVERLAY:-}" ]]; then
      echo "roas-action: 'overlay' is required when subcommand='overlay apply'" >&2
      exit 2
    fi
    while IFS= read -r v; do
      [[ -n "$v" ]] && args+=(--overlay "$v")
    done <<< "${INPUT_OVERLAY:-}"
    for v in ${INPUT_APPLY_OPTIONS:-}; do args+=(--apply-option "$v"); done
    [[ -n "${INPUT_OUTPUT_FORMAT:-}" ]] && args+=(--output-format "$INPUT_OUTPUT_FORMAT")
    [[ "${INPUT_STRICT:-false}" == "true" ]] && args+=(--strict)
    ;;

  "arazzo validate")
    for v in ${INPUT_IGNORE:-}; do args+=(--ignore "$v"); done
    [[ "${INPUT_PRINT:-false}" == "true" ]] && args+=(--print)
    ;;

  "arazzo check")
    for v in ${INPUT_IGNORE:-}; do args+=(--ignore "$v"); done
    [[ -n "${INPUT_OUTPUT_FORMAT:-}" ]] && args+=(--output-format "$INPUT_OUTPUT_FORMAT")
    ;;

  "arazzo convert")
    if [[ -z "${INPUT_TO:-}" ]]; then
      echo "roas-action: 'to' is required when subcommand='arazzo convert'" >&2
      exit 2
    fi
    args+=(--to "$INPUT_TO")
    [[ -n "${INPUT_OUTPUT_FORMAT:-}" ]] && args+=(--output-format "$INPUT_OUTPUT_FORMAT")
    ;;

  # The one command that talks to an API rather than reading a
  # document, so it is the one with somewhere to send the requests.
  "arazzo run")
    [[ -n "${INPUT_WORKFLOW:-}" ]] && args+=(--workflow "$INPUT_WORKFLOW")
    # NAME=VALUE, URI=FILE, NAME=PATH, FILE, NAME=URL and `Name: value` can all
    # carry spaces, so these are newline-separated rather than whitespace.
    while IFS= read -r v; do
      [[ -n "$v" ]] && args+=(--input "$v")
    done <<< "${INPUT_INPUT:-}"
    [[ -n "${INPUT_INPUTS:-}" ]] && args+=(--inputs "$INPUT_INPUTS")
    [[ "${INPUT_SKIP_INPUT_VALIDATION:-false}" == "true" ]] && args+=(--skip-input-validation)
    while IFS= read -r v; do
      [[ -n "$v" ]] && args+=(--schema "$v")
    done <<< "${INPUT_SCHEMA:-}"
    while IFS= read -r v; do
      [[ -n "$v" ]] && args+=(--source "$v")
    done <<< "${INPUT_SOURCE:-}"
    while IFS= read -r v; do
      [[ -n "$v" ]] && args+=(--source-document "$v")
    done <<< "${INPUT_SOURCE_DOCUMENT:-}"
    [[ "${INPUT_LOAD_ALL_SOURCES:-false}" == "true" ]] && args+=(--load-all-sources)
    [[ -n "${INPUT_SOURCE_MAX_DOCUMENTS:-}" ]] && args+=(--source-max-documents "$INPUT_SOURCE_MAX_DOCUMENTS")
    [[ -n "${INPUT_SOURCE_MAX_DEPTH:-}" ]] && args+=(--source-max-depth "$INPUT_SOURCE_MAX_DEPTH")
    [[ "${INPUT_ALLOW_SOURCE_RETRIEVAL_ALIASES:-false}" == "true" ]] && args+=(--allow-source-retrieval-aliases)
    while IFS= read -r v; do
      [[ -n "$v" ]] && args+=(--base-url "$v")
    done <<< "${INPUT_BASE_URL:-}"
    while IFS= read -r v; do
      [[ -n "$v" ]] && args+=(--header "$v")
    done <<< "${INPUT_HEADER:-}"
    for v in ${INPUT_LOAD:-};   do args+=(--load   "$v"); done
    for v in ${INPUT_IGNORE:-}; do args+=(--ignore "$v"); done
    [[ -n "${INPUT_MAX_STEPS:-}" ]] && args+=(--max-steps "$INPUT_MAX_STEPS")
    [[ -n "${INPUT_TIMEOUT:-}" ]] && args+=(--timeout "$INPUT_TIMEOUT")
    [[ -n "${INPUT_PARALLEL:-}" ]] && args+=(--parallel "$INPUT_PARALLEL")
    [[ -n "${INPUT_OUTPUT_FORMAT:-}" ]] && args+=(--output-format "$INPUT_OUTPUT_FORMAT")
    [[ "${INPUT_QUIET:-false}" == "true" ]] && args+=(--quiet)
    ;;

  # Reads the description and says what it offers; --format is all it takes.
  "arazzo list")
    ;;

  # AsyncAPI takes --check rather than --ignore: `external-reference`
  # adds a check instead of skipping one.
  "asyncapi validate")
    for v in ${INPUT_CHECK:-}; do args+=(--check "$v"); done
    [[ "${INPUT_PRINT:-false}" == "true" ]] && args+=(--print)
    ;;

  "asyncapi convert")
    if [[ -z "${INPUT_TO:-}" ]]; then
      echo "roas-action: 'to' is required when subcommand='asyncapi convert'" >&2
      exit 2
    fi
    args+=(--to "$INPUT_TO")
    [[ -n "${INPUT_OUTPUT_FORMAT:-}" ]] && args+=(--output-format "$INPUT_OUTPUT_FORMAT")
    # 2.6 -> 3.x is lossy; the report goes to stderr, so output-file is
    # unaffected by either flag.
    [[ "${INPUT_STRICT:-false}" == "true" ]] && args+=(--strict)
    [[ "${INPUT_QUIET:-false}" == "true" ]] && args+=(--quiet)
    ;;

  "asyncapi generate")
    if [[ -z "${INPUT_OUT:-}" ]]; then
      echo "roas-action: 'out' is required when subcommand='asyncapi generate'" >&2
      exit 2
    fi
    args+=(--out "$INPUT_OUT")
    [[ -n "${INPUT_CONFIG:-}" ]] && args+=(--config "$INPUT_CONFIG")
    [[ -n "${INPUT_TARGET:-}" ]] && args+=(--target "$INPUT_TARGET")
    [[ -n "${INPUT_LABEL:-}" ]] && args+=(--label "$INPUT_LABEL")
    for v in ${INPUT_IGNORE:-}; do args+=(--ignore "$v"); done
    [[ "${INPUT_VALIDATE:-false}" == "true" ]] && args+=(--validate)
    [[ "${INPUT_ENVELOPES:-false}" == "true" ]] && args+=(--envelopes)
    [[ "${INPUT_ALLOW_CODEGEN_EXTENSIONS:-false}" == "true" ]] && args+=(--allow-codegen-extensions)
    [[ "${INPUT_STRICT:-false}" == "true" ]] && args+=(--strict)
    [[ "${INPUT_ALLOW_PARTIAL:-false}" == "true" ]] && args+=(--allow-partial)
    [[ "${INPUT_FORCE:-false}" == "true" ]] && args+=(--force)
    [[ "${INPUT_REPLACE_SOURCE:-false}" == "true" ]] && args+=(--replace-source)
    [[ "${INPUT_CHECK:-false}" == "true" ]] && args+=(--check)
    [[ -n "${INPUT_TEMPLATE_DIR:-}" ]] && args+=(--template-dir "$INPUT_TEMPLATE_DIR")
    [[ "${INPUT_PRINT_CONTEXT:-false}" == "true" ]] && args+=(--print-context)
    [[ -n "${INPUT_DUMP_RENDERED:-}" ]] && args+=(--dump-rendered "$INPUT_DUMP_RENDERED")
    [[ -n "${INPUT_DUMP_SCAFFOLD:-}" ]] && args+=(--dump-scaffold "$INPUT_DUMP_SCAFFOLD")
    ;;
esac

args+=("$INPUT_FILE")

if [[ -n "${INPUT_OUTPUT_FILE:-}" ]]; then
  exec "$ROAS_BIN" "${args[@]}" > "$INPUT_OUTPUT_FILE"
else
  exec "$ROAS_BIN" "${args[@]}"
fi
