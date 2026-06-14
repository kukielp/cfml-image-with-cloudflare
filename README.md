# cloudflareimages

Generate images from CFML by calling Cloudflare's Workers AI — text-to-image,
image-to-image, inpainting, and model discovery — without writing a line of
`cfhttp` yourself.

It's a plain folder of CFCs. No package manager, no framework. Drop it in,
point it at your Cloudflare account, ask for a picture.

```cfc
cf = new cloudflareimages.CloudflareImages();          // creds from env
img = cf.generate( prompt = "a red fox in a snowy pine forest, cinematic" );
img.toFile( expandPath( "./fox.jpg" ) );
```

That one call produced this:

<img src="docs/media/fox-example.jpg" alt="A red fox sitting in a snowy pine forest" width="360">

*Flux 1 Schnell, generated at 1024×1024, one request (preview downscaled).*

## Why it exists

Cloudflare's image models don't agree on a response format. Most of them (the
Stable Diffusion family) hand you raw image bytes. Flux hands you JSON with the
image base64-encoded inside it. Call the API directly and you end up writing two
code paths and a pile of content-type sniffing.

This library hides that. Whatever model you pick, you get back the same
`GenerationResult` — `getBinary()`, `toBase64()`, `toFile()`. The awkward part
lives in exactly one place so you never have to think about it.

## How a request flows

```mermaid
flowchart LR
    A[Your code] -->|prompt + model| B(CloudflareImages<br/>facade)
    B -->|optional| C{ModelCatalog<br/>validate params}
    B -->|POST JSON| D[Transport<br/>the only cfhttp]
    D -->|Bearer token| E((Cloudflare<br/>Workers AI))
    E -->|raw bytes<br/>or base64 JSON| F[ResponseNormalizer]
    F -->|one shape| G[GenerationResult]
    G -->|getBinary / toFile / toBase64| A
```

Each box is one CFC with one job. `Transport` is the only thing that touches the
network, which is what makes the whole thing testable — swap it for a fake and
the rest of the library runs offline.

## Setup

You need a Cloudflare account (the free plan is fine — 10,000 Neurons a day at no
charge, which is a couple thousand small images) and a **Workers AI** API token.

1. Grab a token: **dash.cloudflare.com → profile → API Tokens → Create Token →
   "Workers AI" template**.
2. Find your **Account ID** in the dashboard sidebar.
3. Put both in `.env`:

   ```
   CLOUDFLARE_ACCOUNT_ID=your_account_id
   CLOUDFLARE_API_TOKEN=your_token
   ```

The library reads those from the environment, or you can pass them straight to
the constructor if you'd rather not use env vars:

```cfc
cf = new cloudflareimages.CloudflareImages(
    accountId = "…",
    apiToken  = "…"
);
```

New to Workers AI? Start with the
[Workers AI docs](https://developers.cloudflare.com/workers-ai/) and the
[REST API guide](https://developers.cloudflare.com/workers-ai/get-started/rest-api/).

## Neurons & cost

Cloudflare bills Workers AI in **Neurons** — its unit of compute. You don't pay
per image; you pay for the work the model does, which varies by model,
resolution, and step count.

- **Free every day:** 10,000 Neurons, on both the Free and Paid plans, no card
  required. The bucket **resets at 00:00 UTC** — it's a daily allowance, not a
  balance that drains forever.
- **Past 10k/day:** $0.011 per 1,000 Neurons (Workers Paid plan).
- **Rough rate:** Flux 1 Schnell is about **4.8 Neurons per 512×512 tile**, so a
  larger image is a few tiles. In practice we've seen full 1024×1024 Flux images
  land in the tens-of-Neurons range each — i.e. a few hundred free per day, easily.

Exact per-model rates are on the
[Workers AI pricing page](https://developers.cloudflare.com/workers-ai/platform/pricing/),
and each model's page (e.g.
[flux-1-schnell](https://developers.cloudflare.com/workers-ai/models/flux-1-schnell/))
lists its inputs and cost.

**Checking your usage:** Neuron consumption comes from the
[GraphQL Analytics API](https://developers.cloudflare.com/analytics/graphql-api/)
(`aiInferenceAdaptiveGroups` dataset, `sum { totalNeurons }`). Note this needs a
token with **Account Analytics → Read** — the Workers AI run token alone can't
read it. To see today's usage and what's left:

```graphql
query {
  viewer {
    accounts(filter: { accountTag: "YOUR_ACCOUNT_ID" }) {
      aiInferenceAdaptiveGroups(
        limit: 1
        filter: { datetimeHour_geq: "2026-06-14T00:00:00Z" }
      ) {
        sum { totalNeurons }
      }
    }
  }
}
```

`remaining today = 10,000 − totalNeurons`.

## What you can do

```cfc
// Text to image — pick any text-to-image model
img = cf.generate(
    prompt  = "an astronaut riding a horse on mars",
    model   = "@cf/black-forest-labs/flux-1-schnell",
    options = { num_steps = 8 }
);

// Image to image — pass a binary or a file path
img = cf.imageToImage( prompt = "make it winter", image = expandPath("./summer.png") );

// Inpainting — supply the image and a mask
img = cf.inpaint( prompt = "a hat", image = photo, mask = maskBytes );

// What models can I use?
models = cf.listModels();   // text-to-image models, with their input schemas
```

Every generate call hands back a `GenerationResult`:

```cfc
img.toFile( expandPath("./out.jpg") );   // write it to disk
img.toBase64();                          // base64 string (e.g. for a data URI)
img.getBinary();                         // the raw bytes
```

## When things go wrong

The library throws typed exceptions so you can tell *what* failed:

| Type | Means |
| --- | --- |
| `CloudflareImages.ConfigError` | No account id / token |
| `CloudflareImages.ValidationError` | A parameter the model doesn't accept |
| `CloudflareImages.APIError` | Cloudflare said no (includes its code + message) |
| `CloudflareImages.TransportError` | The request never made it (network/timeout) |

Content blocks come back as an `APIError` carrying Cloudflare's own message, so a
flagged prompt is easy to catch:

```cfc
try {
    img = cf.generate( prompt = userPrompt );
} catch ( "CloudflareImages.APIError" e ) {
    if ( findNoCase( "NSFW", e.message ) ) {
        // show the user a friendly "try a different prompt"
    }
}
```

## Running it locally

This repo ships a throwaway dev environment: Lucee 7 + nginx in Docker, with the
webroot mounted so edits hot-reload.

```bash
docker compose up -d --build
./scripts/install-testbox.sh     # one time — vendors TestBox
```

- App: <http://localhost/>
- Live demo (prompt box → image): <http://localhost/generate.cfm>
- Test suite: <http://localhost/tests/runner.cfm>
- Lucee admin: <http://localhost:8889> (password `admin`)

## Tests

22 specs, and they don't cost you a Neuron. Every unit test injects a fake
transport, so the suite runs fully offline — no API calls, no credits burned.
There's one live smoke test that only wakes up if real credentials are present in
`.env`, otherwise it skips itself.

```bash
curl -s "http://localhost/tests/runner.cfm?reporter=simple"
```

## Layout

```
www/cloudflareimages/     the library — copy this folder into your app
  CloudflareImages.cfc    facade / public API
  Transport.cfc           the only cfhttp call
  ResponseNormalizer.cfc  raw bytes vs base64 JSON → one result
  ModelCatalog.cfc        list + validate models
  GenerationResult.cfc    the thing you get back
www/tests/                specs, fake transport, fixtures
www/generate.cfm          the live demo page
```

## Cloudflare docs

- [Workers AI overview](https://developers.cloudflare.com/workers-ai/)
- [REST API guide](https://developers.cloudflare.com/workers-ai/get-started/rest-api/)
- [Pricing & Neurons](https://developers.cloudflare.com/workers-ai/platform/pricing/)
- [Model catalog](https://developers.cloudflare.com/workers-ai/models/)
- [GraphQL Analytics API](https://developers.cloudflare.com/analytics/graphql-api/) (usage/Neurons)

---

Made by Paul and his good friend Claude. 🦊
