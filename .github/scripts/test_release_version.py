import unittest

from release_version import choose_version


class ReleaseVersionTest(unittest.TestCase):
    def test_first_release_uses_pubspec(self):
        self.assertEqual(choose_version((0, 1, 1), [], []), ("0.1.1", True))

    def test_existing_release_increments_patch(self):
        self.assertEqual(choose_version((0, 1, 1), ["v0.1.1"], []), ("0.1.2", True))

    def test_old_baseline_uses_latest_tag_numerically(self):
        self.assertEqual(choose_version((0, 1, 1), ["v0.1.9", "v0.1.10"], []),
                         ("0.1.11", True))

    def test_explicit_minor_or_major_bump_is_preserved(self):
        for baseline in [(0, 2, 0), (1, 0, 0)]:
            self.assertEqual(choose_version(baseline, ["v0.1.2"], []),
                             (".".join(map(str, baseline)), True))

    def test_rerun_skips_even_if_newer_releases_exist(self):
        self.assertEqual(choose_version((0, 1, 1), ["v0.1.2", "v0.1.3"], ["v0.1.2"]),
                         ("0.1.2", False))

    def test_unrelated_and_prerelease_tags_are_ignored(self):
        self.assertEqual(choose_version((0, 1, 1), ["other", "v2.0.0-rc.1"], []),
                         ("0.1.1", True))

    def test_build_metadata_is_not_a_stable_release_tag(self):
        self.assertEqual(choose_version((0, 1, 1), ["v0.1.1+12"], ["some-tag"]),
                         ("0.1.1", True))


if __name__ == "__main__":
    unittest.main()
