# donu.work

The entry point for my personal projects: a static page with one card per project, and the Caddy that serves
every `*.donu.work` host on the Kamatera server (185.220.205.125).

- `site/` — the page at https://donu.work. Add a card in `site/index.html` for each new project.
- `edge/` — the shared Caddy stack, deployed to `/opt/edge`. It owns ports 80/443 and gets the HTTPS certificates.

A push to `main` uploads both and reloads Caddy (`.github/workflows/deploy.yml`).

## DNS (Namecheap)

`A @ → 185.220.205.125` and `A * → 185.220.205.125`. Thanks to the wildcard, a new subdomain needs no DNS change.

## Server layout

```
/opt/edge/compose.yml        this repo's edge/compose.yml
/opt/edge/conf/Caddyfile     this repo's edge/Caddyfile
/opt/edge/www/               this repo's site/
/opt/edge/sites/<p>.caddy    one route file per project, written by that project's deploy
/opt/<project>/              each project's compose.yml, .env and data/
```

All containers that Caddy talks to join the external Docker network `web`.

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
   foo.donu.work {
   	encode zstd gzip
   	reverse_proxy foo:3000
   }
   ```

3. In its deploy workflow, after `docker compose up -d`:

   ```sh
   scp deploy/foo.caddy prod:/opt/edge/sites/foo.caddy
   ssh prod 'cd /opt/edge && docker compose exec -T caddy caddy reload --config /etc/caddy/Caddyfile'
   ```

4. Create `/opt/foo` owned by `deploy` (as root: `install -d -o deploy -g deploy /opt/foo`), plus its `.env`.
5. Give the repo the `Production` environment secrets `DEPLOY_HOST`, `DEPLOY_SSH_KEY`, `DEPLOY_KNOWN_HOSTS`.
6. Add its card to `site/index.html`.
