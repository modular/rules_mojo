# Changelog

## [0.10.1](https://github.com/modular/rules_mojo/compare/0.10.0...0.10.1) (2026-12-31)


### Bug Fixes

* Don't open a BCR pull request when releasing ([#133](https://github.com/modular/rules_mojo/issues/133)) ([9abd90c](https://github.com/modular/rules_mojo/commit/9abd90c6b9223289390bad192984d5b659005d88))
* Find libpython in a way compatible with rules_python 2.4.0+ ([#137](https://github.com/modular/rules_mojo/issues/137)) ([2474532](https://github.com/modular/rules_mojo/commit/24745321007cfb88cafe933b75d758d321f848de))

## [0.10.0](https://github.com/modular/rules_mojo/compare/0.9.1...0.10.0) (2026-12-16)


### Features

* Add `override_toolchain` ([#127](https://github.com/modular/rules_mojo/issues/127)) ([298d504](https://github.com/modular/rules_mojo/commit/298d5044c66ebc6f61738e3d61cb621217560495))
* Add `sha256` map on mojo.toolchain ([#129](https://github.com/modular/rules_mojo/issues/129)) ([b258b45](https://github.com/modular/rules_mojo/commit/b258b45eb791ddca8c22fe325ba8b0cea3908661))
* Autoconfigure toolchain to cross compile ([#131](https://github.com/modular/rules_mojo/issues/131)) ([db4e1ae](https://github.com/modular/rules_mojo/commit/db4e1aeddee9abe87155caaaa0c62d593eb7b6ab))


### Bug Fixes

* Allow MOJO_HOST_FINGERPRINT to be set to force redetection ([#126](https://github.com/modular/rules_mojo/issues/126)) ([8a17c93](https://github.com/modular/rules_mojo/commit/8a17c93ae5435d228988e8886810bf31ebd1c675))
* Fix incorrect DSO name in toolchain ([#130](https://github.com/modular/rules_mojo/issues/130)) ([df703fa](https://github.com/modular/rules_mojo/commit/df703fad02bffd73d705c5747f2617f6fa890d50))
* Let a test's own env override the toolchain's runtime env ([#132](https://github.com/modular/rules_mojo/issues/132)) ([8bb21c5](https://github.com/modular/rules_mojo/commit/8bb21c5dd583c653d145e089dfec351168370596))
* Make publish-to-bcr mint the publish token for us ([#125](https://github.com/modular/rules_mojo/issues/125)) ([90e8517](https://github.com/modular/rules_mojo/commit/90e8517fce61d3acb5d7c62a31d3fdda1adcb901))

## [0.9.1](https://github.com/modular/rules_mojo/compare/0.9.0...0.9.1) (2026-12-05)


### Bug Fixes

* update another CLA bot token reference ([#123](https://github.com/modular/rules_mojo/issues/123)) ([32665f3](https://github.com/modular/rules_mojo/commit/32665f32b31bea3397133a2af820f1805f38e760))

## [0.9.0](https://github.com/modular/rules_mojo/compare/0.8.0...0.9.0) (2026-12-05)


### ⚠ BREAKING CHANGES

* Replaces `all_tools` in the mojo toolchain with a few more specific variables. Also changes the plumbing for `runtime_extra_env` (now `runtime_env`) and `extra_runfiles`.

### Features

* Add support for package namespaces ([#104](https://github.com/modular/rules_mojo/issues/104)) ([684799f](https://github.com/modular/rules_mojo/commit/684799f8a33813b070f607abf5b2b702e49d9065))
* Expand locations in environment variables ([#119](https://github.com/modular/rules_mojo/issues/119)) ([3c0f2f2](https://github.com/modular/rules_mojo/commit/3c0f2f26c23877b63e4d56a601571e38e3193d67))
* Improve environment variable support and split precompilation out more ([#118](https://github.com/modular/rules_mojo/issues/118)) ([a351848](https://github.com/modular/rules_mojo/commit/a351848c242f7fb64fe82ea0747c68d59703d365))
* support Mojo 1.0.0, 1.1.0, and 1.2.0 with ARM64 CI ([#109](https://github.com/modular/rules_mojo/issues/109)) ([4391579](https://github.com/modular/rules_mojo/commit/4391579d2c43121b81341fd26c08514701e44812))
* Support path mapping for files passed through copts ([#115](https://github.com/modular/rules_mojo/issues/115)) ([0b342e2](https://github.com/modular/rules_mojo/commit/0b342e2ac643e3add1c3e3e956b7e534e23f7720))


### Bug Fixes

* allow no mojopkg/mojoc files ([#86](https://github.com/modular/rules_mojo/issues/86)) ([be8b307](https://github.com/modular/rules_mojo/commit/be8b3078e2a4fb36356bc2c29e906b0ca253c0f8))
* Also specify repo name when manually expanding labels ([#116](https://github.com/modular/rules_mojo/issues/116)) ([722c64f](https://github.com/modular/rules_mojo/commit/722c64feb7b5a289a49f10b8c363a4f41d72cd37))
* Give a best-effort guess if repos are the same ([#117](https://github.com/modular/rules_mojo/issues/117)) ([11d2897](https://github.com/modular/rules_mojo/commit/11d2897b37811f6e8884a5d573f48b3a48f47272))
* Use a GH app to generate a token for releasing ([#122](https://github.com/modular/rules_mojo/issues/122)) ([99088f0](https://github.com/modular/rules_mojo/commit/99088f096380f7096c983238ca61d03dae0ee623))

## Changelog

Releases after 0.8.0 are recorded here. For earlier releases, see the
[GitHub releases](https://github.com/modular/rules_mojo/releases).
