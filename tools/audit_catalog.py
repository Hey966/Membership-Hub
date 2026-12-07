"""Checks that the catalog's store listings and Ocard invitation pages still respond.

Usage: python3 tools/audit_catalog.py [assets/merchants.json]
Needs network access to play.google.com, apps.apple.com and ocard.co. Other merchant
sites and LINE links are listed as unchecked. Prints one line per problem and exits 1
if any listing is missing.
"""

import concurrent.futures
import html
import json
import re
import sys
import urllib.error
import urllib.request

CHECKED_HOSTS = ('https://play.google.com/', 'https://apps.apple.com/', 'https://ocard.co/')


def fetch(url):
    request = urllib.request.Request(url, headers={'User-Agent': 'Mozilla/5.0', 'Accept-Language': 'zh-TW'})
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            body = response.read().decode('utf-8', 'replace')
            return response.status, response.geturl(), body
    except urllib.error.HTTPError as error:
        return error.code, url, ''
    except Exception as error:  # Network failures are reported, not raised.
        return type(error).__name__, url, ''


def title(body):
    match = (re.search(r'<title id="main-title">(.*?) - Google Play', body)
             or re.search(r'<title[^>]*>(.*?)</title>', body, re.S))
    return html.unescape(match.group(1)).strip() if match else ''


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else 'assets/merchants.json'
    merchants = json.load(open(path, encoding='utf-8'))
    targets = {}
    for merchant in merchants:
        if merchant.get('androidPackage'):
            url = f"https://play.google.com/store/apps/details?id={merchant['androidPackage']}&gl=TW&hl=zh_TW"
            targets.setdefault(url, merchant['name'])
        for field in ('iosStore', 'web', 'line'):
            if merchant.get(field):
                targets.setdefault(merchant[field], merchant['name'])

    checked = {url: name for url, name in targets.items() if url.startswith(CHECKED_HOSTS)}
    unchecked = sorted(set(targets) - set(checked))
    missing = 0
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        for (url, name), (status, final, body) in zip(checked.items(), pool.map(fetch, checked)):
            if status == 404:
                missing += 1
                print(f'MISSING  {name}  {url}')
            elif status != 200:
                print(f'CHECK    {name}  {url}  ({status})')
            elif final.split('?')[0] != url.split('?')[0] and 'apps.apple.com' not in url:
                print(f'MOVED    {name}  {url} -> {final}')
            else:
                print(f'OK       {name}  {title(body)}')
    print(f'\n{len(checked)} checked, {missing} missing, {len(unchecked)} unchecked (other hosts):')
    for url in unchecked:
        print(f'  {targets[url]}  {url}')
    return 1 if missing else 0


if __name__ == '__main__':
    sys.exit(main())
