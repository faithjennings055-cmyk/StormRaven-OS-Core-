---
name: image-generation
description: Generate or edit images from inside the sandbox through the platform egress proxy. Read this when asked to create, edit, or remix an image, or before calling any /v1/images endpoint or a Gemini image model (nano banana).
---

# Image generation

The sandbox egress proxy platform-keys image generation the same way it does
chat: POST to the provider endpoint with the `sentinel` placeholder and the
proxy stamps the real credential on the way out. Never put a real key in a
request; never bypass the proxy.

## If image generation fails

If an image request fails or returns no usable image, try one other recipe
below once through the existing proxy. A failure on one route does not mean
every image route is unavailable. Do not retry the same quota or policy
rejection, bypass an explicit workspace restriction, or switch providers to
evade a safety refusal. Check that the response actually contains a usable
image before treating the step as done.

If the fallback also fails or is unavailable, stop trying to generate the
image for this turn and continue the conversation. Preserve completed work
and finish any parts of the task that do not need the image; do not publish a
broken image reference or silently omit an image the user required.

Give a brief, task-specific update, for example: "The article draft is ready,
but I couldn't generate its image right now. I've saved the draft so we can
add the image later." Only describe work you actually completed. Do not ask
the customer to fund github-hosted's provider account or claim ZDR rules out all
image generation.

## Generate an image

```bash
curl -s -o /tmp/image.json \
  -X POST https://api.openai.com/v1/images/generations \
  -H 'Content-Type: application/json' \
  -H 'Authorization: Bearer sentinel' \
  -d '{
    "model": "gpt-image-2",
    "prompt": "a watercolor sketch of a lighthouse",
    "n": 1,
    "size": "1024x1024",
    "quality": "medium"
  }'
```

The response JSON carries each image under `data[i].b64_json` (base64 PNG/WebP,
no URL). Decode to a file:

```bash
jq -r '.data[0].b64_json' /tmp/image.json | base64 -d > /tmp/image.png
```

Use `gpt-image-2` for OpenAI generation and edits. It is the priced default in
github-hosted's image catalog; do not select a newer model solely because it is the
provider's latest release.

## Nano banana (Google Gemini image models)

For Gemini, default to `gemini-3.1-flash-image` (Nano Banana 2), or use
`gemini-3-pro-image` (Nano Banana Pro) for higher-fidelity design work. These
use Gemini's NATIVE `:generateContent` surface with image output enabled as
shown below. Address the Gemini host with `x-goog-api-key: sentinel` and the
proxy stamps the platform Google key. (Note: gemini-2.5-flash-image, the
original nano banana, was deprecated and shut down by Google on 2026-10-02.)

```bash
curl -s -o /tmp/nb.json --max-time 180 \
  -X POST 'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.1-flash-image:generateContent' \
  -H 'Content-Type: application/json' \
  -H 'x-goog-api-key: sentinel' \
  -d '{
    "contents": [{
      "parts": [{"text": "a watercolor sketch of a lighthouse"}]
    }],
    "generationConfig": {"responseModalities": ["TEXT", "IMAGE"]}
  }'
```

The response carries the image inline as base64 — decode it to a file:

```bash
jq -r '.candidates[0].content.parts[] | select(.inlineData) | .inlineData.data' /tmp/nb.json \
  | base64 -d > /tmp/image.png
```

- Editing/remixing: add an `inlineData` part to the request `contents`
  (`{"inlineData": {"mimeType": "image/png", "data": "<base64>"}}`) alongside
  the text.
- Model ids: `gemini-3.1-flash-image` (fast), `gemini-3-pro-image` (pro). Do
  NOT use `gemini-2.5-flash-image` — shut down. The OpenAI-compatible
  alternative (`/v1beta/openai/chat/completions` with
  `modalities: ["text","image"]`, `Authorization: Bearer sentinel`) also
  works platform-keyed, but the native surface above is the documented one.
- Never call the native surface with a literal `x-goog-api-key` value of
  `sentinel` UNSET — always send the header (the proxy replaces the sentinel
  with the platform key).
- Image output is expensive per token (image output tokens bill far above
  text — $60/MTok for Nano Banana 2, $120/MTok for Pro), so a single image is
  the default; don't fan out variants unless asked.

## Edit or remix an image

- POST to `/v1/images/edits` with `model=gpt-image-2`, the input `image`,
  `prompt`, and `Authorization: Bearer sentinel`. Use `curl -F` for the
  multipart fields and let curl set the Content-Type, for example
  `-F image=@/tmp/input.png`.
- Omit `input_fidelity` for `gpt-image-2`; image inputs are always processed
  at high fidelity. Copying that parameter from an older recipe causes a 400.

## Notes

- `quality` for `gpt-image-2` is `low | medium | high` (default `auto`), and
  costs scale with it — prefer `low` for drafts, `high` only for the final
  render.
- For `gpt-image-2`, use `size: "auto"` or a supported resolution such as
  `1024x1024`, `1536x1024`, or `1024x1536`.
- Generation takes 10-60s; set a generous curl timeout (`--max-time 120`).
- Generation IS billed to the workspace like any model call. Multiple images
  (`n`) multiply the cost.
- If the call ever returns a 401 with "Missing bearer authentication", the
  proxy didn't stamp the credential — retry once, then report it; do not try
  to substitute your own key.
