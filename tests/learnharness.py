"""learnharness-update.sh with a fake GitHub (curl) and Nix: no network, no store."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

API = "https://api.github.invalid/repos/amosblomqvist/learnharness/releases"
FAKE_HASH = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="


def appimage(version):
    return f"LearnHarness-{version}-x86_64.AppImage"


def url(tag, name):
    return f"https://github.invalid/amosblomqvist/learnharness/releases/download/{tag}/{name}"


def stub(tool, args):
    """curl returns the fake releases, nix a fake hash; everything is recorded."""
    root = Path(os.environ["LEARNHARNESS_TEST_ROOT"])
    with (root / "events.jsonl").open("a") as stream:
        stream.write(json.dumps({"tool": tool, "args": args}) + "\n")
    if os.environ.get("LEARNHARNESS_TEST_FAIL") == tool:
        print(f"Simulated {tool} failure", file=sys.stderr)
        return 22
    if tool == "curl":
        if args[-1] != API:
            raise AssertionError(f"Unexpected curl URL: {args}")
        sys.stdout.write((root / "releases.json").read_text())
    elif tool == "nix":
        if args[:5] != ["store", "prefetch-file", "--json", "--hash-type", "sha256"] or len(args) != 6:
            raise AssertionError(f"Unexpected nix invocation: {args}")
        print(json.dumps({"hash": FAKE_HASH, "storePath": "/nix/store/fake-learnharness.AppImage"}))
    else:
        raise AssertionError(f"Unexpected tool: {tool}")
    return 0


def release(tag, published, *, assets=None, draft=False, prerelease=False, state="uploaded"):
    if assets is None:
        version = tag.removeprefix("v")
        assets = (appimage(version), f"LearnHarness-{version}-amd64.deb", f"LearnHarness-{version}-arm64.dmg")
    return {
        "tag_name": tag,
        "draft": draft,
        "prerelease": prerelease,
        "published_at": published,
        "assets": [
            {"name": name, "state": state, "browser_download_url": url(tag, name)}
            for name in assets
        ],
    }


def pin(version):
    return {
        "version": version,
        "url": url(f"v{version}", appimage(version)),
        "hash": "sha256-OLDOLDOLDOLDOLDOLDOLDOLDOLDOLDOLDOLDOLDOLDO=",
    }


class Case:
    def __init__(self, script, releases, current="0.6.1"):
        self.temp = tempfile.TemporaryDirectory(prefix="learnharness ")
        self.root = Path(self.temp.name)
        self.repo = self.root / "repository with spaces"
        (self.repo / "home").mkdir(parents=True)
        self.pin = self.repo / "home" / "learnharness.json"
        if current is not None:
            self.pin.write_text(json.dumps(pin(current), indent=2) + "\n")
        self.original = self.pin.read_bytes() if self.pin.exists() else None
        (self.root / "releases.json").write_text(json.dumps(releases))
        self.script = script
        stubs = self.root / "stub commands"
        stubs.mkdir()
        test_script = str(Path(__file__).resolve())
        for name in ("curl", "nix"):
            executable = stubs / name
            executable.write_text(
                f"#!{sys.executable}\n"
                "import runpy, sys\n"
                f"sys.argv = [{test_script!r}, '--stub', {name!r}, *sys.argv[1:]]\n"
                f"runpy.run_path({test_script!r}, run_name='__main__')\n"
            )
            executable.chmod(0o755)
        self.env = {
            key: value for key, value in os.environ.items() if not key.startswith("LEARNHARNESS_")
        }
        self.env.update({
            "PATH": str(stubs) + os.pathsep + os.environ["PATH"],
            "LEARNHARNESS_TEST_ROOT": str(self.root),
            "LEARNHARNESS_API": API,
        })

    def __enter__(self):
        return self

    def __exit__(self, *unused):
        self.temp.cleanup()

    def run(self, fail=None):
        env = self.env.copy()
        if fail:
            env["LEARNHARNESS_TEST_FAIL"] = fail
        result = subprocess.run(
            ["bash", str(self.script)], env=env, cwd=self.repo,
            text=True, capture_output=True, timeout=20,
        )
        leftovers = [p.name for p in (self.repo / "home").iterdir() if p.name != "learnharness.json"]
        assert not leftovers, f"Temporary files left behind: {leftovers}"
        return result

    def tools(self):
        file = self.root / "events.jsonl"
        if not file.exists():
            return []
        return [json.loads(line)["tool"] for line in file.read_text().splitlines()]

    def assert_unchanged(self):
        assert self.pin.read_bytes() == self.original, self.pin.read_text()

    def pinned(self):
        return json.loads(self.pin.read_text())


def tests(script):
    # The most recent stable release with its x86_64 AppImage uploaded: not
    # prereleases, drafts, partial uploads, other tags, or a release that
    # only has the AppImage of another version or architecture.
    noisy = [
        release("v0.9.0-beta.1", "2026-11-30T10:00:00Z", prerelease=True),
        release("v0.9.0", "2026-11-29T10:00:00Z", draft=True),
        release("v0.8.2", "2026-11-28T10:00:00Z", state="starter"),
        release("v0.8.1", "2026-11-27T10:00:00Z",
                assets=(appimage("0.8.0"), "LearnHarness-0.8.1-arm64.AppImage")),
        release("nightly", "2026-11-26T10:00:00Z", assets=(appimage("nightly"),)),
        release("v0.8.0", "2026-11-25T10:00:00Z"),
        release("v0.7.0", "2026-11-21T05:31:12Z"),
        release("v0.6.1", "2026-11-12T02:21:57Z"),
    ]
    with Case(script, noisy) as case:
        result = case.run()
        assert result.returncode == 0, (result.stdout, result.stderr)
        assert case.pinned() == {
            "version": "0.8.0",
            "url": url("v0.8.0", appimage("0.8.0")),
            "hash": FAKE_HASH,
        }, case.pinned()
        assert case.tools() == ["curl", "nix"], case.tools()
        assert case.pin.stat().st_mode & 0o777 == 0o644, oct(case.pin.stat().st_mode)

    # Already up to date: no download and the file stays identical.
    with Case(script, noisy, current="0.8.0") as case:
        result = case.run()
        assert result.returncode == 0, (result.stdout, result.stderr)
        assert "already" in result.stdout, result.stdout
        assert case.tools() == ["curl"], case.tools()
        case.assert_unchanged()

    # Every error leaves the pin as it was.
    for fail, tools in (("curl", ["curl"]), ("nix", ["curl", "nix"])):
        with Case(script, noisy) as case:
            assert case.run(fail=fail).returncode != 0
            assert case.tools() == tools, case.tools()
            case.assert_unchanged()

    with Case(script, [release("v0.9.0-beta.1", "2026-11-30T10:00:00Z", prerelease=True)]) as case:
        assert case.run().returncode != 0
        assert case.tools() == ["curl"], case.tools()
        case.assert_unchanged()

    with Case(script, noisy, current=None) as case:
        assert case.run().returncode != 0
        assert case.tools() == [], case.tools()

    print("learnharness-update tests passed (no network, no store writes)")


if __name__ == "__main__":
    if sys.argv[1:2] == ["--stub"]:
        sys.exit(stub(sys.argv[2], sys.argv[3:]))
    if len(sys.argv) != 2:
        raise SystemExit("Usage: learnharness.py /path/to/learnharness-update.sh")
    tests(Path(sys.argv[1]).resolve())
