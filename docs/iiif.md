# Image requests with IIIF Auth 2.0

The planned flow. The probe, login and token steps aren't built yet, so `info.json` needs the same access as the tiles.

```mermaid
sequenceDiagram
  actor U as User
  participant V as Viewer (browser)
  participant N as nginx
  participant R as Rails
  participant I as Image server

  U->>V: Opens show page
  V->>R: Get manifest.json
  R-->>V: Manifest
  V->>N: Get info.json (no login needed)
  N->>R: Forward
  R-->>V: info.json + probe service if restricted

  opt Restricted image, user not signed in
    V->>R: Probe without token
    R-->>V: HTTP 200, body says status 401
    V-->>U: Shows login button
    U->>V: Clicks login
    V->>R: Open login in new tab
    U->>R: Signs in through SSO
    R-->>V: Sets cookie, tab closes
    V->>R: Get token (hidden iframe, sends cookie)
    R-->>V: Token
    V->>R: Probe again with token
    R-->>V: HTTP 200, body says status 200
  end

  loop Each tile
    V->>N: Get tile (sends cookie, not token)
    N->>R: Is this cookie allowed?
    R-->>N: Yes (cached 20s)
    N->>I: Get tile
    I-->>V: Tile
  end
```
