FROM solr:10.1.0

COPY --chown=solr:solr conf /opt/solr/server/solr/configsets/sunspot/conf

# Creates core "default" under /var/solr/data on first start, then runs Solr in the foreground
#
# The first start copies the core's config into the volume at /var/solr,
# and a later image never replaces it. A change to conf/ reaches an
# existing core only if the volume is emptied, which needs a full
# reindex, or if the files are copied into the core by hand.
# Solr 10 does not start on a volume that Solr 8 used, and cannot read
# its index: empty the volume or mount a new one, then reindex.
CMD ["solr-precreate", "default", "/opt/solr/server/solr/configsets/sunspot"]
