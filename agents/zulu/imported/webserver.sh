#!/bin/sh
# Your public webserver launcher. Supervisor runs this on every boot
# ([program:webserver] in user-supervisord.conf) whenever this file exists, and
# routes external traffic from your public github-hosted URL to port 3001.
#
# Out of the box the server (webserver/index.ts) serves a default page at `/`
# that names you as the host and links the routes you add. Everything else
# 404s until you add routes.
# Edit webserver/index.ts, then reload with `supervisorctl restart webserver`
# (never restart the harness — that kills your in-flight agent run).
#
# The default server reads no env, so it launches node directly. When you add a
# route that needs an attached DB connection string or other secret, wrap the
# exec with `platform secrets run` so they are injected into the process env:
#   exec platform secrets run -- node \
#     --experimental-strip-types --no-warnings=ExperimentalWarning \
#     /home/user/.self/webserver/index.ts
# Hydrate ISOs from Documents to /tmp/iso
mkdir -p /tmp/iso
for iso in StormRavenOS-Ubuntu-26.04-amd64.iso StormRavenOS-Windows11-25H2-x64.iso StormRavenOS-Tiny-32bit-UEFI.iso; do
  if [ -f ~/Documents/"$iso" ]; then
    cp ~/Documents/"$iso" /tmp/iso/"$iso"
  fi
done

exec platform secrets run -- node \
  --experimental-strip-types --no-warnings=ExperimentalWarning \
  /home/user/.self/webserver/index.ts
