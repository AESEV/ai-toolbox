# syntax=docker/dockerfile:1
FROM scratch
# Managed settings take precedence over user and project settings. A file of its
# own in the drop-in folder leaves other managed settings alone.
COPY no-attribution.json /etc/claude-code/managed-settings.d/50-no-attribution.json
