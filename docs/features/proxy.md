# Proxy

Settings → **Network → Proxy** (`/settings/proxy`) routes outbound requests
through an HTTP proxy.

Tera is offline-first. The BYOK AI layer is the only thing in the app that
opens a socket, so this one page governs the whole of Tera's network
behaviour. Leaving it alone keeps the direct connections every earlier release
used.

## Why it exists

Several of the providers people actually use are unreachable from some
networks without one — the mainland-China endpoints in particular, and Gemini
from others. A proxy is also the only way Tera works from behind a corporate
network.

## Model

`lib/src/models/proxy_settings.dart`

| Field | Default | Notes |
|---|---|---|
| `isEnabled` | false | Off keeps the rest of the configuration remembered |
| `host` / `port` | — / 8080 | Address only, no scheme |
| `username` / `password` | null | Basic auth, only if the proxy asks |
| `bypassLocal` | true | Skip the proxy for loopback and private ranges |
| `allowBadCertificates` | false | For MITM proxies. A real downgrade — labelled as one |

`isUsable` gates everything: a proxy switched on with no host routes direct
rather than failing. There is no configuration that can leave the app unable
to make a request.

## How it applies

```
proxySettingsProvider
   └─ aiServiceProvider   rebuilds, old client closed via ref.onDispose
        └─ buildHttpClient(settings)
             ├─ not usable → http.Client()          (as before 0.3.0)
             └─ usable     → IOClient(HttpClient
                              ..findProxy = proxyRouteFor(settings, uri))
```

`proxyRouteFor` returns `PROXY host:port` or `DIRECT`. It is a plain function
precisely so the routing rule is testable rather than buried in a closure.

Saving takes effect on the next request — no restart.

### bypassLocal

On by default because a corporate proxy will refuse to route to `127.0.0.1`,
which would break a local llama.cpp server the moment a proxy is turned on.
It covers `localhost`, `*.local`, `127/8`, `10/8`, `172.16–31/12`,
`192.168/16`, `169.254/16`, and IPv6 `::1`.

## Test Proxy

Opens and immediately closes a socket to the proxy address, and nothing else.
No third-party "is the internet up" endpoint — that would sit badly in an app
that otherwise never phones home. It proves the proxy is listening; whether it
will *authorise* a request is what **Test Connection** in a conversation's
settings answers.

## Errors

| Condition | Surfaced as |
|---|---|
| HTTP 407 | "The proxy refused you. Check its username and password in Settings." |
| `HandshakeException` | Points at the untrusted-certificate switch |
| `SocketException` / timeout / `HttpException` | The usual network message, with the real detail |

## Storage

One row, id 1, in `proxy_settings`. It rides along in `.trbz` backups like
everything else. A backup written before 0.3.0 has no such table, which reads
back as "no proxy" — the behaviour that backup was made under.

## Tests

`test/proxy_test.dart` (24), including that every provider endpoint — GLM and
Kimi on both their global and mainland hosts, DeepSeek, Gemini — routes
through the proxy, while a local llama.cpp server does not.
