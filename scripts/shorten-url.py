#!/usr/bin/env python3

import json
import sys
import urllib.parse
import urllib.request

USER_AGENT = "Mozilla/5.0 Folder-to-Tunnel-Share/1.0"


def request_text(service_name: str, api_url: str, data: bytes | None = None) -> str:
    try:
        request = urllib.request.Request(
            api_url,
            data=data,
            headers={"User-Agent": USER_AGENT},
        )
        with urllib.request.urlopen(request, timeout=15) as response:
            return response.read().decode("utf-8").strip()
    except Exception as exc:
        print(f"{service_name} request failed: {exc}", file=sys.stderr)
        return ""


def valid_short_url(service_name: str, short_url: str) -> str:
    if short_url.startswith(("http://", "https://")):
        return short_url

    if short_url:
        print(f"{service_name} returned an invalid response: {short_url}", file=sys.stderr)

    return ""


def shorten_url(url: str) -> str:
    query = urllib.parse.urlencode({"url": url})
    services = [
        (
            "CleanURI",
            "https://cleanuri.com/api/v1/shorten",
            urllib.parse.urlencode({"url": url}).encode("utf-8"),
            "json",
        ),
        ("is.gd", "https://is.gd/create.php?format=simple&" + query, None, "text"),
        ("v.gd", "https://v.gd/create.php?format=simple&" + query, None, "text"),
        ("TinyURL", "https://tinyurl.com/api-create.php?" + query, None, "text"),
    ]

    for service_name, api_url, data, response_type in services:
        result = request_text(service_name, api_url, data)
        if not result:
            continue

        if response_type == "json":
            try:
                result = json.loads(result).get("result_url", "")
            except json.JSONDecodeError as exc:
                print(f"{service_name} returned invalid JSON: {exc}", file=sys.stderr)
                continue

        short_url = valid_short_url(service_name, result)
        if short_url:
            return short_url

    return ""


def main() -> int:
    if len(sys.argv) != 2:
        print(f"Usage: {sys.argv[0]} <url>", file=sys.stderr)
        return 1

    short_url = shorten_url(sys.argv[1])
    if not short_url:
        return 1

    print(short_url)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
