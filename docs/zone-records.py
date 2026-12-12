#!/usr/bin/env python3
"""Print a Route53 change batch for one shariasource zone (hub #409, step 2).

    docs/zone-records.py shariasource.com > com.json
    aws route53 change-resource-record-sets --hosted-zone-id <id> \
        --change-batch file://com.json

Carried records are read from the old nameserver when the script runs, so
nothing private is stored here. The output for shariasource.com holds the
forward-email destinations: keep that file out of this repository.

Left out on purpose: the redirect hosts (the cdn node writes those), and
searchstrata and www.sources, which are retired. The apex SPF drops `a`
(inventory finding 3). docs/zone-move-check.sh checks the result.
"""
import json
import shlex
import subprocess
import sys

SPF = '"v=spf1 include:spf.forwardemail.net -all"'
CARRIED = [  # (name, type, ttl): values are read from the old nameserver
    ("@", "MX", 14400), ("_dmarc", "TXT", 3600),
    ("hub", "NS", 1800), ("blog", "NS", 1800),
    ("pil", "NS", 1800), ("portal", "NS", 1800),
    ("s1._domainkey", "CNAME", 300), ("s2._domainkey", "CNAME", 300),
    ("em983", "CNAME", 300),
    ("courtsandcanons", "CNAME", 43200), ("lab", "CNAME", 43200),
    ("qayyim-es", "CNAME", 43200),
    ("_7249d89c810d3ce3610b630058eeaedb.courtsandcanons", "CNAME", 300),
    ("_d8f559a390849f1d5b385ad0bb05d746.lab", "CNAME", 43200),
    ("_deea47b1eeba4c62ba1f5ac64a5aec62.qayyim-es", "CNAME", 60),
]


def ask(server, name, rtype):
    """Values for a name and type, from one authoritative server. The TTLs
    come from the inventory: the old nameserver answers some names from a
    cache, with a TTL that counts down."""
    out = subprocess.run(
        ["dig", "+norecurse", "+noall", "+answer", "+authority",
         f"@{server}", name, rtype],
        capture_output=True, text=True, check=True).stdout
    rows = [line.split(None, 4) for line in out.splitlines()]
    rows = [r for r in rows if len(r) == 5 and r[3] == rtype]
    if not rows:
        sys.exit(f"no {rtype} answer for {name} from {server}")
    return sorted(r[4] for r in rows)


def change(name, rtype, ttl, values):
    return {"Action": "UPSERT", "ResourceRecordSet": {
        "Name": name, "Type": rtype, "TTL": ttl,
        "ResourceRecords": [{"Value": v} for v in values]}}


def main():
    zone = sys.argv[1] if len(sys.argv) == 2 else ""
    if zone == "shariasource.com":
        old = "ns1.digitalocean.com"
        changes = []
        for label, rtype, ttl in CARRIED:
            name = zone if label == "@" else f"{label}.{zone}"
            changes.append(change(name, rtype, ttl, ask(old, name, rtype)))
        # Route53 keeps every TXT value at one name in one record set.
        txt = ask(old, zone, "TXT")
        # One value can be split into several quoted strings at any point,
        # so it is told apart by those strings joined.
        aliases = [v for v in txt
                   if "".join(shlex.split(v)).startswith("forward-email=")]
        if len(aliases) != 7:
            sys.exit(f"expected 7 forward-email aliases, found {len(aliases)}")
        changes.append(change(zone, "TXT", 3600, aliases + [SPF]))
    elif zone in ("shariasource.net", "shariasource.info", "shariasource.org"):
        # These send no mail: null MX, empty SPF, reject (inventory finding 6).
        changes = [
            change(zone, "MX", 3600, ["0 ."]),
            change(zone, "TXT", 3600, ['"v=spf1 -all"']),
            change(f"_dmarc.{zone}", "TXT", 3600, ['"v=DMARC1; p=reject;"']),
        ]
    else:
        sys.exit(f"usage: {sys.argv[0]} shariasource.<com|net|info|org>")
    json.dump({"Comment": f"Static records for {zone}, hub #409",
               "Changes": changes}, sys.stdout, indent=2)
    print()


if __name__ == "__main__":
    main()
