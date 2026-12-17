# Changelog

All notable changes to NepTune (formerly OpenTune) are recorded here, in the style of
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/). The project follows
[Semantic Versioning](https://semver.org/): the Android release workflow reads the version
from `app/build.gradle.kts`, tags it `vX.Y.Z`, and moves this file's `[Unreleased]` section into
that version's own section — see `scripts/semver-tag.sh`.

## [Unreleased]
- Songs tapped from a search of a playlist, Liked Music, local music or a download list now
  play the whole list from that song, in its order, instead of only the search matches.

## [1.2.1] - 2026-12-16
- Songs picked from search now play on and keep your playlist queued behind them.
- Shuffle now also mixes in earlier songs you haven't heard yet, so the last song never leaves
  an empty queue.

## Earlier releases
Prose release notes for earlier versions are kept in [docs/releases](docs/releases).
