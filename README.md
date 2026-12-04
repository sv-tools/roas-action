# roas-action

GitHub Action that runs [`roas`](https://github.com/sv-tools/roas) to validate,
convert, or generate Rust/Go types from OpenAPI specifications (Swagger 2.0,
OpenAPI 3.0.x / 3.1.x / 3.2.x), to validate, convert, or apply
[OpenAPI Overlay](https://spec.openapis.org/overlay/latest.html) documents
(Overlay 1.0 / 1.1 / 1.2), to validate, check, convert, list, or *run*
[OpenAPI Arazzo](https://spec.openapis.org/arazzo/latest.html) workflow
descriptions (Arazzo 1.0 / 1.1), and to validate, convert, or generate Rust/Go
types from [AsyncAPI](https://www.asyncapi.com/docs/reference) documents
(AsyncAPI 2.6 / 3.0 / 3.1).

The action is Docker-based and wraps the official
[`ghcr.io/sv-tools/roas`](https://github.com/sv-tools/roas/pkgs/container/roas)
image.

## Stability

From 1.0 the action's surface follows semver: the input names, the values
`subcommand` accepts, and the meaning of the exit codes do not change
incompatibly without a major bump. A new input, a new `subcommand` value, or a
new value an existing input accepts is a minor release. The action exits `2`
when its own inputs are wrong — an unknown `subcommand`, a missing `file`, a
`convert` without `to`, an `openapi generate` or `asyncapi generate` without
`out` — and otherwise passes `roas`'s exit code through unchanged.

Not covered: the version of `roas` the image wraps, which is bumped by
automation in any release, patch ones included, so the wording of the
diagnostics and reports it prints can change under a pin to `@v1`.

Publishing a release moves the floating `v1` and `v1.x` tags to it, so
`sv-tools/roas-action@v1` tracks the latest 1.x. Pin a full
`sv-tools/roas-action@v1.0.0` where an exact `roas` build matters.

## Usage

### Validate

`openapi validate` is the default, so the subcommand can be left out:

```yaml
- uses: sv-tools/roas-action@v1
  with:
    file: openapi.yaml
```

With external `$ref` loading and a few checks skipped:

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: openapi validate
    file: openapi.yaml
    load: file http
    ignore: missing-tags unused-tags
```

### Convert

Upconvert a spec to OpenAPI 3.2 and write the result next to the source:

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: openapi convert
    file: openapi.yaml
    to: v3.2
    output-file: openapi.v3_2.yaml
```

Layer additional specs on top of a base via `merge`:

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: openapi convert
    file: openapi.yaml
    to: v3.2
    merge: |
      overlays/prod.yaml
      overlays/eu.yaml
    output-file: openapi.merged.yaml
```

Apply OpenAPI Overlay documents while converting (`apply` runs last in the
pipeline: convert → merge → apply → collapse):

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: openapi convert
    file: openapi.yaml
    to: v3.2
    apply: |
      overlays/add-servers.overlay.yaml
      overlays/redact-internal.overlay.yaml
    output-file: openapi.overlaid.yaml
```

### Generate code

Generate Rust types (with `validate()` methods) from an OpenAPI description of
any supported version into an output directory:

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: openapi generate
    file: openapi.yaml
    target: rust
    out: src/api
    validate: 'true'
```

Drive generation with a TOML configuration file, OpenAPI Overlays, and custom
template overrides:

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: openapi generate
    file: openapi.yaml
    config: codegen.toml
    out: src/api
    label: petstore
    apply: |
      overlays/formats.overlay.yaml
    template-dir: templates
    allow-codegen-extensions: 'true'
```

Inspect the template JSON context (capturing stdout with `output-file`) or
scaffold a starter template override directory (works for both Rust and Go):

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: openapi generate
    file: openapi.yaml
    target: rust
    out: src/api
    print-context: 'true'
    output-file: context.json
```

```yaml
- run: mkdir -p my-templates
- uses: sv-tools/roas-action@v1
  with:
    subcommand: openapi generate
    file: openapi.yaml
    target: go
    out: api
    dump-scaffold: my-templates
```

> [!NOTE]
> The action's container image ships without `rustfmt` and `gofmt`. Inside the
> container, `openapi generate` with `target: rust` writes valid unformatted
> Rust code with a warning, and `print-context` / `dump-scaffold` work for both
> Rust and Go. Rust `check: 'true'` / `strict: 'true'` and Go code generation
> (`target: go`) require `rustfmt` or `gofmt` on `PATH`; for those CI checks,
> install the `roas` CLI directly on a runner that has your Rust or Go
> toolchain installed.

### Overlay documents

Validate an OpenAPI Overlay document (1.0, 1.1, or 1.2):

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: overlay validate
    file: overlays/add-servers.overlay.yaml
```

Upconvert an Overlay 1.0 document to Overlay 1.2:

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: overlay convert
    file: overlays/add-servers.overlay.yaml
    to: v1.2
    output-file: add-servers.v1_2.overlay.yaml
```

Apply one or more overlays to a target spec (`file` is the spec, `overlay`
lists the overlays, applied in order). For Overlay 1.2 documents with
`extends`, set `strict: 'true'` to fail instead of warning when `extends` does
not identify the target spec:

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: overlay apply
    file: openapi.yaml
    overlay: |
      overlays/add-servers.overlay.yaml
      overlays/redact-internal.overlay.yaml
    strict: 'true'
    output-file: openapi.overlaid.yaml
```

### Arazzo descriptions

Arazzo *describes* sequences of API calls. There is no transform/apply
step as there is for Overlay; instead the group reads a description
(`validate`, `check`, `convert`, `list`) and can carry it out (`run`). The
version is detected from the top-level `arazzo` field.

Validate an Arazzo workflow description:

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: arazzo validate
    file: workflows/checkout.arazzo.yaml
```

Check an Arazzo description the way an editor does — reading even damaged text
and emitting located findings (`text`, `json`, or `yaml`) for CI annotations or
tooling:

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: arazzo check
    file: workflows/checkout.arazzo.yaml
    output-format: json
    output-file: arazzo-findings.json
```

Upconvert an Arazzo 1.0 description to Arazzo 1.1:

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: arazzo convert
    file: workflows/checkout.arazzo.yaml
    to: v1.1
    output-file: checkout.v1_1.arazzo.yaml
```

See what a description offers, and what each workflow takes:

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: arazzo list
    file: workflows/checkout.arazzo.yaml
```

#### Running a workflow

`arazzo run` is the one subcommand that talks to an API rather than
reading a document: it performs every step's request and reports what
happened. The description is validated first, and the step exits non-zero
when the workflow fails.

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: arazzo run
    file: workflows/checkout.arazzo.yaml
    workflow: buyPet
    load: file
    input: |
      petId=7
      note=a gift
    output-file: outputs.yaml
```

The run needs the source descriptions the steps name. Either point at
them directly with `source` (or preload additional sources, schemas, or
standalone Path Item reference documents with `source-document`), or let `load`
fetch what the description already points at — `load: file` for paths beside
it, `load: http` for remote URLs, exactly as on `openapi validate`.

`input` values are read as JSON where they are JSON, so `petId=7` is a
number and `petId=seven` a string; `inputs` takes a whole JSON or YAML
object, which `input` overrides per name. Workflow inputs are validated
against JSON Schema 2020-12 by default; supply offline external schema
resources with `schema` (`URI=FILE`), or opt out with
`skip-input-validation: 'true'`.

`base-url` sends a source description's requests somewhere else — a
workflow written against production, run against a test server (use dotted
names like `shared.petStore=URL` for external Arazzo sources) — and
`header` adds a header to every request a step does not set itself:

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: arazzo run
    file: workflows/checkout.arazzo.yaml
    workflow: buyPet
    source: petStore=openapi.yaml
    base-url: petStore=http://127.0.0.1:8080
    header: |
      Authorization: Bearer ${{ secrets.API_TOKEN }}
    max-steps: '50'
    timeout: '30000'
    parallel: '4'
```

The step-by-step report goes to stderr and the workflow's outputs to
stdout in the input's format, so `output-file` captures the outputs
alone; `quiet` silences the report and `output-format` overrides the
format. `max-steps` bounds a `goto` that loops, `timeout` bounds total run
duration in milliseconds, and `parallel` lets up to `N` eligible HTTP requests
run concurrently.

### AsyncAPI documents

AsyncAPI describes event-driven APIs. The group supports `validate`, `convert`,
and `generate`; the version is detected from the top-level `asyncapi` field
(`2.6.x`, `3.0.x`, `3.1.x`).

Validate an AsyncAPI document:

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: asyncapi validate
    file: events/streetlights.asyncapi.yaml
```

Unlike the other validate commands, this one takes `check` rather than
`ignore`, because one of its values *adds* a check:

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: asyncapi validate
    file: events/streetlights.asyncapi.yaml
    check: unused-channel-parameter external-reference
```

Upconvert an AsyncAPI 2.6 document to 3.0:

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: asyncapi convert
    file: events/streetlights.asyncapi.yaml
    to: v3.0
    output-file: streetlights.v3_0.asyncapi.yaml
```

2.6 → 3.x is *lossy* — v3 reshaped the document, so channel keys have to
be invented and some things cannot be carried across. What the conversion
decided is reported on stderr (stdout stays the document alone, so
`output-file` is unaffected); `quiet` silences that report, and `strict`
turns any note into a failure with nothing written to stdout:

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: asyncapi convert
    file: events/streetlights.asyncapi.yaml
    to: v3.1
    strict: 'true'
    output-file: streetlights.v3_1.asyncapi.yaml
```

3.0 → 3.1 and same-version conversions are lossless and report nothing.

Generate Rust types (with `validate()` methods and optional message/channel
envelopes) from an AsyncAPI 2.6, 3.0, or 3.1 description (collecting
`components.schemas` as well as inline message `payload` and `headers` schemas):

```yaml
- uses: sv-tools/roas-action@v1
  with:
    subcommand: asyncapi generate
    file: events/streetlights.asyncapi.yaml
    target: rust
    out: src/events
    label: streetlights
    validate: 'true'
    envelopes: 'true'
```

`asyncapi generate` shares the same codegen inputs as `openapi generate`
(`config`, `target`, `label`, `validate`, `allow-codegen-extensions`, `strict`,
`allow-partial`, `force`, `replace-source`, `check`, `template-dir`,
`print-context`, `dump-rendered`, `dump-scaffold`) except `apply` /
`apply-options` (Overlays are OpenAPI-only), and adds `envelopes` to opt into
pure in-memory message envelopes, channel message enums, and channel
address/parameter helpers (overriding `[asyncapi] envelopes` in `config`).
Unlike `asyncapi validate`, it
accepts `ignore` for relaxable validation checks (`empty-info-title`,
`empty-info-version`, `unused-channel-parameter`, `unknown-fields`). The same
container-image note for `rustfmt` / `gofmt` under
[Generate code](#generate-code) applies here.

## Inputs

"Applies to" abbreviations: **V** = `openapi validate`, **C** = `openapi convert`,
**G** = `openapi generate`, **OV** = `overlay validate`, **OC** = `overlay convert`,
**OA** = `overlay apply`, **AV** = `arazzo validate`, **AK** = `arazzo check`,
**AC** = `arazzo convert`, **AR** = `arazzo run`, **AL** = `arazzo list`,
**SV** = `asyncapi validate`, **SC** = `asyncapi convert`, **SG** = `asyncapi generate`.

| Name                             | Required | Default            | Applies to                | Description                                                                                                                                                     |
|----------------------------------|----------|--------------------|---------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `subcommand`                     | no       | `openapi validate` | —                         | `openapi validate`, `openapi convert`, `openapi generate`, `overlay validate`, `overlay convert`, `overlay apply`, `arazzo validate`, `arazzo check`, `arazzo convert`, `arazzo run`, `arazzo list`, `asyncapi validate`, `asyncapi convert`, or `asyncapi generate`. The bare `validate` and `convert` still work — see [subcommand names](#subcommand-names). |
| `file`                           | yes      | —                  | all                       | Positional input: the spec (V, C, G, OA), the Overlay document (OV, OC), the Arazzo description (AV, AK, AC, AR, AL), or the AsyncAPI document (SV, SC, SG), relative to the repo root. |
| `from`                           | no       | —                  | V, C                      | Force the input spec version. One of `v2`, `v3.0`, `v3.1`, `v3.2`.                                                                                              |
| `to`                             | yes\*    | —                  | C, OC, AC, SC             | Target version. For C: `v3.0`/`v3.1`/`v3.2` etc. For OC: `v1.0`/`v1.1`/`v1.2`. For AC: `v1.0`/`v1.1`. For SC: `v2.6`/`v3.0`/`v3.1`. Required for all four.      |
| `merge`                          | no       | —                  | C                         | Newline-separated list of specs to merge on top of the base after version conversion.                                                                           |
| `merge-options`                  | no       | —                  | C                         | Whitespace-separated merge options (requires `merge`). See [merge options](#merge-options).                                                                     |
| `apply`                          | no       | —                  | C, G                      | Newline-separated Overlay documents to apply (on C: after merge, before collapse; on G: before validation and generation).                                      |
| `overlay`                        | yes\*    | —                  | OA                        | Newline-separated Overlay documents to apply to the spec. Required when `subcommand: overlay apply`.                                                            |
| `apply-options`                  | no       | —                  | C, G, OA                  | Whitespace-separated overlay apply options. See [overlay apply options](#overlay-apply-options).                                                                |
| `collapse`                       | no       | `false`            | C                         | Lift inline components into the root bag and replace call sites with `$ref`s.                                                                                   |
| `out`                            | yes\*    | —                  | G, SG                     | Output directory for generated files, created if missing. Required when `subcommand` is `openapi generate` or `asyncapi generate`.                              |
| `config`                         | no       | —                  | G, SG                     | Path to a TOML codegen configuration file. Relative paths inside it resolve against its directory; action inputs override its values.                           |
| `target`                         | yes\*    | —                  | G, SG                     | Target language to generate: `rust` or `go`. Required here or in `config`.                                                                                      |
| `label`                          | no       | file stem          | G, SG                     | Names this generation target in the output directory manifest and default generated file name.                                                                  |
| `validate`                       | no       | `false`            | G, SG                     | Generate a `validate()` method on every type checking constraints its type cannot express. Overrides `validation` in `config`.                                  |
| `envelopes`                      | no       | `false`            | SG                        | Emit pure in-memory message envelopes, channel message enums, and channel address/parameter helpers alongside schema types. Overrides `asyncapi.envelopes` in `config`. |
| `allow-codegen-extensions`       | no       | `false`            | G, SG                     | Apply code-bearing extensions from the description (`x-rust-attrs`).                                                                                            |
| `allow-partial`                  | no       | `false`            | G, SG                     | Write the files that could be generated even when some types could not.                                                                                         |
| `force`                          | no       | `false`            | G, SG                     | Overwrite existing files not owned by any generation manifest.                                                                                                  |
| `replace-source`                 | no       | `false`            | G, SG                     | Let this description take a label recorded for a different source after moving/renaming the spec or output directory.                                           |
| `template-dir`                   | no       | —                  | G, SG                     | Directory of template overrides holding `roas-templates.toml` (`template_api = 1`). Overrides `template_dir` in `config`.                                       |
| `print-context`                  | no       | `false`            | G, SG                     | Print the JSON context the templates receive to stdout and write nothing.                                                                                       |
| `dump-rendered`                  | no       | —                  | G, SG                     | Existing directory apart from `out` into which raw rendered templates are also written before syntax check and formatting.                                      |
| `dump-scaffold`                  | no       | —                  | G, SG                     | Existing directory apart from `out` into which a starter template override directory is written instead of generating code.                                     |
| `workflow`                       | yes\*    | —                  | AR                        | The workflow to run. Required when the description offers more than one; `arazzo list` says what it offers.                                                     |
| `input`                          | no       | —                  | AR                        | Newline-separated workflow inputs as `NAME=VALUE`. Each value is read as JSON where it is JSON, as a string otherwise.                                          |
| `inputs`                         | no       | —                  | AR                        | Path to a JSON or YAML object of workflow inputs. Anything `input` names as well wins over it.                                                                  |
| `skip-input-validation`          | no       | `false`            | AR                        | Disable JSON Schema 2020-12 validation of workflow inputs.                                                                                                      |
| `schema`                         | no       | —                  | AR                        | Newline-separated offline input-schema resources as `URI=FILE`.                                                                                                 |
| `source`                         | no       | —                  | AR                        | Newline-separated source descriptions as `NAME=PATH`. Without this, `load` fetches what the description points at.                                              |
| `source-document`                | no       | —                  | AR                        | Newline-separated source, schema, or standalone Path Item reference files to preload without a root alias.                                                      |
| `load-all-sources`               | no       | `false`            | AR                        | Traverse every declared source, including linked Arazzo documents (fetching still requires `load`).                                                             |
| `source-max-documents`           | no       | `256`              | AR                        | Source-graph document/fetch-attempt budget, separate from workflow limits.                                                                                      |
| `source-max-depth`               | no       | `32`               | AR                        | Source-graph expansion depth budget (entry document is depth zero).                                                                                             |
| `allow-source-retrieval-aliases` | no       | `false`            | AR                        | Allow noncanonical Arazzo retrieval aliases instead of canonical `$self` identities.                                                                            |
| `base-url`                       | no       | —                  | AR                        | Newline-separated `NAME=URL` pairs sending that source description's requests elsewhere. Supports dotted `ALIAS.SOURCE=URL` for external Arazzo sources.        |
| `header`                         | no       | —                  | AR                        | Newline-separated `Name: value` headers added to every request a step does not set itself.                                                                      |
| `max-steps`                      | no       | —                  | AR                        | Stop the run after this many steps, in case a `goto` loops.                                                                                                     |
| `timeout`                        | no       | —                  | AR                        | Stop the run if it has not finished after this many milliseconds.                                                                                               |
| `parallel`                       | no       | —                  | AR                        | Maximum number of eligible HTTP requests in flight at once (positive integer).                                                                                  |
| `format`                         | no       | auto               | all                       | Force input format: `json` or `yaml`. By default inferred from the file extension.                                                                              |
| `load`                           | no       | —                  | V, C\*\*, AR              | Whitespace-separated loaders: `file`, `http`. On V/C they load `$ref`s (on `openapi convert` requires `collapse: true`); on AR they fetch source descriptions.  |
| `ignore`                         | no       | —                  | V, G, OV, AV, AK, AR, SG  | Whitespace-separated checks to skip. See [validation checks](#validation-checks).                                                                               |
| `check`                          | no       | —                  | SV, G, SG                 | On SV: whitespace-separated checks to adjust (see [AsyncAPI checks](#asyncapi-checks)). On G/SG: set to `true` to check without writing and fail if out of date. |
| `print`                          | no       | `false`            | V, OV, AV, SV             | If `true`, echo the parsed spec/overlay/description/document on stdout (diagnostics stay on stderr).                                                            |
| `strict`                         | no       | `false`            | SC, OA, G, SG             | On SC: fail on lossy conversion. On OA: fail on Overlay 1.2 `extends` mismatch. On G/SG: treat every warning as an error.                                       |
| `quiet`                          | no       | `false`            | SC, AR                    | If `true`, do not print the report on stderr.                                                                                                                   |
| `output-format`                  | no       | match in\*         | C, OC, OA, AK, AC, AR, SC | Force output format: `json` or `yaml` (for AK: `text`, `json`, or `yaml`, defaulting to `text`).                                                                |
| `output-file`                    | no       | stdout             | all                       | Write command output to this path. If unset, output streams to the action log. On AR this is workflow outputs; on G/SG with `print-context` it is the JSON context. |

### Validation checks

For `openapi validate` and `openapi generate`, values accepted by `ignore`
(passed straight through as `--ignore`):

```
missing-tags, external-references, invalid-urls, non-uniq-operation-ids,
unused-path-items, unused-tags, unused-schemas, unused-parameters,
unused-responses, unused-server-variables, unused-examples,
unused-request-bodies, unused-headers, unused-security-schemes,
unused-links, unused-callbacks, unused-media-types,
empty-info-title, empty-info-version, empty-response-description,
empty-external-documentation-url, unknown-fields
```

For `overlay validate`, `arazzo validate`, `arazzo check`, and `arazzo run`,
`ignore` accepts `empty-info-title`, `empty-info-version`, and
`unknown-fields`. (`arazzo run` validates the description before it makes any
request.)

For `asyncapi generate`, `ignore` accepts `empty-info-title`,
`empty-info-version`, `unused-channel-parameter`, and `unknown-fields`.

Run `roas openapi validate --help` (or `roas overlay validate --help` /
`roas arazzo validate --help` / `roas asyncapi generate --help`) for the
description of each check.

### AsyncAPI checks

`asyncapi validate` takes `check` instead of `ignore` (passed straight
through as `roas asyncapi validate --check`), because one of the five
values adds a check rather than skipping one:

- `empty-info-title` — allow an empty `info.title` (still required to be present).
- `empty-info-version` — allow an empty `info.version` (still required to be present).
- `unused-channel-parameter` — allow a channel parameter that never appears as a
  `{placeholder}` in the channel's `address`.
- `unknown-fields` — allow keys an object does not define, other than `x-` extensions.
- `external-reference` — **adds** a check: report any `$ref` pointing outside the
  document, requiring it to be self-contained. Off by default.

### Overlay apply options

Values accepted by `apply-options` (passed straight through as
`--apply-option`, for `openapi convert` with `apply`, `openapi generate` with
`apply`, and `overlay apply`):

- `error-on-zero-match` — fail when an action's `target` JSONPath selects zero
  nodes. By default a zero-match action is a no-op (per the Overlay spec).
- `error-on-mixed-kind-match` — fail when an `update` action's `target` selects
  a mix of objects and arrays. Normative in Overlay 1.1; this opts 1.0 in.

### Merge options

Values accepted by `merge-options` (passed straight through as
`roas openapi convert --merge-option`; defaults are "incoming wins" on scalar conflicts,
base retains `info`/`openapi`, refs replace silently, schemas are leaves):

- `base-wins` — reverse the default "incoming wins" policy.
- `error-on-conflict` — abort on the first real collision with a non-zero exit.
- `deep-merge-object-schemas` — deep-merge object schemas instead of leaf-replace.
- `merge-info` — allow `info`/`openapi`/`swagger` to merge instead of being preserved from base.
- `replace-lists-when-empty` — allow an empty incoming list (`servers`, `security`, …) to clear a populated base list.

### Subcommand names

roas 0.12 gave OpenAPI a subcommand group of its own, so `roas validate`
and `roas convert` became `roas openapi validate` and `roas openapi
convert` — every specification is now addressed the same way. This action
follows that naming, and still accepts the bare `validate` and `convert`
as aliases, so workflows written against earlier releases keep working
unchanged. New workflows should prefer the `openapi` spellings.

`roas openapi preview` renders a description in a browser and is not
wrapped by this action, having nowhere useful to open on a runner.

## How it works

The action's `Dockerfile` is a multi-stage build:

1. `FROM ghcr.io/sv-tools/roas:<version> AS src` pulls the upstream distroless
   image only as a source for the `roas` binary. The tag is pinned to an exact
   `roas` release and bumped by automation when a new one is published.
2. The final stage is `debian:trixie-slim` (Debian 13, GLIBC 2.41 — required
   because the upstream `roas` binary is linked against GLIBC ≥ 2.39) with
   `ca-certificates` installed so TLS can be validated when following remote
   `$ref`s (`--load http`) and when `arazzo run` calls an HTTPS API.
3. `entrypoint.sh` translates the action's `INPUT_*` env vars into the
   appropriate `roas` argv and `exec`s the binary.

GitHub builds this image the first time the action runs on a runner and caches
the layers for subsequent jobs.

## License

Licensed under either of [Apache License, Version 2.0](LICENSE-APACHE) or
[MIT license](LICENSE-MIT) at your option.
