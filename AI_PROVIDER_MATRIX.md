# DeadlineSnap — AI Provider Matrix

| Provider ID | Adapter Implemented | Model ID | Zero-Cost Eligible | Default State | Requirements / Restrictions |
|---|---|---|---|---|---|
| `local_deterministic` | Yes (`LocalDeterministicAiEngine`) | `deterministic-rules-v1` | Yes (Always free) | **Enabled** | Built-in extractive & template engine; works 100% offline. |
| `ollama_local` | Yes (`OllamaLocalAdapter`) | `qwen2.5:1.5b-instruct` (Apache-2.0) | Yes (Local hardware) | **Optional (Desktop/Dev)** | Requires local Ollama daemon on `127.0.0.1:11434`; not a public cloud API. |
| `gemini` | Yes (`GatewayCloudAiProvider`) | `gemini-2.5-flash` | Conditionally (Free tier subject to quota/age/region) | **Disabled** | Requires adult-admin verification of Google AI terms, age rules, gateway secret (`GEMINI_API_KEY`). |
| `groq` | Yes (`GatewayCloudAiProvider`) | `llama-3.1-8b-instant` | Conditionally (Free dev tier subject to rate limits) | **Disabled** | Requires adult-admin verification of Groq terms & gateway secret (`GROQ_API_KEY`). |
| `openrouter` | Yes (`GatewayCloudAiProvider`) | `meta-llama/llama-3.2-3b-instruct:free` | Conditionally (`:free` routes only) | **Disabled** | Requires adult-admin verification & explicit free-model enforcement at gateway. |
| `huggingface` | Yes (`GatewayCloudAiProvider`) | `Qwen/Qwen2.5-1.5B-Instruct` | Conditionally (Serverless free tier limits) | **Disabled** | Requires adult-admin verification & gateway token. |
| `mistral` | Yes (`GatewayCloudAiProvider`) | `mistral-small-latest` | Conditionally (Free tier eligibility) | **Disabled** | Requires adult-admin verification & gateway key. |
| `openai` | Yes (`GatewayCloudAiProvider`) | `gpt-4o-mini` | **No (Paid API)** | **Blocked** | Fail-closed blocked whenever `ZERO_COST_MODE=true`. |
| `anthropic` | Yes (`GatewayCloudAiProvider`) | `claude-3-5-haiku-latest` | **No (Paid API)** | **Blocked** | Fail-closed blocked whenever `ZERO_COST_MODE=true`. |

## Optional Downloadable Local Models (`LocalModelManager`)
| Model | License | Approx Size | Min RAM | Default State |
|---|---|---|---|---|
| `qwen2.5-0.5b-instruct-q4` | Apache-2.0 | ~420 MB | 2048 MB | Not downloaded; requires explicit user consent & runtime check. |
| `qwen2.5-1.5b-instruct-q4` | Apache-2.0 | ~1080 MB | 4096 MB | Not downloaded; requires explicit user consent & >=4GB RAM. |

> **Important:** Consumer subscriptions (ChatGPT Plus, Google AI Pro) are NOT API credits and are never automated or used via session cookies. Free cloud tiers are never guaranteed unlimited.
