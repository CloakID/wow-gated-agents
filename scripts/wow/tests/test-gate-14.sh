#!/usr/bin/env bash
# GATE-14 negative test (frisbii PII composition): capture-the-response-whole
# plus a legitimately widened spec scope committed 159 third-party customer
# records with every gate green — the framework had a rule about what must be
# CAPTURED and none about what may be COMMITTED. The controls rule out the two
# ways the gate could cheat: an emptied field must not refuse (or the gate is
# an off switch), and a deliberate capture marked pii-ok must pass VISIBLY.
source "$(dirname "$0")/lib.sh"
FIX="$(setup_fixture_repo)"
echo "GATE-14"

mkdir -p "$FIX/runs/260903-x-r1/evidence"

printf '{"id": 7, "email": "jane@example.net", "plan": "pro"}\n' \
  > "$FIX/runs/260903-x-r1/evidence/customers.json"
assert_rejects "populated email in staged evidence" "$FIX" "personal-data field 'email'" \
  gate-14 --paths runs/260903-x-r1/evidence/customers.json

printf 'name: acme\naddress: 12 Main St\n' > "$FIX/runs/260903-x-r1/evidence/vendor.yaml"
assert_rejects "populated address in staged evidence" "$FIX" "personal-data field 'address'" \
  gate-14 --paths runs/260903-x-r1/evidence/vendor.yaml

# Control 1: the same capture with the field emptied is a declared trim.
printf '{"id": 7, "email": "", "plan": "pro"}\n' \
  > "$FIX/runs/260903-x-r1/evidence/customers.json"
assert_accepts "emptied field passes (declared-trim shape)" "$FIX" \
  gate-14 --paths runs/260903-x-r1/evidence/customers.json

# Control 2: a deliberate capture is possible — and visible.
printf 'pii-ok: PO decision D-9, synthetic tenant only\n{"email": "jane@example.net"}\n' \
  > "$FIX/runs/260903-x-r1/evidence/deliberate.json"
assert_accepts "pii-ok marker admits a deliberate capture visibly" "$FIX" \
  gate-14 --paths runs/260903-x-r1/evidence/deliberate.json

# Control 3: the scan is scoped to evidence paths — source code mentioning an
# email FIELD is not run evidence.
mkdir -p "$FIX/src"
printf 'user.email = form.email\n' > "$FIX/src/form.py"
assert_accepts "non-evidence paths are out of scope" "$FIX" gate-14 --paths src/form.py
# v0.7.7 (prodsim/F-133, prodsim/F-142): … but a named path the scan drops is NAMED, and one that does not exist is refused
assert_output "a named path outside the evidence globs is NAMED as not scanned (prodsim/F-133)" "$FIX" \
  "note: --paths named src/form.py and gate-14 does NOT grade it (outside pii_scan.paths" gate-14 --paths src/form.py
assert_rejects "a named evidence path that does not exist is refused, not counted as a subject (prodsim/F-142)" "$FIX" \
  "gate-14 --paths names runs/260814-t-r1/evidence/U1/nope.json, which does not exist" \
  gate-14 --paths runs/260814-t-r1/evidence/U1/nope.json

# ---- platform/F-108 + engine/F-158 (v0.7.7): the heuristic reads the key's
# shape and the value, and still errs toward catching.
EV="runs/260903-x-r1/evidence"
ev14() { printf '%s\n' "$1" > "$FIX/$EV/probe.txt"; }
ev14 'MIMIR_ADDRESS: ${{ vars.GRAFANA_STACK_URL }}'
assert_accepts "a template reference is not a populated address (platform/F-108)" "$FIX" \
  gate-14 --paths $EV/probe.txt
ev14 'email: $ADMIN_MAIL'
assert_accepts "a variable reference is not a populated email (platform/F-108)" "$FIX" \
  gate-14 --paths $EV/probe.txt
ev14 'MIMIR_ADDRESS: 12 Main St'
assert_rejects "control: a literal under the same key is still refused (platform/F-108)" "$FIX" \
  "personal-data field 'address'" gate-14 --paths $EV/probe.txt
ev14 'unzip: yes'
assert_accepts "a short field name inside a lowercase word is not a key: unzip (platform/F-108)" "$FIX" \
  gate-14 --paths $EV/probe.txt
ev14 'gzip=on'
assert_accepts "a short field name inside a lowercase word is not a key: gzip (platform/F-108)" "$FIX" \
  gate-14 --paths $EV/probe.txt
ev14 'user_zip: 90210'
assert_rejects "control: a short field at a key-segment start is still refused: user_zip (platform/F-108)" "$FIX" \
  "personal-data field 'zip'" gate-14 --paths $EV/probe.txt
ev14 'userZip: 90210'
assert_rejects "control: a short field at a camelCase hump is still refused: userZip (platform/F-108)" "$FIX" \
  "personal-data field 'zip'" gate-14 --paths $EV/probe.txt
ev14 'unzip: yes, zip: 90210'
assert_rejects "control: a skipped match does not hide a real one later on the line (platform/F-108)" "$FIX" \
  "personal-data field 'zip'" gate-14 --paths $EV/probe.txt
ev14 'billing_address: 12 Main St'
assert_rejects "control: compound keys are still caught by the substring match: billing_address (platform/F-108)" "$FIX" \
  "personal-data field 'address'" gate-14 --paths $EV/probe.txt
ev14 '"customerEmail": "jane@corp.net"'
assert_rejects "control: compound keys are still caught: customerEmail (platform/F-108)" "$FIX" \
  "personal-data field 'email'" gate-14 --paths $EV/probe.txt
ev14 'telephone: 555-1234'
assert_rejects "control: a long field name inside a word is still caught: telephone (platform/F-108)" "$FIX" \
  "personal-data field 'phone'" gate-14 --paths $EV/probe.txt
ev14 'LISTEN_ADDRESS=0.0.0.0:80'
assert_accepts "a network address is not a postal one: host:port (platform/F-108)" "$FIX" \
  gate-14 --paths $EV/probe.txt
ev14 'ip_address: 10.0.0.1'
assert_accepts "a network address is not a postal one: IPv4 (platform/F-108)" "$FIX" \
  gate-14 --paths $EV/probe.txt
ev14 'phone: 10.0.0.1'
assert_rejects "control: the network-address exemption is for address fields only (platform/F-108)" "$FIX" \
  "personal-data field 'phone'" gate-14 --paths $EV/probe.txt
ev14 'git -c user.email=u1-plant@invalid commit -qm plant'
assert_accepts "a placeholder committer on a reserved TLD is not personal data: @invalid (engine/F-158)" "$FIX" \
  gate-14 --paths $EV/probe.txt
ev14 'export GIT_COMMITTER_EMAIL=plant@example.invalid'
assert_accepts "a placeholder committer on a reserved TLD is not personal data: .invalid (engine/F-158)" "$FIX" \
  gate-14 --paths $EV/probe.txt
ev14 '{"email": "real.person@gmail.com"}'
assert_rejects "control: a real address is still refused (engine/F-158)" "$FIX" \
  "personal-data field 'email'" gate-14 --paths $EV/probe.txt
ev14 'email=a@invalid.gmail.com'
assert_rejects "control: a reserved label that is not the TLD does not exempt (engine/F-158)" "$FIX" \
  "personal-data field 'email'" gate-14 --paths $EV/probe.txt
# the line marker: the exemption is one line wide, and says so
printf 'SMTP_EMAIL: bot  # pii-ok-line: service account name, not a person\n' > "$FIX/$EV/probe.txt"
assert_accepts "pii-ok-line admits the one line it sits on (engine/F-158)" "$FIX" \
  gate-14 --paths $EV/probe.txt
printf 'SMTP_EMAIL: bot  # pii-ok-line: service account name\n{"email": "real.person@gmail.com"}\n' > "$FIX/$EV/probe.txt"
assert_rejects "control: pii-ok-line does not exempt the rest of the file (engine/F-158)" "$FIX" \
  "probe.txt:2 populated personal-data field 'email'" gate-14 --paths $EV/probe.txt
assert_rejects "the refusal names the line marker as the narrow exit (engine/F-158)" "$FIX" \
  "pii-ok-line: <reason>" gate-14 --paths $EV/probe.txt
rm -f "$FIX/$EV/probe.txt"

# Subject-absent: no scope is not a pass.
assert_rejects "no scope given" "$FIX" "not a pass" gate-14

finish
