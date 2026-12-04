#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENTRYPOINT="$ROOT_DIR/entrypoint.sh"
ACTION_YML="$ROOT_DIR/action.yml"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

MOCK_ROAS="$TMP_DIR/mock-roas"
cat > "$MOCK_ROAS" <<'EOF'
#!/usr/bin/env bash
for arg in "$@"; do
  printf '%s\n' "$arg"
done
EOF
chmod +x "$MOCK_ROAS"

pass=0
fail=0

assert_argv() {
  local name="$1"
  local expected="$2"
  shift 2

  local actual
  if ! actual="$(env -i PATH="$PATH" ROAS_BIN="$MOCK_ROAS" "$@" bash "$ENTRYPOINT")"; then
    echo "FAIL [$name]: entrypoint exited non-zero" >&2
    fail=$((fail + 1))
    return
  fi

  if [[ "$actual" != "$expected" ]]; then
    echo "FAIL [$name]: argv mismatch" >&2
    echo "  expected:" >&2
    printf '    %s\n' "$expected" >&2
    echo "  actual:" >&2
    printf '    %s\n' "$actual" >&2
    fail=$((fail + 1))
    return
  fi

  pass=$((pass + 1))
}

assert_exit_code() {
  local name="$1"
  local want_code="$2"
  shift 2

  local rc=0
  env -i PATH="$PATH" ROAS_BIN="$MOCK_ROAS" "$@" bash "$ENTRYPOINT" >/dev/null 2>&1 || rc=$?
  if [[ "$rc" -ne "$want_code" ]]; then
    echo "FAIL [$name]: expected exit $want_code, got $rc" >&2
    fail=$((fail + 1))
    return
  fi

  pass=$((pass + 1))
}

# --- Validation / error cases ---

assert_exit_code "unknown subcommand" 2 \
  INPUT_SUBCOMMAND="openapi nope" INPUT_FILE="spec.yaml"

assert_exit_code "missing file" 2 \
  INPUT_SUBCOMMAND="openapi validate"

assert_exit_code "openapi convert missing to" 2 \
  INPUT_SUBCOMMAND="openapi convert" INPUT_FILE="spec.yaml"

assert_exit_code "openapi generate missing out" 2 \
  INPUT_SUBCOMMAND="openapi generate" INPUT_FILE="spec.yaml" INPUT_TARGET="rust"

assert_exit_code "overlay convert missing to" 2 \
  INPUT_SUBCOMMAND="overlay convert" INPUT_FILE="overlay.yaml"

assert_exit_code "overlay apply missing overlay" 2 \
  INPUT_SUBCOMMAND="overlay apply" INPUT_FILE="spec.yaml"

assert_exit_code "arazzo convert missing to" 2 \
  INPUT_SUBCOMMAND="arazzo convert" INPUT_FILE="wf.yaml"

assert_exit_code "asyncapi convert missing to" 2 \
  INPUT_SUBCOMMAND="asyncapi convert" INPUT_FILE="events.yaml"

assert_exit_code "asyncapi generate missing out" 2 \
  INPUT_SUBCOMMAND="asyncapi generate" INPUT_FILE="events.yaml" INPUT_TARGET="rust"

# --- Legacy aliases and default ---

assert_argv "default subcommand" \
  $'openapi\nvalidate\nspec.yaml' \
  INPUT_FILE="spec.yaml"

assert_argv "legacy validate alias" \
  $'openapi\nvalidate\nspec.yaml' \
  INPUT_SUBCOMMAND="validate" INPUT_FILE="spec.yaml"

assert_argv "legacy convert alias" \
  $'openapi\nconvert\n--to\nv3.2\nspec.yaml' \
  INPUT_SUBCOMMAND="convert" INPUT_TO="v3.2" INPUT_FILE="spec.yaml"

# --- openapi validate ---

assert_argv "openapi validate all flags" \
  $'openapi\nvalidate\n--format\nyaml\n--from\nv3.0\n--load\nfile\n--load\nhttp\n--ignore\nmissing-tags\n--ignore\nunknown-fields\n--print\nspec.yaml' \
  INPUT_SUBCOMMAND="openapi validate" \
  INPUT_FILE="spec.yaml" \
  INPUT_FORMAT="yaml" \
  INPUT_FROM="v3.0" \
  INPUT_LOAD="file http" \
  INPUT_IGNORE="missing-tags unknown-fields" \
  INPUT_PRINT="true"

# --- openapi convert ---

assert_argv "openapi convert all flags" \
  $'openapi\nconvert\n--to\nv3.2\n--from\nv3.0\n--output-format\njson\n--merge\nfirst layer.yaml\n--merge\nsecond.yaml\n--merge-option\nbase-wins\n--merge-option\ndeep-merge-object-schemas\n--apply\npatch one.yaml\n--apply\npatch two.yaml\n--apply-option\nerror-on-zero-match\n--collapse\n--load\nfile\nspec.yaml' \
  INPUT_SUBCOMMAND="openapi convert" \
  INPUT_FILE="spec.yaml" \
  INPUT_TO="v3.2" \
  INPUT_FROM="v3.0" \
  INPUT_OUTPUT_FORMAT="json" \
  INPUT_MERGE=$'first layer.yaml\nsecond.yaml' \
  INPUT_MERGE_OPTIONS="base-wins deep-merge-object-schemas" \
  INPUT_APPLY=$'patch one.yaml\npatch two.yaml' \
  INPUT_APPLY_OPTIONS="error-on-zero-match" \
  INPUT_COLLAPSE="true" \
  INPUT_LOAD="file"

# --- openapi generate ---

assert_argv "openapi generate rust minimal" \
  $'openapi\ngenerate\n--out\nsrc/api\n--target\nrust\nspec.yaml' \
  INPUT_SUBCOMMAND="openapi generate" \
  INPUT_FILE="spec.yaml" \
  INPUT_OUT="src/api" \
  INPUT_TARGET="rust"

assert_argv "openapi generate all flags" \
  $'openapi\ngenerate\n--format\nyaml\n--out\nsrc/api\n--config\ncodegen.toml\n--target\ngo\n--label\npets\n--ignore\nunknown-fields\n--ignore\nmissing-tags\n--apply\noverlays/one.yaml\n--apply\noverlays/two.yaml\n--apply-option\nerror-on-zero-match\n--apply-option\nerror-on-mixed-kind-match\n--validate\n--allow-codegen-extensions\n--strict\n--allow-partial\n--force\n--replace-source\n--check\n--template-dir\ntemplates\n--print-context\n--dump-rendered\nrendered\n--dump-scaffold\nscaffold\nspec.yaml' \
  INPUT_SUBCOMMAND="openapi generate" \
  INPUT_FILE="spec.yaml" \
  INPUT_FORMAT="yaml" \
  INPUT_OUT="src/api" \
  INPUT_CONFIG="codegen.toml" \
  INPUT_TARGET="go" \
  INPUT_LABEL="pets" \
  INPUT_IGNORE="unknown-fields missing-tags" \
  INPUT_APPLY=$'overlays/one.yaml\noverlays/two.yaml' \
  INPUT_APPLY_OPTIONS="error-on-zero-match error-on-mixed-kind-match" \
  INPUT_VALIDATE="true" \
  INPUT_ALLOW_CODEGEN_EXTENSIONS="true" \
  INPUT_STRICT="true" \
  INPUT_ALLOW_PARTIAL="true" \
  INPUT_FORCE="true" \
  INPUT_REPLACE_SOURCE="true" \
  INPUT_CHECK="true" \
  INPUT_TEMPLATE_DIR="templates" \
  INPUT_PRINT_CONTEXT="true" \
  INPUT_DUMP_RENDERED="rendered" \
  INPUT_DUMP_SCAFFOLD="scaffold"

# --- overlay ---

assert_argv "overlay validate with unknown-fields" \
  $'overlay\nvalidate\n--ignore\nunknown-fields\n--print\noverlay.yaml' \
  INPUT_SUBCOMMAND="overlay validate" \
  INPUT_FILE="overlay.yaml" \
  INPUT_IGNORE="unknown-fields" \
  INPUT_PRINT="true"

assert_argv "overlay convert to v1.2" \
  $'overlay\nconvert\n--to\nv1.2\n--output-format\njson\noverlay.yaml' \
  INPUT_SUBCOMMAND="overlay convert" \
  INPUT_FILE="overlay.yaml" \
  INPUT_TO="v1.2" \
  INPUT_OUTPUT_FORMAT="json"

assert_argv "overlay apply with strict" \
  $'overlay\napply\n--overlay\nfirst overlay.yaml\n--overlay\nsecond.yaml\n--apply-option\nerror-on-zero-match\n--output-format\nyaml\n--strict\nspec.yaml' \
  INPUT_SUBCOMMAND="overlay apply" \
  INPUT_FILE="spec.yaml" \
  INPUT_OVERLAY=$'first overlay.yaml\nsecond.yaml' \
  INPUT_APPLY_OPTIONS="error-on-zero-match" \
  INPUT_OUTPUT_FORMAT="yaml" \
  INPUT_STRICT="true"

# --- arazzo ---

assert_argv "arazzo validate with unknown-fields" \
  $'arazzo\nvalidate\n--ignore\nunknown-fields\n--print\nwf.yaml' \
  INPUT_SUBCOMMAND="arazzo validate" \
  INPUT_FILE="wf.yaml" \
  INPUT_IGNORE="unknown-fields" \
  INPUT_PRINT="true"

assert_argv "arazzo check all flags" \
  $'arazzo\ncheck\n--format\nyaml\n--ignore\nempty-info-title\n--ignore\nunknown-fields\n--output-format\njson\nwf.yaml' \
  INPUT_SUBCOMMAND="arazzo check" \
  INPUT_FILE="wf.yaml" \
  INPUT_FORMAT="yaml" \
  INPUT_IGNORE="empty-info-title unknown-fields" \
  INPUT_OUTPUT_FORMAT="json"

assert_argv "arazzo convert" \
  $'arazzo\nconvert\n--to\nv1.1\n--output-format\njson\nwf.yaml' \
  INPUT_SUBCOMMAND="arazzo convert" \
  INPUT_FILE="wf.yaml" \
  INPUT_TO="v1.1" \
  INPUT_OUTPUT_FORMAT="json"

assert_argv "arazzo list" \
  $'arazzo\nlist\n--format\nyaml\nwf.yaml' \
  INPUT_SUBCOMMAND="arazzo list" \
  INPUT_FILE="wf.yaml" \
  INPUT_FORMAT="yaml"

assert_argv "arazzo run all flags" \
  $'arazzo\nrun\n--workflow\nbuyPet\n--input\npetId=7\n--input\nnote=a gift\n--inputs\ninputs.yaml\n--skip-input-validation\n--schema\nhttps://example.com/in.json=./in.json\n--source\npetStore=./openapi.yaml\n--source-document\n./extra.yaml\n--source-document\n./schema.json\n--load-all-sources\n--source-max-documents\n128\n--source-max-depth\n16\n--allow-source-retrieval-aliases\n--base-url\npetStore=http://127.0.0.1:8080\n--base-url\nshared.petStore=http://127.0.0.1:8081\n--header\nAuthorization: Bearer secret token\n--load\nfile\n--load\nhttp\n--ignore\nunknown-fields\n--max-steps\n50\n--timeout\n15000\n--parallel\n4\n--output-format\njson\n--quiet\nwf.yaml' \
  INPUT_SUBCOMMAND="arazzo run" \
  INPUT_FILE="wf.yaml" \
  INPUT_WORKFLOW="buyPet" \
  INPUT_INPUT=$'petId=7\nnote=a gift' \
  INPUT_INPUTS="inputs.yaml" \
  INPUT_SKIP_INPUT_VALIDATION="true" \
  INPUT_SCHEMA="https://example.com/in.json=./in.json" \
  INPUT_SOURCE="petStore=./openapi.yaml" \
  INPUT_SOURCE_DOCUMENT=$'./extra.yaml\n./schema.json' \
  INPUT_LOAD_ALL_SOURCES="true" \
  INPUT_SOURCE_MAX_DOCUMENTS="128" \
  INPUT_SOURCE_MAX_DEPTH="16" \
  INPUT_ALLOW_SOURCE_RETRIEVAL_ALIASES="true" \
  INPUT_BASE_URL=$'petStore=http://127.0.0.1:8080\nshared.petStore=http://127.0.0.1:8081' \
  INPUT_HEADER="Authorization: Bearer secret token" \
  INPUT_LOAD="file http" \
  INPUT_IGNORE="unknown-fields" \
  INPUT_MAX_STEPS="50" \
  INPUT_TIMEOUT="15000" \
  INPUT_PARALLEL="4" \
  INPUT_OUTPUT_FORMAT="json" \
  INPUT_QUIET="true"

# --- asyncapi ---

assert_argv "asyncapi validate no check" \
  $'asyncapi\nvalidate\nevents.yaml' \
  INPUT_SUBCOMMAND="asyncapi validate" \
  INPUT_FILE="events.yaml"

assert_argv "asyncapi validate with checks" \
  $'asyncapi\nvalidate\n--check\nunused-channel-parameter\n--check\nunknown-fields\n--check\nexternal-reference\n--print\nevents.yaml' \
  INPUT_SUBCOMMAND="asyncapi validate" \
  INPUT_FILE="events.yaml" \
  INPUT_CHECK="unused-channel-parameter unknown-fields external-reference" \
  INPUT_PRINT="true"

assert_argv "asyncapi convert all flags" \
  $'asyncapi\nconvert\n--to\nv3.1\n--output-format\nyaml\n--strict\n--quiet\nevents.yaml' \
  INPUT_SUBCOMMAND="asyncapi convert" \
  INPUT_FILE="events.yaml" \
  INPUT_TO="v3.1" \
  INPUT_OUTPUT_FORMAT="yaml" \
  INPUT_STRICT="true" \
  INPUT_QUIET="true"

assert_argv "asyncapi generate rust minimal" \
  $'asyncapi\ngenerate\n--out\nsrc/events\n--target\nrust\nevents.yaml' \
  INPUT_SUBCOMMAND="asyncapi generate" \
  INPUT_FILE="events.yaml" \
  INPUT_OUT="src/events" \
  INPUT_TARGET="rust"

assert_argv "asyncapi generate all flags" \
  $'asyncapi\ngenerate\n--format\nyaml\n--out\nsrc/events\n--config\ncodegen.toml\n--target\ngo\n--label\nevents\n--ignore\nunknown-fields\n--ignore\nunused-channel-parameter\n--validate\n--envelopes\n--allow-codegen-extensions\n--strict\n--allow-partial\n--force\n--replace-source\n--check\n--template-dir\ntemplates\n--print-context\n--dump-rendered\nrendered\n--dump-scaffold\nscaffold\nevents.yaml' \
  INPUT_SUBCOMMAND="asyncapi generate" \
  INPUT_FILE="events.yaml" \
  INPUT_FORMAT="yaml" \
  INPUT_OUT="src/events" \
  INPUT_CONFIG="codegen.toml" \
  INPUT_TARGET="go" \
  INPUT_LABEL="events" \
  INPUT_IGNORE="unknown-fields unused-channel-parameter" \
  INPUT_VALIDATE="true" \
  INPUT_ENVELOPES="true" \
  INPUT_ALLOW_CODEGEN_EXTENSIONS="true" \
  INPUT_STRICT="true" \
  INPUT_ALLOW_PARTIAL="true" \
  INPUT_FORCE="true" \
  INPUT_REPLACE_SOURCE="true" \
  INPUT_CHECK="true" \
  INPUT_TEMPLATE_DIR="templates" \
  INPUT_PRINT_CONTEXT="true" \
  INPUT_DUMP_RENDERED="rendered" \
  INPUT_DUMP_SCAFFOLD="scaffold"

# --- output-file redirection ---

OUT_FILE="$TMP_DIR/captured.out"
env -i PATH="$PATH" ROAS_BIN="$MOCK_ROAS" \
  INPUT_SUBCOMMAND="arazzo check" \
  INPUT_FILE="wf.yaml" \
  INPUT_OUTPUT_FORMAT="json" \
  INPUT_OUTPUT_FILE="$OUT_FILE" \
  bash "$ENTRYPOINT"
if [[ "$(cat "$OUT_FILE")" == $'arazzo\ncheck\n--output-format\njson\nwf.yaml' ]]; then
  pass=$((pass + 1))
else
  echo "FAIL [output-file redirection]: unexpected content: $(cat "$OUT_FILE")" >&2
  fail=$((fail + 1))
fi

# --- action.yml hyphenated input forwarding invariant ---

action_yml_content="$(<"$ACTION_YML")"
in_inputs=0
while IFS= read -r line; do
  if [[ "$line" == "inputs:" ]]; then
    in_inputs=1
    continue
  fi
  if [[ "$in_inputs" -eq 1 && "$line" =~ ^[a-z] ]]; then
    break
  fi
  if [[ "$in_inputs" -eq 1 && "$line" =~ ^[[:space:]]{2}([a-z0-9-]+):$ ]]; then
    input_name="${BASH_REMATCH[1]}"
    if [[ "$input_name" == *-* ]]; then
      env_name="INPUT_$(printf '%s' "$input_name" | tr '[:lower:]-' '[:upper:]_')"
      expected_line="    ${env_name}: \${{ inputs.${input_name} }}"
      if grep -Fqx "$expected_line" <<< "$action_yml_content"; then
        pass=$((pass + 1))
      else
        echo "FAIL [action.yml env]: missing '$expected_line' for hyphenated input '$input_name'" >&2
        fail=$((fail + 1))
      fi
    fi
  fi
done <<< "$action_yml_content"

echo "entrypoint_test: $pass passed, $fail failed"
[[ "$fail" -eq 0 ]]
