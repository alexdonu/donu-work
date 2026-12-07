# donu.work

The entry point for my personal projects: a static page with one card per project, and the infrastructure that
serves every `*.donu.work` host from the Pixel server.

- `site/` — the page at https://donu.work. Add a card in `site/index.html` for each new project.
- `edge/` — the shared stack in `/opt/edge`: the Caddy that routes every host, and the Cloudflare Tunnel that
  brings the traffic in.
- `server/` — one-time setup of the server (`bootstrap.sh`) and of each project's GitHub runner (`add-runner.sh`).

A push to `main` copies `edge/` and `site/` to the server and reloads Caddy (`.github/workflows/deploy.yml`).

## The server

A Pixel 8 Pro used as a server: the Debian VM of Android's Terminal app (*Developer options → Linux development
environment*), with Docker. It stays plugged in, with the Terminal app open (closing it stops the VM).

- **Access:** Tailscale (`ssh droid@pixel-server` from a device in the same tailnet). Tailscale must not manage the
  VM's DNS (`tailscale set --accept-dns=false`): it broke name resolution there.
- **Way in from the internet:** a Cloudflare Tunnel (`tunnel` service in `edge/compose.yml`). The phone has no
  public IP and no open port; Cloudflare holds the certificates and terminates HTTPS, and the tunnel hands every
  request to Caddy over plain HTTP. That is why every site address in a Caddyfile starts with `http://`.
- **Deploys:** each repo has a self-hosted GitHub Actions runner on the server (label `pixel`, user `runner`). Jobs
  with `runs-on: [self-hosted, pixel]` run on the phone itself: they build images natively (arm64), copy files into
  `/opt`, and need no SSH key, no registry and no open port (the runner only polls GitHub). Public repos require
  approval before outside contributors' workflows run, so nobody else's code reaches the runner.

## Server layout

```
/opt/edge/compose.yml        this repo's edge/compose.yml
/opt/edge/conf/Caddyfile     this repo's edge/Caddyfile
/opt/edge/www/               this repo's site/
/opt/edge/sites/<p>.caddy    one route file per project, written by that project's deploy
/opt/edge/cloudflared/       the tunnel's credentials (never committed)
/opt/edge/.env               COMPOSE_PROFILES=tunnel, which turns the tunnel on
/opt/<project>/              each project's compose.yml, .env and data/
```

All containers that Caddy talks to join the external Docker network `web`.

## Setting up a new server

```sh
scp server/*.sh droid@<server>:
ssh droid@<server> sudo bash bootstrap.sh
# for each repo (the token expires after an hour):
ssh droid@<server> sudo bash add-runner.sh alexdonu/<repo> \
  "$(gh api -X POST repos/alexdonu/<repo>/actions/runners/registration-token -q .token)"
```

Then put each project's `.env` (and data, if any) in `/opt/<project>`, and the tunnel credentials in
`/opt/edge/cloudflared/`.

## Adding a project `foo.donu.work`

1. In the project's `compose.yml`, put the app on the `web` network under an alias, and publish no ports:

   ```yaml
   services:
     app:
       networks:
         web:
           aliases: [foo]
   networks:
     web:
       external: true
   ```

2. Add `deploy/foo.caddy` to the project:

   ```caddy
   http://foo.donu.work {
   	encode zstd gzip
   	reverse_proxy foo:3000
   }
   ```

3. Its deploy job runs on the server (`runs-on: [self-hosted, pixel]`) and, after `docker compose up -d`:

   ```sh
   cp deploy/foo.caddy /opt/edge/sites/foo.caddy
   cd /opt/edge && docker compose exec -T caddy caddy reload --config /etc/caddy/Caddyfile
   ```

4. Create `/opt/foo` owned by `runner` (`sudo install -d -o runner -g runner /opt/foo`), plus its `.env`, and give
   the repo a runner (`add-runner.sh`).
5. Add its card to `site/index.html`.

No DNS change is needed: the tunnel serves `*.donu.work`.
