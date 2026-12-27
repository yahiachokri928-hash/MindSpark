#!/bin/sh
set -eu

: "${PUBLIC_ORIGIN:?PUBLIC_ORIGIN is required}"

kcadm=/opt/keycloak/bin/kcadm.sh
"$kcadm" config credentials \
  --server http://localhost:8080/auth \
  --realm master \
  --user "$KC_BOOTSTRAP_ADMIN_USERNAME" \
  --password "$KC_BOOTSTRAP_ADMIN_PASSWORD"

client_id=$("$kcadm" get clients -r mindspark -q clientId=frontend --fields id --format csv | tail -n 1 | tr -d '"\r')
if [ -z "$client_id" ]; then
  echo "Keycloak frontend client was not found" >&2
  exit 1
fi

"$kcadm" update "clients/$client_id" -r mindspark \
  -s "redirectUris=[\"$PUBLIC_ORIGIN/*\"]" \
  -s "webOrigins=[\"$PUBLIC_ORIGIN\"]" \
  -s "rootUrl=$PUBLIC_ORIGIN" \
  -s "baseUrl=$PUBLIC_ORIGIN/" \
  -s "attributes.\"post.logout.redirect.uris\"=$PUBLIC_ORIGIN/*"
