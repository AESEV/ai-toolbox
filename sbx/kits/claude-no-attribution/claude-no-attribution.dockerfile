# syntax=docker/dockerfile:1
FROM scratch
# Managed settings take precedence over user and project settings. A file of its
# own in the drop-in folder leaves other managed settings alone. The install hook
# also merges this file into the user settings, see claude-no-attribution.yaml.
COPY no-attribution.json /etc/claude-code/managed-settings.d/50-no-attribution.json
