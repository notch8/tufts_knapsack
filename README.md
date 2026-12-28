# Tufts Hyku

Tufts University's digital repository: one [Hyku](https://github.com/samvera/hyku) tenant that replaces
MIRA, the Tufts Digital Library and Trove. It runs without Fedora (Hyrax stores everything in Postgres
through Valkyrie) and with flexible metadata.

This repository is a [Hyku Knapsack](https://github.com/samvera-labs/hyku_knapsack): Tufts' code,
configuration and overrides, with Hyku itself pinned as the `hyrax-webapp` submodule. For how knapsacks
work in general, see the Hyku Knapsack README and wiki.

- **Board:** [Tufts project board](https://github.com/orgs/notch8/projects/109)
- **Slack:** `#n8-tufts`, shared with Tufts, for questions and decisions; `#dev-tufts` for Notch8's development team
- **Built by:** [Notch8](https://notch8.com)

## Getting the code

```bash
git clone https://github.com/notch8/tufts_knapsack.git
cd tufts_knapsack
git submodule update --init
git branch required_for_knapsack_instances origin/required_for_knapsack_instances
```

- A fresh clone has an empty `hyrax-webapp` until the submodule is initialized.
- Hyku's Gemfile loads the Knapsack from a **local** `required_for_knapsack_instances` branch, so
  `bundle install` fails without it.
- Run every command from the Knapsack root, not from inside `hyrax-webapp`.

## Running it locally

The stack runs in Docker, managed with [Stack Car](https://github.com/notch8/stack_car) (`sc`).

> **Important:** All commands below should be run from the **root of your Knapsack project**, **not** from within the `hyrax-webapp` submodule.

### 1. Install Stack Car (if you haven't already)

```bash
gem install stack_car
```

### 2. Set up the development proxy

You only need to run this once per installed version of Stack Car:

```bash
sc proxy cert
sc proxy up
```

### 3. Prepare and start the stack

```bash
sc build    # Build your local image
sc up       # Start the container stack
```

`.env.development` holds your machine-specific settings and is gitignored, so it never leaves your
checkout. Any `sc` command writes it from a template if it is missing. It is also where compose
overrides belong: name every file you want in `COMPOSE_FILE` and `sc up` picks them up, with no `-f`
flags to remember.

```bash
# .env.development
COMPOSE_FILE=docker-compose.yml:docker-compose.override.yml
```

Setting `COMPOSE_FILE` replaces the default list, so `docker-compose.yml` and the implicit
`docker-compose.override.yml` have to be named explicitly if you want them.

### 4. Open the app in your browser

The app is at `https://admin-tufts-knapsack.localhost.direct/`, and a tenant at
`https://{tenant}-tufts-knapsack.localhost.direct/`. The `tufts-knapsack` half is `APP_NAME`, which
stack_car derives from the directory name.

Always use that hostname, never `localhost:3000` or the container IP. Indexed thumbnail URLs are
absolute and built from the tenant cname, so only the Traefik hostname resolves them.

The `web` container runs the Rails server itself, so the app is up as soon as `sc up` finishes. Starting
a second server inside it fails with `Address already in use - bind(2) for "0.0.0.0" port 3000`. To
start the server by hand, use a compose override (below).

### 5. Open a shell in the container (if needed)

```bash
sc sh
```

Inside the container the Knapsack root is `/app/samvera` and Hyku is `/app/samvera/hyrax-webapp`.
`docker-compose.yml` bind-mounts `.:/app/samvera` and sets `BUNDLE_LOCAL__HYKU_KNAPSACK=/app/samvera`
so the local Knapsack is used instead of the released gem.

## Compose overrides

`docker-compose.override.yml` is **local and personal**, gitignored, not committed, and no two
developers' copies need to match. Name it in `COMPOSE_FILE` to use it. What people put there:

```yaml
services:
  web: &override
    command: sleep infinity
    volumes:
      - <your local gem checkouts>:/app/samvera/hyrax-webapp/gems
  worker: *override
```

- **`command: sleep infinity`** brings the container up idle so the Rails server is started by hand.
  Worth it because `docker restart` then does not kill your server and you control reloads; the cost
  is that nothing serves until you start it. Omit it and the image's own `bin/web` runs.
- **A gems volume** mounts wherever you keep local gem checkouts, so the bundle can point at gem source
  you are editing (via `bundler.d/`, never the `Gemfile`). Only the container side
  (`/app/samvera/hyrax-webapp/gems`) is fixed.

With both containers parked, start the server and the worker with:

```bash
docker compose exec -d web bash -c "cd /app/samvera/hyrax-webapp && rm -f tmp/pids/server.pid && bundle exec rails server -b 0.0.0.0 -p 3000 >> log/dev-server.log 2>&1"
docker compose exec -d worker bash -c "cd /app/samvera/hyrax-webapp && bin/worker >> log/dev-worker.log 2>&1"
```

## Running without Fedora

Tufts is a Never Fedora app: Hyrax stores everything in Postgres through Valkyrie, and no `fcrepo`
container starts. `docker-compose.yml` sets this for every app service (web, worker, check_volumes and
initialize_app):

| Setting | Value | Effect |
|---|---|---|
| `HYRAX_SKIP_WINGS` | `true` | Turns Wings off. This is the setting Hyrax reads. |
| `DISABLE_WINGS` | `true` | Read only by Hyku's spec helper; set to match. |
| `HYRAX_SKIP_FREYJA` | `false` | Hyrax still loads the Freyja library; with Wings off, Hyku uses the plain Postgres adapter, not Freyja. |
| `HYRAX_SKIP_FRIGG` | `true` | Hyrax does not load Frigg, its Fedora-backed file storage. |
| `VALKYRIE_TRANSITION` | `false` | Turns off Freyja's migrate-on-save. It has no other effect with Wings off. |

These match Hyku's own `hyrax-webapp/docker-compose.override-nofcrepo4.yml`.

The settings live in the base file, not an override, because CI runs a bare `docker compose` that reads
only `docker-compose.yml`. Local development, CI and the specs therefore run the same configuration.

"Wings off" means no Fedora and no ActiveFedora storage. It does not remove the `Wings` constant: Hyrax
still defines it, and code that branches on `Object.const_defined?("Wings")` takes the Fedora path for
resources that never came from Fedora. Fix such a branch with an override; do not try to undefine the
constant.

## Flexible metadata

Tufts runs flexible metadata: `docker-compose.yml` sets `HYRAX_FLEXIBLE=true` in the same list, which
overrides the `false` in `.env`. The app and the specs both run with it on, and work types take their
fields from the tenant's metadata profile rather than from schema YAML.

## Single sign-on

Tufts signs in through Microsoft Entra ID over OpenID Connect on the deployed environments only. It is
not set up locally: sign in with a local account.

## Tests and lint

The specs run in the `web` container, so they get the same settings as the app: no Fedora and flexible
metadata on.

The test database is separate from development and nothing creates it for you. Once, from `sc sh`:

```bash
cd /app/samvera/hyrax-webapp
RAILS_ENV=test bundle exec rails db:create db:migrate
```

Without it every spec dies in `rails_helper.rb` at `maintain_test_schema!` with
`database "hyku_test" does not exist`. Note that `db:migrate` rewrites `hyrax-webapp/db/schema.rb`,
which shows up as a dirty submodule.

The Knapsack root has its own bundle, and its `Gemfile.lock` is gitignored. Start it from Hyku's lock,
as CI does, so the gem versions are the ones Hyku runs with:

```bash
cd /app/samvera
cp hyrax-webapp/Gemfile.lock Gemfile.lock   # only when /app/samvera/Gemfile.lock is missing
bundle install
```

A recreated `web` container loses gems installed this way; run `bundle install` again if specs fail
with `Could not find <gem> in locally installed gems`.

Then, from the Knapsack root (`/app/samvera`), not the submodule:

```bash
bundle exec rspec                                   # all Knapsack specs
bundle exec rspec spec/initializers/hyrax_spec.rb:6 # a single example
bundle exec rubocop --parallel
```

`.rubocop.yml` inherits `bixby` and excludes `hyrax-webapp/**/*`; the submodule polices itself.

## Troubleshooting

**`initialize_app` exits 11 on `sc up`.** Everything else comes up healthy and the stack stops with
`service "initialize_app" didn't complete successfully: exit 11`. 11 is bundler's exit code, and it
generally means the bundle inside the container is behind the Gemfile. Restarting the app containers
is usually enough:

```bash
docker compose restart web worker
```

If it comes back, install the bundle by hand. This is also what fixes
`The git source https://github.com/notch8/willow_sword.git is not yet checked out`:

```bash
sc sh
cd /app/samvera && bundle install
```

**The work page shows no viewer, and `/uv/uv.html` is a 404.** Yarn's `postinstall` copies the
Universal Viewer into `hyrax-webapp/public/uv` (and Clover and Ramp into `public/clover` and
`public/ramp`). The image does this at build time, but `docker-compose.yml` bind-mounts your checkout
over `/app/samvera`, which hides the image's copy. `node_modules` is a named volume and already has
the packages, so running yarn once in the container restores the copies:

```bash
docker compose exec web bash -lc "cd /app/samvera/hyrax-webapp && yarn install"
```

The three directories are gitignored by Hyku, so the submodule stays clean.

**A tenant 404s and the config looks right.** Traefik routes on the labels baked into the running
container, which can disagree with the current `.env` if the containers predate it. Check what is
actually routed:

```bash
docker inspect $(docker compose ps -q web) --format '{{json .Config.Labels}}' | python3 -m json.tool | grep -i hostregexp
```

If the rule ends `-tufts-knapsack.localhost.direct` while `HYKU_DEFAULT_HOST` says `-hyku`, an account
named for the latter never matches. Either recreate the containers so the labels pick up `APP_NAME`,
or name the tenant to match what is routed. A styled Rails 404 means Traefik routed and no account
matched the host; a plain-text `404 page not found` is Traefik's own and means no route at all.

Plain `docker compose up` routes the wrong hostnames: with no `APP_NAME` in the shell it reads
`APP_NAME=hyku` from Hyku's `.env`, so the labels match `*-hyku.localhost.direct` and every Tufts
hostname gets Traefik's 404. Use `sc up`, or `APP_NAME=tufts-knapsack docker compose up -d`.

## Development

### Fix it upstream first

Before overriding Hyku or Hyrax here, check whether the change belongs upstream. If it does, open a
pull request against [samvera/hyku](https://github.com/samvera/hyku) (or the gem), and override here
only until it is released. Every override starts with a comment saying what it overrides and whether
it is waiting on upstream:

```ruby
# OVERRIDE Hyku v7.2.0 HykuIndexing#extract_text: index a PDF's text from its derivative.
#   Client-specific, keep.
# OVERRIDE Hyrax v5.3.0 Hyrax::UploadsController#create: reject oversized uploads.
#   Remove once samvera/hyrax#NNNN is released.
```

Any `*_decorator.rb` under `app` or `lib` loads automatically. See the Knapsack wiki's
[decorators and overrides](https://github.com/samvera-labs/hyku_knapsack/wiki/Decorators-and-Overrides)
for patterns. Views and styles overridden here take precedence over Hyku's.

### Gems

Add or override gems in `bundler.d/` (see [bundler-inject](https://github.com/kbrock/bundler-inject/)),
never in the Knapsack's `Gemfile` or gemspec, which would change Hyku's bundle.

### Adding a work type

Generate work types into the Knapsack, never into `hyrax-webapp`. From the Knapsack root:

```bash
bundle exec rails generate hyku_knapsack:work_resource WorkType
```
Replace `WorkType` with the desired name for your new work type. The generator will create the necessary model, controller, form, indexer, and view files in the appropriate directories within the knapsack, and add the type to `config/work_types.yml`, the list `config/initializers/hyrax.rb` registers with Hyrax. `bundle exec rails destroy hyku_knapsack:work_resource WorkType` removes the files and the list entry.

### Updating Hyku

`hyrax-webapp` is pinned to a Hyku commit. Tufts currently runs Hyku's Rails 8.1 branch
([samvera/hyku#3628](https://github.com/samvera/hyku/pull/3628)), which `.gitmodules` names as the
branch to follow. Once that pull request merges, set `branch = main` there. To update to the tip of
that branch:

```bash
git submodule update --remote hyrax-webapp
git add hyrax-webapp
```

Open the bump as its own pull request, and check each override in this repository against what
changed upstream before merging.

## Deploying

Until go-live, anyone on the team can deploy to production by hand, with no approval: run
**Actions > Deploy > Run workflow** and pick the environment. The locked-down release flow, with
promotion PRs and approvals on deploys, arrives at go-live
([#3](https://github.com/notch8/tufts_knapsack/issues/3)).

Code still goes through review. `main`, `staging` and `production` are protected the same way as
HykuUP and Pals: changes land through a pull request with one approval and green CI (build, test,
lint and the results report), merged with a merge commit. Anyone on the team can merge an approved
pull request.

| Branch | Environment |
| --- | --- |
| `main` | dev |
| `staging` | staging |
| `production` | production |

- A merge into any of those branches deploys automatically once Build Test Lint passes.
- On dev and staging, smoke checks from [notch8/actions](https://github.com/notch8/actions/tree/main/smoke) run against the
  demo tenant before and after the deploy. They read the basic auth login from the app's `tufts-knapsack-env` Secret
  through the deploy kubeconfig, so it lives only in 1Password.
- To ship to production between pushes, run **Actions > Deploy > Run workflow** on `main` and pick
  `production`. Any branch can go to any environment this way, which is also how to roll back.
- No environment requires approval. `main`, `staging` and `production` cannot be deleted or
  force-pushed, and take changes only through an approved pull request with green CI. Other
  branches are not protected.

**Notch8 staff:** to look up logs and traces from a deployed environment, see [runbooks/signoz_mcp.md in notch8-ops](https://github.com/notch8/notch8-ops/blob/main/runbooks/signoz_mcp.md).

### Deploy configuration

`bin/helm_deploy` deploys the [Hyrax Helm chart](https://github.com/samvera/hyrax/tree/main/chart/hyrax) with values from `ops/`: `shared-deploy.tmpl.yaml` holds what every environment shares, and `dev`, `staging` and `production` files hold only what differs. Lists in an environment file replace the shared list rather than merging with it.

The `Deploy` workflow fills `$VARIABLES` in these templates with `envsubst` (write a literal `$` as `${DOLLAR}`), then runs `bin/helm_deploy`, which runs `helm lint` before `helm upgrade`. The `Deploy Values` workflow lints each environment on pull requests; locally, `HELM_LINT_ONLY=true` does the same without deploying.

These templates target [Notch8](https://notch8.com)'s cluster. On another cluster, review:

- **Hosts and TLS:** `*.notch8.cloud` hosts and the `letsencrypt-production-dns` cert-manager issuer
- **Ingress:** `nginx.org/*` annotations, which need NGINX Inc's ingress controller rather than ingress-nginx
- **Cluster services:** the `aws-efs` storage class; `externalPostgresql.host` (a connection pooler, which is why `PGSSLMODE`, `DB_PREPARED_STATEMENTS` and `DB_ADVISORY_LOCKS` are set) and the `ensure-schema-migrations` init container's host; `externalSolrHost`; the `kube-dns` resolver used by `nginx.upstream.leastConn`
- **File storage:** originals go to S3 (`REPOSITORY_S3_*`); set each environment's `knapsack.repositoryS3Bucket` (`REPLACE_REPOSITORY_BUCKET` until then) and the shared `knapsack.repositoryS3Region`. Pods get no access keys, so the cluster must grant bucket access to the AWS SDK's default credentials
- **Images:** `knapsack.iiifHost` is the serverless-iiif CloudFront host nginx serves `/iiif` from. Unset, Riiif serves images. It needs the `tufts-knapsack-iiif-origin-verify` Secret in the namespace, and Hyku's `/check-iiif`
- **Secrets:** a `tufts-knapsack-env` Secret in each namespace, made by an ExternalSecret in notch8-ops (`solrExistingSecret`, the `ensure-schema-migrations` init container). GitHub environments hold only `KUBECONFIG_FILE`
- **Mail:** off on dev and staging, SendGrid on production (`knapsack.smtp`)
- **Edge and logging:** Cloudflare real-IP ranges and the `loki` access log format in `nginx.extraHttpConfig`
- **Pipeline:** the [notch8/actions](https://github.com/notch8/actions) workflows and their `dtzar/helm-kubectl` container

## Contributing

Tufts and Notch8 developers both work here.

1. Pick or open an issue on the [board](https://github.com/orgs/notch8/projects/109).
2. Branch from `main`, named after the issue: `i<issue number>-<short-summary>`.
3. Open a pull request to `main` that says which issue it closes, and ask for a review.
4. It needs one approval and a green Build Test Lint run before it can merge. Merging to `main`
   deploys to dev.

This repository is public: never commit Tufts data, credentials, or internal hostnames. Test with
made-up fixtures.

### What we merge

- **Tests for new behavior.** A spec that fails without the change; a request or feature spec for
  anything a person clicks.
- **Accessible pages.** Changed pages meet WCAG 2.1 AA (SOW UX-1). Run axe on them before asking for
  review.
- **Matches the requirement.** When the issue names an SOW ID, such as "(SOW Dis-1)", the change meets
  that requirement's acceptance criterion in Exhibit B. Tufts checks it in production.
- **Stays upgradable.** Prefer configuration and the metadata profile over code. Never edit the
  `hyrax-webapp` submodule; override it here with an `OVERRIDE` comment (see
  [Fix it upstream first](#fix-it-upstream-first)).

### Here or upstream?

Decide before you start, and note the answer on the issue:

1. **Would another Hyku site want it?** Open the pull request against
   [samvera/hyku](https://github.com/samvera/hyku) or the gem. Put new behavior behind a setting that
   is off by default, so existing sites don't change when they upgrade. Override here only until it
   is released, with an `OVERRIDE` comment saying when to remove it.
2. **Tufts only** (branding, Tufts' metadata profile, the MIRA migration)? Build it here.
3. **Not sure?** Ask on the issue and tag the Notch8 tech lead before writing code.

## License

Available as open source under the terms of the [Apache 2.0](https://opensource.org/license/apache-2-0/) license.
