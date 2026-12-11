# SHARIAsource

## Local dev

### docker-compose
- `docker compose up --build` builds the `rails` and `solr` services and starts them with `db` and `redis`.
- Put a PSQL dump from production in `database_dumps`
- To load the data, `docker compose exec db bash` and then use pg_restore to load the data into the database: `pg_restore -U postgres -d shariasource_local /database_dumps/<EXPORTED_FILE>.dump`

### Solr
- Runs as the `solr` service in `docker-compose.yml`, built from `docker/solr`. This is the image that production runs. The app reaches it through `SOLR_HOST`.
- It has two cores: `development`, which the app searches, and `test`, which the search specs empty and fill.
- The index is in the `local_solr_data` volume. A core keeps the schema it started with, so after a change to `docker/solr/conf` remove the volume, start again and reindex.
- If you aren't seeing any search results, you probably need to reindex: `docker compose exec rails bash` and then `bundle exec rake sunspot:reindex`. This usually takes 15-20 minutes.

### Caching (Redis)
- Runs as the `redis` service in `docker-compose.yml` (Redis 7). The app reaches it through `REDIS_URL`. Sidekiq 7 needs Redis 6.2 or later.

### Updating gems
- Change Ruby and gem versions in `Gemfile`
- `exec` into Rails
- `bundle update`; this will update the `Gemfile.lock` file. May need to adjust versions of gems to get them to work together.
- Commit the `Gemfile` and `Gemfile.lock` files

### other

- Use `rvm` to install the version of Ruby specified in the `Gemfile`.
- `bundle install` (or `bundle _1.16.1_ install`)
- Copy `config/database.example.yml` to `config/database.yml` and fill out the appropriate fields.
- In development and test Rails makes its own secret key in `tmp/local_secret.txt`. In production it reads `SECRET_KEY_BASE`. To generate a random long secret, use `bin/rails secret`.
- Add Google Analytics tags in `application.js` and `layouts/shared/_google_analytics`
- The first admin user must be set in the rails console. Create a user, `rails c`, and set the admin flag. Future roles can be set in-app by this admin.


## License

SHARIAsource is licensed under the GNU GPL 3.0 License.

## Copyright

2017-2023 President and Fellows of Harvard College.
