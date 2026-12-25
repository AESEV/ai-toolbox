#!/usr/bin/env python3
"""Print the newest release of published kits as JSON.

Usage: python3 -I newest.py REF [REF ...]

REF is a kit reference as written in sbxenv.yaml, with or without a tag or
digest. Works with every registry that allows anonymous pulls, such as
docker.io and ghcr.io. Exits with 1 if a lookup failed; the other results are
still valid.
"""
import json
import re
import sys
import urllib.error
import urllib.parse
import urllib.request

VERSION = re.compile(r"\d+(\.\d+){2,}")
MANIFESTS = ", ".join(
    (
        "application/vnd.oci.image.index.v1+json",
        "application/vnd.oci.image.manifest.v1+json",
        "application/vnd.docker.distribution.manifest.list.v2+json",
        "application/vnd.docker.distribution.manifest.v2+json",
    )
)


def split(ref):
    """Return registry host, repository, tag and digest."""
    name, _, digest = ref.partition("@")
    tag = ""
    if ":" in name.rsplit("/", 1)[-1]:
        name, _, tag = name.rpartition(":")
    host, _, repo = name.partition("/")
    if not repo or not ("." in host or ":" in host or host == "localhost"):
        host, repo = "docker.io", name
    if host == "docker.io" and "/" not in repo:
        repo = f"library/{repo}"
    return host, repo, tag, digest


class Registry:
    def __init__(self, host, repo):
        api = "registry-1.docker.io" if host == "docker.io" else host
        self.base = f"https://{api}/v2/{repo}/"
        self.repo = repo
        self.token = None

    def request(self, url, method="GET"):
        headers = {"Accept": MANIFESTS if "/manifests/" in url else "application/json"}
        if self.token:
            headers["Authorization"] = f"Bearer {self.token}"
        request = urllib.request.Request(url, headers=headers, method=method)
        try:
            return urllib.request.urlopen(request, timeout=20)
        except urllib.error.HTTPError as error:
            challenge = error.headers.get("WWW-Authenticate", "")
            if error.code != 401 or self.token or not challenge.startswith("Bearer"):
                raise
            self.login(dict(re.findall(r'(\w+)="([^"]*)"', challenge)))
            return self.request(url, method)

    def login(self, challenge):
        query = {"scope": f"repository:{self.repo}:pull"}
        if "service" in challenge:
            query["service"] = challenge["service"]
        url = f"{challenge['realm']}?{urllib.parse.urlencode(query)}"
        with urllib.request.urlopen(url, timeout=20) as response:
            body = json.load(response)
        self.token = body.get("token") or body["access_token"]

    def tags(self):
        url, found = self.base + "tags/list?n=1000", []
        while url:
            with self.request(url) as response:
                found += json.load(response).get("tags") or []
                following = re.match(r'<([^>]+)>;\s*rel="?next', response.headers.get("Link", ""))
            url = urllib.parse.urljoin(url, following[1]) if following else None
        return found

    def digest(self, tag):
        with self.request(self.base + "manifests/" + tag, "HEAD") as response:
            return response.headers["Docker-Content-Digest"]


def lookup(ref):
    host, repo, tag, digest = split(ref)
    registry = Registry(host, repo)
    versions = [t for t in registry.tags() if VERSION.fullmatch(t)]
    if not versions:
        raise ValueError("no release tags such as 1.2.3")
    newest = max(versions, key=lambda v: [int(part) for part in v.split(".")])
    result = {
        "ref": ref,
        "current": tag or None,
        "newest": newest,
        "suggested": f"{host}/{repo}:{newest}",
    }
    if digest:
        result["suggested"] += "@" + registry.digest(newest)
    if VERSION.fullmatch(tag):
        result["majorChange"] = tag.split(".")[0] != newest.split(".")[0]
    return result


def main(refs):
    if not refs or refs[0] in ("-h", "--help"):
        sys.exit(__doc__.strip())
    results, failed = [], False
    for ref in refs:
        try:
            results.append(lookup(ref))
        except urllib.error.HTTPError as error:
            failed = True
            reason = error.read(300).decode(errors="replace").strip()
            results.append({"ref": ref, "error": f"HTTP {error.code}: {reason}"})
        except (OSError, ValueError, KeyError) as error:
            failed = True
            results.append({"ref": ref, "error": str(error)})
    print(json.dumps(results, indent=2))
    return failed


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
