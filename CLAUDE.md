# CLAUDE.md

Guidance for agents working in this repository. This is the SHARIAsource
Portal, a Rails 6.1 app on Ruby 2.7.8. It is moving from a single VM to
AWS, and that work spans three repositories. Most mistakes so far came
from applying one repository's habits in another, so read this file
first.

## The three repositories

| Repository | What it holds | PRs target | Its own rules |
|---|---|---|---|
| `SHARIAsource/SHARIAsource` (this one, public) | The Portal app, its production image and its Solr image | `main` | This file |
| `SHARIAsource/hub` (private) | The Hub app, and the ADRs for all sites | `development` | `.github/CLAUDE.md` |
| `SHARIAsource/ops-infra` (private) | Terraform for every site on AWS | `ocp/development` | None written yet; see below |

This repository is public. Keep account ids, hostnames of private
systems, credentials and personal contact details out of every file,
commit and PR here.

## Before you work in another repository

A session started here does not load the other repositories' instruction
files. Before any git, issue or PR action in another repository:

1. Read that repository's instruction file (the table above) in full.
2. Follow its rules for branch names, PR titles, issue format and merge
   method. They differ from this repository's.
3. If it has no file, read its recent merged PRs and their review
   comments, and ask the user when a convention is unclear.

## Git rules that differ by repository

- **Bring a branch up to date by rebasing, never by merging the base
  in.** In `hub` this is the written "Linear history" rule. Treat
  `ops-infra` the same way. "Sync", "update" and "make it mergeable" all
  mean `git fetch origin && git rebase origin/<base>`.
- **A rebase needs a force push, and a force push needs the user's
  yes.** Use `--force-with-lease`.
- **Stacked PRs:** rebase the child branch onto the parent. Do not merge
  the parent forward. After the parent merges, rebase the child onto the
  base branch and retarget the PR.
- **Do not use GitHub's "Update with merge commit".** "Update with
  rebase" is the safe choice on that button.
- **`hub` branch and PR names** carry the issue code (`pil/#NNN` or
  `ocp/#NNN`). Its file has the full format.
- **`ops-infra`:** changes under `tf/modules/_reusable` go in their own
  PR, ahead of the service that uses them. Keep PRs small, and say in
  the PR body what each plan showed.

## Actions that reach other people

Do these only when the user asks for that exact step:

- Request a reviewer, or mark a PR ready for review.
- Open a PR that is not a draft.
- Post a comment, a review reply or an @-mention.
- Commit, push or force-push.

Draft the text, show it to the user and wait.

## Production and data

- Do not change production. Plans are read-only and fine; applies,
  deploys and anything on the live VM go through the user.
- Database dumps hold user data. They stay in `database_dumps/`, which
  git ignores, and never go into CI, a commit or an image.
- Never print a password, token or secret value. Refer to a secret by
  its name or ARN.

## The contract between this app and `ops-infra`

The Terraform module `tf/modules/services/sources` in `ops-infra` runs
this app as three ECS services: `web`, `worker` (`bundle exec sidekiq`)
and `solr`. Each side depends on the other for the items below. If you
change one here, the matching change in `ops-infra` is part of the same
piece of work, and the app side lands first.

| Item | What the app does with it |
|---|---|
| `DATABASE_URL` | Host, port and database name only, with no credentials |
| `DATABASE_USERNAME` | The database user, as it stood when the task started |
| `DATABASE_PASSWORD` | Not set on AWS. The app reads it only when `RDS_SECRET_ARN` is unset |
| `RDS_SECRET_ARN` | When set, the app reads the password from this secret each time it opens a connection (`config/initializers/database_password.rb`) |
| `REDIS_URL`, `REDIS_PASSWORD` | Cache and Sidekiq. An empty `REDIS_PASSWORD` still sends AUTH, so leave it unset locally |
| `SIDEKIQ_HEARTBEAT_FILE` | When set, the worker touches this file every 30 seconds. The worker's container health check reads it |
| `SOLR_HOST`, `SOLR_PORT` | Search |
| `SECRET_KEY_BASE`, `APP_HOST`, `WEB_CONCURRENCY` | As named |
| `SMTP_HOST` | When unset, the app delivers no mail. Staging runs without it on purpose |
| `GET /healthz` | Runs a database query. The load balancer replaces a task that returns 503 |
| Images | `sources` (this `Dockerfile`) and `sources-solr` (`docker/solr`), tagged `staging` or `latest` |
| Paths | Uploads at `/app/public/uploads` and the Solr index at `/var/solr`, both on EFS |
| Page slugs | Must not start with `media` or `static`. The CDN sends those paths elsewhere |

Decisions are recorded as ADRs in the `hub` repository. The Portal's
runtime on AWS is ADR 0007.

## Running the specs

The specs run in the development image:

```bash
docker compose run --rm -T \
  -e RAILS_ENV=test \
  -e DATABASE_URL=postgres://postgres:postgres_pw@db:5432/shariasource_test \
  rails sh -c "bundle exec rails db:create db:migrate; bundle exec rspec"
```

The `db` service must be up. The command starts `redis` and `solr`
itself, and waits until Solr answers. The search specs run against the
`test` core of the `solr` service, which is the image in `docker/solr`.
They skip only when no Solr answers at `SOLR_HOST` and `SOLR_PORT`, so a
run whose search examples are pending did not test the search. Report
failures with their output, and say so when a check was skipped.
