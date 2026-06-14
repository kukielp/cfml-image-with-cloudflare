# cloudflareimages — CFML library for Cloudflare Workers AI image generation

**Date:** 2026-06-14
**Status:** Approved design, ready for implementation planning

## Purpose

A framework-agnostic, drop-in CFML library that wraps Cloudflare Workers AI
**image** endpoints: text-to-image generation, image-to-image, inpainting, and
model discovery. Consumers copy the `cloudflareimages/` folder into any CFML
app — no package manager required.

The single hardest problem the library solves: **Cloudflare's image models do
not return uniformly.** Most (SDXL, SDXL-Lightning, Dreamshaper) return raw PNG
bytes; Flux returns base64-encoded JSON (`{"result":{"image":"<base64>"}}`). The
library hides this so callers always get one consistent result object.

## Cloudflare API facts (the contract we wrap)

- **Run a model:** `POST https://api.cloudflare.com/client/v4/accounts/{account_id}/ai/run/{model}`
  - Auth header: `Authorization: Bearer {api_token}`
  - JSON body fields (vary by model): `prompt`, `negative_prompt`, `height`,
    `width`, `num_steps`, `guidance`, `seed`; for img2img/inpaint: `image_b64`
    (base64 source), `mask` (base64), `strength`.
  - Response: either raw image bytes (`Content-Type: image/png`) **or** JSON
    `{"success":true,"result":{"image":"<base64>"}}` (Flux). On failure:
    `{"success":false,"errors":[{"code":n,"message":"..."}]}`.
- **List models with schema:** `GET /accounts/{account_id}/ai/models/search?task=Text-to-Image`
  returns models with `name`, `task`, `description`, and an input/output `schema`.
  Used for discovery and pragmatic param validation.

## Architecture — layered facade (approach A)

The library is a small set of focused CFCs, each with one job, communicating
through narrow interfaces so each is independently testable.

| CFC | Single responsibility | Depends on |
|---|---|---|
| `CloudflareImages.cfc` (facade) | Public API; builds requests, delegates | Transport, ResponseNormalizer, ModelCatalog |
| `Transport.cfc` | The ONLY place `cfhttp` lives. The test seam. | — |
| `ResponseNormalizer.cfc` | Raw-bytes vs base64-JSON → one `GenerationResult`; detects API errors | GenerationResult |
| `GenerationResult.cfc` | Value object over the produced image | — |
| `ModelCatalog.cfc` | List + cache text-to-image models; validate params vs schema | Transport |

### Dependency injection / the test seam

`CloudflareImages.init()` accepts an optional `transport` instance, defaulting to
a real `Transport`. Tests inject a `FakeTransport` that returns canned fixtures
and records the request it was handed. **No unit test calls Cloudflare**, so the
suite is fast and consumes zero credits.

## Public API

```cfc
// Creds default from env (CLOUDFLARE_ACCOUNT_ID / CLOUDFLARE_API_TOKEN)
cf = new cloudflareimages.CloudflareImages();

// Text-to-image
result = cf.generate(
    "a red fox in snow",
    model   = "@cf/black-forest-labs/flux-1-schnell",
    options = { width: 1024, height: 1024, num_steps: 8, seed: 42 }
);
result.toFile( expandPath("./fox.png") ); // also: getBinary(), toBase64(), getMimeType(), getModel()

// Image-to-image and inpainting (image/mask = binary or file path; library base64-encodes)
cf.imageToImage( prompt, image, model=?, options=? );
cf.inpaint(      prompt, image, mask, model=?, options=? );

// Discovery
models = cf.listModels(); // text-to-image models with metadata
```

All four generation paths return the **same** `GenerationResult` regardless of
model — the SDXL-vs-Flux response difference is invisible to the caller.

### GenerationResult

Value object holding the produced image and metadata:
`getBinary()`, `getMimeType()`, `toBase64()`, `toFile(path)` (writes file,
returns path), `getModel()`.

## Configuration & secrets

- Credentials resolve in this order: explicit constructor args → environment
  variables `CLOUDFLARE_ACCOUNT_ID` / `CLOUDFLARE_API_TOKEN` (via
  `getSystemSetting()`).
- The dev container passes them from a **gitignored `.env`**; the repo ships
  `.env.example`. No tokens are ever committed.
- Missing or empty credentials → `CloudflareImages.ConfigError`.

## Error model

Typed exceptions via `cfthrow`, details in `extendedinfo`:

- `CloudflareImages.ConfigError` — missing/empty credentials.
- `CloudflareImages.ValidationError` — bad params, raised by ModelCatalog.
- `CloudflareImages.APIError` — Cloudflare returned `success:false` or non-2xx;
  carries the CF error `code` + `message` + raw payload.
- `CloudflareImages.TransportError` — network failure / timeout.

## Validation (pragmatic, v1)

`ModelCatalog.validate(model, options)` uses the model's schema to check:
required fields present (e.g. `prompt`), no unknown parameter names, and numeric
ranges where the schema specifies them. Not full JSON-Schema enforcement —
deliberately lightweight for v1.

## Testing — TDD, credit-free

Every unit test injects `FakeTransport` with canned fixtures:

- **SDXL fixture** (binary PNG, `image/png`) → result exposes binary + correct mime.
- **Flux fixture** (`{success:true,result:{image:<base64>}}`) → normalizer decodes
  to binary; result shape **identical** to SDXL. (Proves the quirk is hidden.)
- **Error fixture** (`success:false`) → `APIError` carrying the CF code/message.
- **Facade** → asserts recorded request hit `/accounts/{id}/ai/run/{model}`, set
  the Bearer header, and posted the prompt body.
- **ModelCatalog** → `validate()` accepts good params; throws `ValidationError`
  on unknown/missing; `listTextToImageModels()` parses + caches the search response.
- **GenerationResult** → `toFile` writes the bytes; `toBase64` round-trips.

An optional **live smoke test** runs only when real `CLOUDFLARE_*` env vars are
present (otherwise skipped) — the one place that may hit the real API.

## Repo layout

```
src/cloudflareimages/      the drop-in library (what users copy)
  CloudflareImages.cfc
  Transport.cfc
  ResponseNormalizer.cfc
  GenerationResult.cfc
  ModelCatalog.cfc
tests/                     TestBox specs + vendored TestBox + runner.cfm
  install-testbox.sh       vendors TestBox (keeps the library dependency-free)
.env.example               CLOUDFLARE_ACCOUNT_ID / CLOUDFLARE_API_TOKEN
```

## How it runs in the existing dev container

The Lucee 7 docker dev environment (already built and verified) runs the tests.
`./src` and `./tests` are mounted into the webroot; the suite runs by opening
`http://localhost/tests/runner.cfm` (or curl). Hot reload applies — edit a spec
and re-run instantly, no restart. TestBox is vendored via `install-testbox.sh`
so the library itself stays dependency-free and copy-pasteable.

## Out of scope (v1)

- Cloudflare Images (storage/resize/transform) — different product.
- Full JSON-Schema validation.
- ForgeBox/`box.json` packaging (may add later; "decide later" on distribution).
- Streaming / async generation.
