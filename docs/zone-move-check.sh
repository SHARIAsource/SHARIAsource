#!/usr/bin/env bash
# Check a shariasource zone on a new nameserver against the inventory
# (docs/dns-inventory-shariasource.md), for hub #409 steps 3, 4 and 10.
#
# Before the window, ask the zone's Route53 nameserver directly:
#   docs/zone-move-check.sh shariasource.com ns-123.awsdns-45.com
#   docs/zone-move-check.sh shariasource.net ns-678.awsdns-90.net
#
# After the nameserver switch, ask a public resolver instead:
#   docs/zone-move-check.sh shariasource.com 1.1.1.1 resolver
#
# Records that are carried must give the same answer as the old nameserver.
# Records that change are checked against the value the ADR gives. Nothing is
# written anywhere. A DIFF line prints both answers. The destination of each
# forward-email alias is hidden in the output, so it is safe to paste.
set -uo pipefail

zone="${1:?usage: $0 <zone> <new-nameserver-or-resolver> [resolver]}"
new="${2:?usage: $0 <zone> <new-nameserver-or-resolver> [resolver]}"
mode="${3:-authoritative}"

case "${zone}" in
  shariasource.com) old='ns1.digitalocean.com' ;;
  shariasource.net|shariasource.info|shariasource.org) old='ns23.domaincontrol.com' ;;
  *) echo "Unknown zone: ${zone}" >&2; exit 1 ;;
esac

fail=0

# Answers for a name and type from one server, one per line, sorted, in
# ${answer}. A delegation shows up in the authority section when the server
# is authoritative for the parent, so NS reads both sections. Names are
# lowercased, but TXT data is kept as the server gives it: a forwarding
# destination and DMARC1 are case sensitive.
#
# An empty answer counts only when the server says NOERROR or NXDOMAIN. A
# lookup that times out, or gets SERVFAIL or REFUSED, is a DIFF: ask reports
# it and returns 1, and the check stops there.
ask() {
  local server="$1" name="$2" type="$3" flags='+norecurse'
  if [ "${server}" = "${new}" ] && [ "${mode}" = 'resolver' ]; then
    flags='+recurse'
  fi
  answer=$(dig "${flags}" +noall +comments +answer +authority \
      "@${server}" "${name}" "${type}" \
    | awk -v t="${type}" '
        /^;; ->>HEADER<<-/ { ok = /status: (NOERROR|NXDOMAIN),/ }
        /^;/ { next }
        $4 == t {
          sub(/^[^ \t]+[ \t]+[^ \t]+[ \t]+[^ \t]+[ \t]+[^ \t]+[ \t]+/, "")
          print (t == "TXT" ? $0 : tolower($0))
        }
        END { exit !ok }' \
    | sort) && return
  report DIFF "${name} ${type}: the lookup at ${server} failed"
  return 1
}

fqdn() {
  if [ "$1" = '@' ]; then echo "${zone}"; else echo "$1.${zone}"; fi
}

# One TXT value can be split into several quoted strings at any point, and
# it means those strings joined. So a record is told apart by its joined
# form: "v=" "spf1 -all" is an SPF record, and "forward-" "email=..." is a
# forwarding alias. A quote after an odd number of backslashes is data.
joined() {
  sed -E -e ':a' -e 's/(^|[^\\])((\\\\)*)"[[:space:]]+"/\1\2/' -e 'ta'
}

# The lines of ${answer} whose joined form matches a pattern, or with -v the
# lines whose joined form does not. Case is ignored. The lines themselves
# are printed as the server gave them.
pick() {
  local keep=0 line
  if [ "$1" = '-v' ]; then keep=1; shift; fi
  while IFS= read -r line; do
    grep -q -i -- "$1" <<<"$(joined <<<"${line}")"
    [ $? = "${keep}" ] && printf '%s\n' "${line}"
  done <<<"${answer}"
  return 0
}

# Answers on one line, with where each forward-email alias delivers hidden.
# A forwarding value is shown joined, with everything after the alias name
# hidden, so no later string and no split of the marker shows a destination.
show() {
  local line v out=''
  while IFS= read -r line; do
    v=$(joined <<<"${line}")
    if grep -q -i 'forward-email=' <<<"${v}"; then
      line=$(sed -E 's/(forward-email=)([^:"]*:)?.*/\1\2<hidden>"/I' <<<"${v}")
    fi
    out+="${out:+ | }${line}"
  done <<<"$1"
  echo "${out:-nothing}"
}

report() {
  local status="$1" label="$2"
  printf '%-6s %s\n' "${status}" "${label}"
  [ "${status}" = 'OK' ] || fail=1
}

# The new server answers exactly as the old one does.
same() {
  local name type="$2" a b
  name=$(fqdn "$1")
  ask "${old}" "${name}" "${type}" || return
  a=$(pick -v "${3:-^$}")
  ask "${new}" "${name}" "${type}" || return
  b=$(pick -v "${3:-^$}")
  if [ -n "${a}" ] && [ "${a}" = "${b}" ]; then
    report OK "${name} ${type} matches the old nameserver ($(echo "${a}" | wc -l | tr -d ' ') values)"
  else
    report DIFF "${name} ${type}"
    printf '       old: %s\n       new: %s\n' "$(show "${a}")" "$(show "${b}")"
  fi
}

# The new server's answers are exactly the expected value. With a fourth
# argument, only the answers that match it count: the SPF check ignores the
# forward-email values, but fails on a second SPF record, however its
# strings are split.
has() {
  local name type="$2" want="$3" b
  name=$(fqdn "$1")
  ask "${new}" "${name}" "${type}" || return
  b=$(pick "${4:-}")
  if [ "${b}" = "${want}" ]; then
    report OK "${name} ${type} is ${want}"
  else
    report DIFF "${name} ${type}: want ${want}, got $(show "${b}")"
  fi
}

# The new server gives some answer (an alias to the distribution).
present() {
  local name
  name=$(fqdn "$1")
  ask "${new}" "${name}" A || return
  if [ -n "${answer}" ]; then
    report OK "${name} A answers ($(echo "${answer}" | wc -l | tr -d ' ') addresses)"
  else
    report DIFF "${name} A: no answer"
  fi
}

# The new server has no such record.
absent() {
  local name
  name=$(fqdn "$1")
  ask "${new}" "${name}" "$2" || return
  if [ -z "${answer}" ]; then
    report OK "${name} $2 is retired"
  else
    report DIFF "${name} $2 still answers: $(show "${answer}")"
  fi
}

if [ "${zone}" = 'shariasource.com' ]; then
  # Mail for the root-account mailboxes. These cannot be missed. An SPF
  # record is a value that starts with v=spf1, so a forwarding value that
  # only contains that text is still compared.
  same @ MX
  same @ TXT '^"v=spf1[ "]'
  has @ TXT '"v=spf1 include:spf.forwardemail.net -all"' '^"v=spf1[ "]'
  same _dmarc TXT

  # Delegations to the zones already in Route53.
  for name in hub blog pil portal; do
    same "${name}" NS
  done

  # SendGrid, for the old server's mail until it retires (hub #388).
  for name in s1._domainkey s2._domainkey em983; do
    same "${name}" CNAME
  done

  # PIL applications and the records that renew their certificates.
  for name in courtsandcanons lab qayyim-es \
    _7249d89c810d3ce3610b630058eeaedb.courtsandcanons \
    _d8f559a390849f1d5b385ad0bb05d746.lab \
    _deea47b1eeba4c62ba1f5ac64a5aec62.qayyim-es; do
    same "${name}" CNAME
  done

  # Redirect hosts: aliases to the distribution, written by the cdn node.
  for name in @ www beta sources ojs; do
    present "${name}"
  done

  absent searchstrata CNAME
  absent _6df84a32748f5973edfd8a1abd57d777.searchstrata CNAME
  absent www.sources CNAME
else
  # Redirect-only domains: no mail, and two redirect hosts.
  has @ MX '0 .'
  has @ TXT '"v=spf1 -all"' '^"v=spf1[ "]'
  has _dmarc TXT '"v=DMARC1; p=reject;"'
  present @
  present www
fi

echo
if [ "${fail}" = 0 ]; then
  echo "${zone}: all checks passed on ${new}"
else
  echo "${zone}: some checks did not pass on ${new}"
fi
exit "${fail}"
