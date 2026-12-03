#!/usr/bin/env bash
set -euo pipefail

IMAGE="${1:-}"
PROMPT="${2:-Identify the objects visible in this image and describe their locations.}"
ENDPOINT="${ENDPOINT:-https://localhost:5000}"

if [[ -z "$IMAGE" || ! -f "$IMAGE" ]]; then
  echo "Usage: $0 <image-file> [prompt]" >&2
  exit 1
fi

: "${API_KEY:?Set API_KEY before running this script}"

for command in curl jq file base64; do
  command -v "$command" >/dev/null || {
    echo "Required command not found: $command" >&2
    exit 1
  }
done

WORKDIR=$(mktemp -d)
trap 'rm -rf -- "$WORKDIR"' EXIT

MIME=$(file --mime-type -b "$IMAGE")
base64 -w0 "$IMAGE" > "$WORKDIR/image.b64"

MODEL="${MODEL:-}"
if [[ -z "$MODEL" ]]; then
  MODEL=$(curl -ksS "$ENDPOINT/v1/models" \
    -H "api-key: $API_KEY" |
    jq -r '.data[0].id')
fi

jq -n \
  --arg model "$MODEL" \
  --arg mime "$MIME" \
  --arg prompt "$PROMPT" \
  --rawfile image "$WORKDIR/image.b64" \
  '{
    model: $model,
    messages: [{
      role: "user",
      content: [
        {
          type: "text",
          text: $prompt
        },
        {
          type: "image_url",
          image_url: {
            url: ("data:" + $mime + ";base64," + $image)
          }
        }
      ]
    }],
    temperature: 0,
    max_tokens: 500
  }' > "$WORKDIR/request.json"

STATUS=$(curl -ksS \
  -o "$WORKDIR/response.json" \
  -w '%{http_code}' \
  "$ENDPOINT/v1/chat/completions" \
  -H "Authorization: Bearer $API_KEY" \
  -H "Content-Type: application/json" \
  --data-binary @"$WORKDIR/request.json")

if [[ "$STATUS" -lt 200 || "$STATUS" -ge 300 ]]; then
  echo "Inference request failed with HTTP $STATUS:" >&2
  jq . "$WORKDIR/response.json"
  exit 1
fi

jq -r '.choices[0].message.content' "$WORKDIR/response.json"