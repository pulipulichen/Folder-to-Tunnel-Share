# Changelog

## 0.0.1 - 2026-05-11

### Added

- Add `share-folder.sh` to serve a specified local folder as a static website.
- Start a Cloudflare Tunnel for the local static server and save the public URL to `cloudflared-tunnel-url.txt`.
- Automatically download a local `cloudflared` binary when the command is not available on the system.
- Create a short URL after the Cloudflare Tunnel URL is available and save it to `cloudflared-tunnel-short-url.txt`.
- Clear generated tunnel URL files when the sharing process exits.
- Ignore generated tunnel URL files and the downloaded `cloudflared` binary from git.
