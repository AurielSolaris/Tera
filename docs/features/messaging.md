# Messaging

The Messages tab (fifth in the bottom nav, with an unread badge) holds
conversations with partners. Two modes per conversation.

## Conversations

Each conversation belongs to one partner and carries: an auto-generated
(editable) title from its first message, mode, tags, pin state, and
`lastReadAt` for unread counts. The list shows pinned first, then most
recent, with a mode pill (✍️ Manual / 🤖 AI (model)), the last two messages,
and a timestamp + count. The global tab lists every partner; the hub's
detail sheet links to a per-partner list.

## Manual mode — the structured roleplay journal

The user writes **both sides**:

- A You / {Partner} toggle above the input decides who speaks; each send is
  stored under that sender.
- **System messages** (⋯ → Add System Message) hold scene breaks, OOC notes,
  and narration — centered, italic, muted.
- Long-press any message to copy or delete it.

### Saved replies

Per partner, managed in conversation settings. Each has reply text and an
**optional trigger**:

- **With a trigger** — when a sent user message contains the trigger
  (case-insensitive), the partner answers by themself after a beat. When
  several triggers match, the longest (most specific) wins. Toggle each
  reply on/off without deleting it.
- **Without a trigger** — a quick reply: insert it as the partner from the
  ⚡ button when you tire of typing both sides.

## BYOK AI mode

Bring Your Own Key. Tera is majorly offline — this is a quality-of-life
feature, the app's only network surface, and everything degrades gracefully
to Manual without it.

Providers (always listed A→Z):

| Provider | Default endpoint | Notes |
|---|---|---|
| Anthropic (Claude) | `api.anthropic.com/v1/messages` | Sampling params auto-omitted on models that reject them |
| DeepSeek | `api.deepseek.com/v1/chat/completions` | OpenAI schema |
| Gemini | `generativelanguage.googleapis.com` | `system_instruction` + contents |
| GLM (Z.ai / Zhipu) | `api.z.ai/api/paas/v4/chat/completions` | Region chip for `open.bigmodel.cn` |
| Kimi (Moonshot) | `api.moonshot.ai/v1/chat/completions` | Region chip for `api.moonshot.cn` |
| Llama.cpp Server | user's URL + `/v1/chat/completions` | Key optional, model optional |
| OpenAI | `api.openai.com/v1/chat/completions` | `max_completion_tokens` |
| OpenRouter | `openrouter.ai/api/v1/chat/completions` | Any org-prefixed model slug (`anthropic/claude-sonnet-4.6`); sends `HTTP-Referer` + `X-Title` |

- **Keys** are stored per provider in the local database only, sent only to
  that provider, and deletable at any time (conversations then behave as
  Manual until reconfigured).
- **Every provider takes an optional endpoint override**, not just llama.cpp.
  `resolveEndpoint()` accepts a bare host, a base ending at `/v1`, or the full
  URL, and assumes `http` for loopback and `https` for everything else. This
  is what makes the regional deployments and any mirror reachable — GLM and
  Kimi run separate mainland-China hosts with separate keys, and pointing a
  key at the wrong one is the usual reason a working key 404s. Both are
  offered as one-tap chips.
- **A proxy applies to all of them.** Every request goes through the single
  client built from the saved proxy settings, so nothing here needs
  per-provider network configuration. See [proxy.md](proxy.md).
- **System prompt** resolution: conversation override → partner's AI
  Personality → auto-generated from the partner's profile (identity,
  description excerpt, relationship type + label, anniversary).
- **History mapping**: user → `user`, partner → `assistant`, system messages
  become bracketed scene notes; consecutive same-role turns merge; the
  transcript is nudged to start/end on a user turn ("(continue)" backs the
  🎲 AI Reply button with an empty input).
- **Per-conversation knobs**: temperature slider, max response tokens,
  running token total; each AI message stores its own token count.
- **Errors, in Tera's voice**: network → "The stars are not aligned…",
  bad key → "The gate is locked…", rate limit → "The heavens are busy…",
  proxy 407 → "The proxy refused you…", TLS handshake → points at the
  untrusted-certificate switch —
  with a Retry button under the thread. The provider's own error text is shown
  underneath, so a 400 says *why* (bad model id, unsupported temperature…).
- **Requests present as a browser** (a Firefox `User-Agent`): the default
  `Dart/<version>` agent is rejected with a 400/403 by OpenRouter and other
  WAF-fronted gateways.
- **Test Connection** in settings does a tiny round-trip before you commit.
