#!/usr/bin/env python3
"""Run every device's own release selection over one shared release list, so no updater can take another device's build."""

import http.server
import importlib.util
import json
from pathlib import Path
import subprocess
import tempfile
import threading
import unittest

SYSTEMS = Path(__file__).resolve().parents[2]


def release(tag, archive):
    return {'tag_name': tag, 'draft': False, 'prerelease': False, 'assets': [
        {'name': name, 'browser_download_url': 'https://example.invalid/' + name} for name in (archive, 'SHA256SUMS')]}


# The RG DDS entry is the newest and listed first, so an updater that accepted it would certainly choose it.
RELEASES = [release(device + '-12.' + day + '.26.1', 'multi-pop-' + device + '-rocknix-theme.zip') for device, day in
            (('rgdds', '31'), ('odin2', '30'), ('rgds-plus', '29'), ('rgds', '28'), ('thor', '27'))]


def load(path):
    spec = importlib.util.spec_from_file_location('updater', path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class Handler(http.server.BaseHTTPRequestHandler):
    listing = RELEASES

    def do_GET(self):
        self.send_response(200)
        self.end_headers()
        self.wfile.write(json.dumps(self.listing).encode())

    def log_message(self, *args):
        pass


class IsolationTests(unittest.TestCase):
    def setUp(self):
        server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Handler)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        self.api = 'http://127.0.0.1:%d/' % server.server_address[1]

    def verify(self, path, expected):
        module = load(path)
        choose = getattr(module, 'latest_release', None) or module.thor_release
        for listing, tag in ((RELEASES, expected), (RELEASES[:1], None if not expected.startswith('rgdds-') else expected)):
            Handler.listing = listing
            chosen = choose(module.Config(release_api=self.api))
            self.assertEqual(chosen[0] if chosen else None, tag)

    def test_rgdds(self):
        self.verify(SYSTEMS / 'rgdds/multi-pop-rgdds/scripts/auto_update.py', 'rgdds-12.31.26.1')

    def test_thor(self):
        self.verify(SYSTEMS / 'thor/multi-pop-thor/scripts/auto_update.py', 'thor-12.27.26.1')

    def test_rgds(self):
        self.verify(SYSTEMS / 'rgds/multi-pop-rgds/scripts/auto_update.py', 'rgds-12.28.26.1')

    def test_rgds_plus(self):
        # The Plus theme exists only once generated, so its real updater comes from the release generator.
        with tempfile.TemporaryDirectory() as work:
            subprocess.run(['python3', str(SYSTEMS / 'rgds/tools/prepare-plus-prototype.py'), work + '/plus', '--release'],
                           check=True, stdout=subprocess.DEVNULL)
            self.verify(Path(work) / 'plus/multi-pop-rgds/scripts/auto_update.py', 'rgds-plus-12.29.26.1')


if __name__ == '__main__':
    unittest.main(verbosity=2)
