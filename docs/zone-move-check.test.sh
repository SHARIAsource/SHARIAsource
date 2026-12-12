#!/usr/bin/env bash
# Run docs/zone-move-check.sh against a fake dig. No query leaves this
# machine. Give a path to test another copy of the script:
#   docs/zone-move-check.test.sh [path/to/zone-move-check.sh]
set -u
script="${1:-$(dirname "$0")/zone-move-check.sh}"
tmp=$(mktemp -d)
trap 'rm -rf "${tmp}"' EXIT
export ZONES="${tmp}/zones" PATH="${tmp}:${PATH}"
old='ns1.digitalocean.com'
new='new.example.invalid'

# The fake dig answers "@server name type" from the rows "server name type
# rdata" in $ZONES. A row "server timeout" or "server refused" makes every
# query to that server time out or be refused.
cat > "${tmp}/dig" <<'EOF'
#!/usr/bin/env bash
s=${*: -3:1}; s=${s#@}; n=${*: -2:1}; t=${*: -1}; st=NOERROR
if grep -qxF "${s} timeout" "${ZONES}"; then
  echo ';; connection timed out; no servers could be reached'
  exit 9
fi
grep -qxF "${s} refused" "${ZONES}" && st=REFUSED
case " $* " in
  *' +comments '*) echo ";; ->>HEADER<<- opcode: QUERY, status: ${st}, id: 1" ;;
esac
[ "${st}" = NOERROR ] || exit 0
while read -r s2 n2 t2 rdata; do
  if [ "${s2} ${n2} ${t2}" = "${s} ${n} ${t}" ]; then
    printf '%s.\t300\tIN\t%s\t%s\n' "${n}" "${t}" "${rdata}"
  fi
done < "${ZONES}"
EOF
chmod +x "${tmp}/dig"

# A redirect-only zone as zone-records.py writes it.
net_ok=$(cat <<EOF
${new} shariasource.net MX 0 .
${new} shariasource.net TXT "v=spf1 -all"
${new} _dmarc.shariasource.net TXT "v=DMARC1; p=reject;"
${new} shariasource.net A 192.0.2.1
${new} www.shariasource.net A 192.0.2.1
EOF
)

passed=0 failed=0
result() {
  if [ "$2" = 0 ]; then
    passed=$((passed + 1)); echo "pass  $1"
  else
    failed=$((failed + 1)); echo "FAIL  $1"
  fi
}

# Run the script on a zone, with the rows on stdin.
run() {
  cat > "${ZONES}"
  out=$(bash "${script}" "$1" "${new}" 2>&1)
  rc=$?
}

# The run fails as a whole, and no line of its output matches the pattern.
refute() {
  run "$2"
  [ "${rc}" = 1 ] && grep -q 'some checks did not pass' <<<"${out}" \
    && ! grep -qE -- "$3" <<<"${out}"
  result "$1" $?
}

run shariasource.net <<<"${net_ok}"
[ "${rc}" = 0 ]
result 'a correct redirect-only zone passes' $?

refute 'DMARC1 in lower case fails' shariasource.net '^OK +_dmarc' \
  <<<"${net_ok//DMARC1/dmarc1}"

refute 'a TXT value that differs only in case fails' shariasource.com \
  '^OK +_dmarc' <<EOF
${old} _dmarc.shariasource.com TXT "v=DMARC1; p=none;"
${new} _dmarc.shariasource.com TXT "v=dmarc1; p=none;"
EOF

refute 'a destination in a second TXT string stays hidden' shariasource.com \
  'destination@' <<EOF
${old} shariasource.com TXT "forward-email=owner:private-" "destination@example.invalid"
EOF

refute 'a destination stays hidden when the marker is split' shariasource.com \
  'destination@' <<EOF
${old} shariasource.com TXT "forward-" "email=owner:destination@example.invalid"
EOF

refute 'a second SPF record with a split prefix fails' shariasource.net \
  '^OK +shariasource.net TXT is' <<EOF
${net_ok}
${new} shariasource.net TXT "v=" "spf1 a -all"
EOF

refute 'a missing alias whose name contains v=spf1 fails' shariasource.com \
  '^OK +shariasource.com TXT matches' <<EOF
${old} shariasource.com TXT "forward-email=v=spf1:destination@example.invalid"
${old} shariasource.com TXT "forward-email=owner:destination@example.invalid"
${new} shariasource.com TXT "forward-email=owner:destination@example.invalid"
EOF

refute 'two SPF records fail' shariasource.com '^OK +shariasource.com TXT is' <<EOF
${new} shariasource.com TXT "forward-email=owner:destination@example.invalid"
${new} shariasource.com TXT "v=spf1 a include:spf.forwardemail.net -all"
${new} shariasource.com TXT "v=spf1 include:spf.forwardemail.net -all"
EOF

refute 'a null MX next to a real MX fails' shariasource.net '^OK +shariasource.net MX' <<EOF
${net_ok}
${new} shariasource.net MX 10 mx.example.invalid.
EOF

refute 'a lookup that times out passes no check' shariasource.com '^OK' \
  <<<"${new} timeout"

refute 'a refused lookup passes no check' shariasource.com '^OK' \
  <<<"${new} refused"

echo "${passed} passed, ${failed} failed"
[ "${failed}" = 0 ]
