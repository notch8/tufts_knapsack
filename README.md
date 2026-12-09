<!-- START doctoc generated TOC please keep comment here to allow auto update -->
<!-- DON'T EDIT THIS SECTION, INSTEAD RE-RUN doctoc TO UPDATE -->
**Table of Contents**  *generated with [DocToc](https://github.com/thlorenz/doctoc)*

- [HykuKnapsack](#hykuknapsack)
  - [Introduction](#introduction)
    - [Version strategy](#version-strategy)
    - [Precedence](#precedence)
  - [Usage](#usage)
    - [Creating Your Knapsack](#creating-your-knapsack)
      - [New Repository](#new-repository)
      - [Fork on Github](#fork-on-github)
    - [Hyku and HykuKnapsack](#hyku-and-hykuknapsack)
    - [Overrides](#overrides)
    - [Deployment scripts](#deployment-scripts)
    - [Theme files](#theme-files)
    - [Gems](#gems)
  - [Deploying](#deploying)
  - [Converting a Fork of Hyku Prime to a Knapsack](#converting-a-fork-of-hyku-prime-to-a-knapsack)
  - [Using the Knapsacker Tool](#using-the-knapsacker-tool)
  - [Installation](#installation)
  - [Contributing](#contributing)
  - [License](#license)

<!-- END doctoc generated TOC please keep comment here to allow auto update -->

# HykuKnapsack

[Hyku Knapsack](https://github.com/samvera-labs/hyku_knapsack) is a little wrapper around Hyku to make development and deployment easier. Primary goals of this project
include making contributing back to the Hyku project easier and making upgrades a snap.

## Introduction

[Hyku](https://github.com/samvera/hyku) is a Rails application that leverages Rails Engines and other gems to provide functionality.  A Hyku Knapsack is also a Rails engine, but it integrates differently than other engines.

### Version strategy

Hyku Knapsack versions are aligned with [Hyku](https://github.com/samvera/hyku) versions: **Knapsack 6** works with the **Hyku 6** series, **Knapsack 7** with the **Hyku 7** series (which introduces breaking changes), and so on. That way you can tell at a glance which Knapsack release to use for a given Hyku version. Pick the Knapsack major version that matches your Hyku major version.

### Precedence

In a traditional setup, a Rails' application's views, translations, and code supsedes all other gems and engines.  However, we have setup Hyku Knapsack to have a higher load precedence than the underlying Hyku application.

The goal being that a Hyku Knapsack should make it easier to maintain, upgrade, and contribute fixes back to Hyku.

See [Overrides](#overrides) for more discussion on working with a Hyku Knapsack.

## Usage

### Creating Your Knapsack

In working on a Hyku Knapsack, you want to be able to track changes in the upstream knapsack as well as make local changes for your application.  Start by making a clone.  You can do this by:

- _Preferred_ Creating a [New Repository](#new-repository) and pushing your local clone
- Creating a [Fork on Github](#fork-on-github)

#### New Repository

In your Repository host of choice, create a new (and for now empty) repository.

- `$PROJECT_NAME` must only contain letters, numbers and underscores due to a bundler limitation.
- `$NEW_REPO_URL` is the location of your application's knapsack git project (e.g. https://github.com/my-org/my_org_knapsack)

```bash
git clone https://github.com/samvera-labs/hyku_knapsack $PROJECT_NAME_knapsack
cd $PROJECT_NAME_knapsack
git remote rename origin prime
git remote add origin $NEW_REPO_URL
git branch -M main
git push -u origin main
```

Naming the `samvera-labs/hyku_knapsack` as `prime` helps clarify what we mean.  In conversations about Hyku instances, invariably we use the language of Prime to reflect what's in Samvera's repositories.  By using that language for remotes, we help reinforce the concept that `https://github.com/samvera/hyku` is Hyku prime and `https://github.com/samvera-labs/hyku_knapsack` is Knapsack prime.

#### Fork on Github

If you choose to fork Knapsack, be aware that this will impact how you manage pull requests via Github.  Namely as you submit PRs on your Fork, the UI might default to applying that to the fork's origin (e.g. Knapsack upstream).

To ease synchronization of your Knapsack and Knapsack "prime", consider adding knapsack prime as a remote:

```bash
cd $PROJECT_NAME_knapsack
git remote add prime https://github.com/samvera-labs/hyku_knapsack
```

### Keeping Your Knapsack Updated with Prime

Whether you've set up your Knapsack using a new repository or a fork, you may want to pull in updates from `hyku_knapsack` prime (i.e., `https://github.com/samvera-labs/hyku_knapsack`) over time. To do this, ensure you've added the upstream remote as `prime`:

```bash
git remote add prime https://github.com/samvera-labs/hyku_knapsack
```

To fetch and merge in changes from the prime repository:

```bash
git fetch prime
git merge prime/main
```

If you prefer a cleaner commit history, you may rebase instead:

```bash
git fetch prime
git rebase prime/main
```

After resolving any conflicts, push the updates to your repository:

```bash
git push origin main
```

This setup ensures your Knapsack stays aligned with ongoing improvements and bug fixes in the Hyku Knapsack project.


### Hyku and HykuKnapsack

You run your Hyku application by way of the HykuKnapsack.  As mentioned, the HykuKnapsack contains your application's relevant information for running an instance of Hyku.

There are two things you need to do:

- Ensure you have the [reserved branch](#reserved-branch)
- Initialize the [Hyku submodule](#hyku-submodule)

#### Reserved Branch

Knapsack turns the assumptions of a Rails engine upside-down; the application overlays traditional engines, but Knapsack overlays the application.  As such the Gemfile declared in Hyku does some bundler trickery.

In the `$PROJECT_NAME_knapsack` directory, you need to run the following:

```bash
git fetch prime
git checkout prime/required_for_knapsack_instances
git switch -c required_for_knapsack_instances
```

For Hyku to build with Knapsack, we need a local branch named `required_for_knapsack_instances`.  _Note:_ As we work more with Knapsack maintenance there may be improvements to this shim.

#### Hyku Submodule

A newly cloned knapsack will have an empty `./hyrax-webapp` directory.  That is where the Hyku application will exist.  The version of Hyku is managed via a [Git submodule](https://git-scm.com/docs/git-submodule).

To bring that application into your knapsack, you will need to initialize the Hyku submodule:

```bash
❯ git submodule init
Submodule 'hyrax-webapp' (https://github.com/samvera/hyku.git) registered for path 'hyrax-webapp'
```

Then update the submodule to clone the remote Hyku repository into `./hyrax-webapp`.  The `KNAPSACK-SPECIFIED-HYKU-REPOSITORY-SHA` is managed within the Hyku Knapsack (via Git submodules).

```bash
❯ git submodule update
Cloning into '/path/to/$PROJECT_NAME_knapsack/hyrax-webapp'...
Submodule path 'hyrax-webapp': checked out '<KNAPSACK-SPECIFIED-HYKU-REPOSITORY-SHA>'
```

The configuration of the submodule can be found in the `./.gitmodules` file.  During development, we've specified the submodule's branch (via `git submodule set-branch --branch <NAME> -- ./hyrax-webapp`).

Below is an example of our Adventist Knapsack submodule.

```
❯ cat .gitmodules
[submodule "hyrax-webapp"]
	path = hyrax-webapp
	url = https://github.com/samvera/hyku.git
	branch = adventist_dev
```

When you want to bring down an updated version of your Hyku submodule, use the following:

```bash
> git submodule update --remote
```

This will checkout the submodule to the HEAD of the specified branch.

### 🚀 Getting Started with Stack Car

Hyku Knapsack uses [Stack Car](https://github.com/notch8/stack_car) to manage Docker-based development.
For alternative setup options, refer to [Hyku's Getting Started](https://github.com/samvera/hyku/blob/main/docs/getting-started.md).

> **Important:** All commands below should be run from the **root of your Knapsack project**, **not** from within the `hyrax-webapp` submodule.

#### 1. Install Stack Car (if you haven't already)

```bash
gem install stack_car
```

#### 2. Set up the development proxy

You only need to run this once per installed version of Stack Car:

```bash
sc proxy cert
sc proxy up
```

#### 3. Prepare and start the stack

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

#### 4. Open the app in your browser

The app is at `https://admin-tufts-knapsack.localhost.direct/`, and a tenant at
`https://{tenant}-tufts-knapsack.localhost.direct/`. The `tufts-knapsack` half is `APP_NAME`, which
stack_car derives from the directory name.

Always use that hostname, never `localhost:3000` or the container IP. Indexed thumbnail URLs are
absolute and built from the tenant cname, so only the Traefik hostname resolves them.

The `web` container runs the Rails server itself, so the app is up as soon as `sc up` finishes. Starting
a second server inside it fails with `Address already in use - bind(2) for "0.0.0.0" port 3000`. To
start the server by hand, use a compose override (below).

#### 5. Open a shell in the container (if needed)

```bash
sc sh
```

Inside the container the Knapsack root is `/app/samvera` and Hyku is `/app/samvera/hyrax-webapp`.
`docker-compose.yml` bind-mounts `.:/app/samvera` and sets `BUNDLE_LOCAL__HYKU_KNAPSACK=/app/samvera`
so the local Knapsack is used instead of the released gem.

### Compose overrides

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

### Running without Fedora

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

### Flexible metadata

Tufts runs flexible metadata: `docker-compose.yml` sets `HYRAX_FLEXIBLE=true` in the same list, which
overrides the `false` in `.env`. The app and the specs both run with it on, and work types take their
fields from the tenant's metadata profile rather than from schema YAML.

### Tests and lint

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

### Troubleshooting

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

### Overrides

Before overriding anything, please think hard (or ask the community) about whether what you are working on is a bug or feature that can apply to Hyku itself. If it is, please make a branch in your Hyku checkout (`./hyrax-webapp`) and do the work there. Read more about [working with Hyku branches in your Knapsack](https://github.com/samvera-labs/hyku_knapsack/wiki/Hyku-Branches).

Adding decorators to override features is fairly simple. We do recommend some [best practices](https://github.com/samvera-labs/hyku_knapsack/wiki/Decorators-and-Overrides).

Any file with `_decorator.rb` in the app or lib directory will automatically be loaded along with any classes in the app directory.

### Deployment scripts

`bin/helm_deploy` deploys the [Hyrax Helm chart](https://github.com/samvera/hyrax/tree/main/chart/hyrax) with values from `ops/`: `shared-deploy.tmpl.yaml` holds what every environment shares, and `dev`, `staging` and `production` files hold only what differs. Lists in an environment file replace the shared list rather than merging with it.

The `Deploy` workflow fills `$VARIABLES` in these templates with `envsubst` (write a literal `$` as `${DOLLAR}`), then runs `bin/helm_deploy`, which runs `helm lint` before `helm upgrade`. The `Deploy Values` workflow lints each environment on pull requests; locally, `HELM_LINT_ONLY=true` does the same without deploying.

These templates target [Notch8](https://notch8.com)'s cluster. On another cluster, review:

- **Hosts and TLS:** `*.notch8.cloud` hosts and the `letsencrypt-production-dns` cert-manager issuer
- **Ingress:** `nginx.org/*` annotations, which need NGINX Inc's ingress controller rather than ingress-nginx
- **Cluster services:** the `aws-efs` storage class; `externalPostgresql.host` (a connection pooler, which is why `PGSSLMODE`, `DB_PREPARED_STATEMENTS` and `DB_ADVISORY_LOCKS` are set) and the `ensure-schema-migrations` init container's host; `externalSolrHost`; the `kube-dns` resolver used by `nginx.upstream.leastConn`
- **File storage:** originals go to S3 (`REPOSITORY_S3_*`); set each environment's `knapsack.repositoryS3Bucket` (`REPLACE_REPOSITORY_BUCKET` until then) and the shared `knapsack.repositoryS3Region`. Pods get no access keys, so the cluster must grant bucket access to the AWS SDK's default credentials
- **Secrets:** a `tufts-knapsack-env` Secret in each namespace, made by an ExternalSecret in notch8-ops (`solrExistingSecret`, `redis.auth.existingSecret`, the `ensure-schema-migrations` init container). GitHub environments hold only `KUBECONFIG_FILE`
- **Mail:** off on dev and staging, SendGrid on production (`knapsack.smtp`)
- **Edge and logging:** Cloudflare real-IP ranges and the `loki` access log format in `nginx.extraHttpConfig`
- **Pipeline:** the [notch8/actions](https://github.com/notch8/actions) workflows, their `dtzar/helm-kubectl` container and the `github` image pull secret

### Theme files

Theme files (views, css, etc) can be added to the knapsack. We recommend adding an [override comment](https://github.com/samvera-labs/hyku_knapsack/wiki/Decorators-and-Overrides#best-practices-for-view-overrides)

### Gems

It can be useful to add additional gems to the bundle. This can be done without editing Hyku by adding them to the [./bundler.d/example.rb](./bundler.d/example.rb).  [See the bundler-inject documentation for more details](https://github.com/kbrock/bundler-inject/) on overriding and adding gems.

**NOTE:** Do not add gems to the gemspec nor Gemfile.  When you add to the knapsack Gemfile/gemspec, when you bundle, you'll update the Hyku Gemfile; which will mean you might be updating Hyku prime with knapsack installation specific dependencies.  Instead add gems to `./bundler.d/example.rb`.

### Work Resource Generator

This project includes a Rails generator to create new custom work types within your Hyku Knapsack application. This generator is a modified version of the one provided by Hyrax, specifically adapted to ensure that all generated files are created within the knapsack directory structure, rather than in the core Hyku submodule.

To use the generator, run the following command from the root of your knapsack project:

```bash
bundle exec rails generate hyku_knapsack:work_resource WorkType
```
Replace `WorkType` with the desired name for your new work type. The generator will create the necessary model, controller, form, indexer, and view files in the appropriate directories within the knapsack, and add the type to `config/work_types.yml`, the list `config/initializers/hyrax.rb` registers with Hyrax. `bundle exec rails destroy hyku_knapsack:work_resource WorkType` removes the files and the list entry.

## Deploying

Tufts runs loose until go-live, modeled on UTK before its launch: no approvals, no required checks,
and no promotion PRs, so the team can iterate quickly. The locked-down flow arrives at go-live
([#3](https://github.com/notch8/tufts_knapsack/issues/3)).

| Branch | Environment |
| --- | --- |
| `main` | dev |
| `staging` | staging |
| `production` | production |

- A push to any of those branches deploys automatically once Build Test Lint passes, but only while
  the repository variable `DEPLOY_ENABLED` is `true`. It stays unset until the deploy configs and cluster secrets land
  ([#53](https://github.com/notch8/tufts_knapsack/issues/53)), so those runs show as skipped.
- To ship to production between pushes, run **Actions > Deploy > Run workflow** on `main` and pick
  `production`. Any branch can go to any environment this way, which is also how to roll back.
- No environment requires approval. `main`, `staging` and `production` cannot be deleted or
  force-pushed; nothing else is enforced.

## Converting a Fork of Hyku Prime to a Knapsack

Prior to Hyku Knapsack, organizations would likely clone [Hyku](https://github.com/samvera/hyku) and begin changing the code to reflect their specific needs.  The result was that the clone would often drift away from Samvera Hyku version.  This drift created challenges in reconciling what you had changed locally as well as how you could easily contribute some of your changes upstream to Samvera's Hyku.

With Hyku Knapsack, the goal is three-fold:

1. To isolate the upstream Samvera Hyku code from your local modifications.  This isolation is via the `./hyrax-webapp` submodule.
2. To provide a clear and separate space for extending/overriding Hyku functionality.
3. To provide a cleaner pathway for upgrading the underlying Hyku application; for things such as security updates, bug fixes, and upstream enhancements.

From those goals, we can begin to see what we want in our Hyku Knapsack:

1. Files that are not found in Hyku
2. Or files that are different from what is in Hyku (and thus will be loaded at a higher precedence)

Assuming you're working from a fork of Samvera's Hyku repository, these are some general steps.  First clone the Hyku Knapsack ([see the Usage section](#usage)).  You'll also want to initialize the git submodule.  Point the `./hyrax-webapp` to the branch/SHA of Samvera's Hyku that you want to use; **Note:** that version must include a `gem 'hyku_knapsack'` declaration (e.g. introduced in  [7853fe5d](https://github.com/samvera/hyku/blob/7853fe5d79afd9d90cec3b9ef666681b287ef4d0/Gemfile)).

You'll also want to have a local copy of your Hyku application.

You can then use `bin/knapsacker` to generate a list of files that need review.  That will give you a list of:

- Files in your Hyku that are exact duplicates of upstream Hyku file (prefix with `=`)
- Files that are in your Hyku but not in upstream Hyku (prefixed with `+`)
- Files that are changed in your Hyku relative to upstream Hyku (prefix with `Δ`)

You can pipe that output into a file and begin working on reviewing and moving files into the Knapsack.  This is not an easy to automate task, after all we're paying down considerable tech debt.

Once you've moved over the files, you'll want to boot up your Knapsack and then work through your test plan.

The `bin/knapsacker` is general purpose.  I have used it to compare one non-Knapsack Hyku instance against Samvera's Hyku.  I have also used it to compare a Knapsack's file against it's submodule Hyku instance.

## Using the Knapsacker Tool

The `bin/knapsacker` tool is a powerful utility for comparing files between different Hyku repositories. It helps identify which files are duplicates, which are unique, and which have been modified - making it easier to migrate from a traditional Hyku fork to a Knapsack structure or compare your Knapsack against upstream changes.

### Basic Usage

```bash
bin/knapsacker -y <your-directory> -u <upstream-directory>
```

#### Parameters

- `-y` (yours): Path to your Hyku repository or the directory you want to compare
- `-u` (upstream): Path to the upstream/reference repository to compare against

### Common Use Cases

#### 1. Comparing Your Hyku Fork Against Knapsack Prime
If you have an existing Hyku fork and want to see what needs to be moved to a Knapsack:

```bash
bin/knapsacker -y /path/to/your-hyku-fork -u .
```

#### 2. Comparing Your Knapsack Against Its Hyku Submodule
To see what files in your Knapsack differ from the underlying Hyku application:

```bash
bin/knapsacker -y . -u ./hyrax-webapp
```

#### 3. Comparing Any Two Hyku Repositories
```bash
bin/knapsacker -y /path/to/repo-a -u /path/to/repo-b
```

### Understanding the Output

The knapsacker generates three categories of files:

#### Files with `=` prefix
**exact duplicates** - Files in "yours" that are identical to "upstream" files. These typically don't need to be in your Knapsack since they're already provided by the base Hyku application.

#### Files with `+` prefix  
**unique to yours** - Files that exist in your repository but not in upstream. These are candidates for inclusion in your Knapsack as they represent custom functionality.

#### Files with `Δ` prefix
**modified files** - Files that exist in both repositories but have different content. These need review to determine if the changes should be moved to your Knapsack.

### Example Output

```
------------------------------------------------------------------------
Knapsacker run context:
------------------------------------------------------------------------
- Working Directory: /Users/example/hyku_knapsack
- Your Dir: /path/to/your-hyku
- Upstream Dir: .
- Patterns to Check:
  - spec/**/*.*
  - app/**/*.*
  - lib/**/*.*

------------------------------------------------------------------
Files in "yours" that are exact duplicates of "upstream" files
They are prefixed with a `='
------------------------------------------------------------------

----------------------------------------------------
Files that are in "yours" but not in "upstream" 
They are prefixed with a `+'
----------------------------------------------------
+ app/models/custom_work.rb
+ app/controllers/custom_controller.rb
+ lib/custom_service.rb

-------------------------------------------------------------
Files that are changed in "yours" relative to "upstream"
They are prefixed with a `Δ'
-------------------------------------------------------------
Δ config/application.rb
Δ app/models/user.rb
```

### Migration Workflow

1. **Run the comparison**: Use knapsacker to generate the file comparison
2. **Review `+` files**: These likely need to be copied to your Knapsack
3. **Analyze `Δ` files**: Determine which changes are customizations vs. bug fixes
   - Bug fixes should ideally be contributed back to Hyku prime
   - Customizations should be moved to your Knapsack as decorators/overrides
4. **Ignore `=` files**: These don't need to be in your Knapsack

### Tips

- **Pipe output to a file** for easier review: `bin/knapsacker -y ../your-hyku -u . > comparison.txt`
- **Focus on meaningful changes**: Not all `Δ` files need to be moved - some differences might be configuration or environment-specific
- **Use decorators when possible**: Instead of wholesale file replacement, consider using Rails decorators for modifications. See [best practices](https://github.com/samvera-labs/hyku_knapsack/wiki/Decorators-and-Overrides)
- **Test thoroughly**: After migration, ensure your Knapsack works correctly with your changes

## Installation

You don't need to edit Hyku or the submodule's Gemfile. Clone the Knapsack at the version that matches your target Hyku series (see [Version strategy](#version-strategy))—e.g. tag `v6.0.0` for a specific release or branch `main` to track the latest for that series. The Knapsack repo pins the `hyrax-webapp` submodule to a Hyku commit that works with that Knapsack version. After cloning, initialize and update the submodule:

```bash
git submodule init
git submodule update
```

The submodule pointer is part of the Knapsack tree (and recorded in [.gitmodules](./.gitmodules)); which Hyku version you get is determined by the Knapsack version you checked out.

## Contributing

Contribution directions go here.

## License

The gem is available as open source under the terms of the [Apache 2.0](https://opensource.org/license/apache-2-0/).
